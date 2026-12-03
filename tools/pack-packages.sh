#!/bin/bash
# pack-packages.sh: make one binary tarball per openstep-pkg package that is installed in a running guest.
#
#   tools/pack-packages.sh --guest PATH [--vm NAME] -o OUTDIR [PKG...]
#
# --guest PATH  the guest control script (openstep-qemu-env/guest). Default: ../openstep-qemu-env/guest.
# --vm NAME     use build VM NAME (the same as OPENSTEP_VM=NAME).
# -o OUTDIR     output directory on the Mac. Put it outside every repository.
# --allow-changed  pack a file that changed after its install as it is now, when it has no FILE.orig-* copy
#               (for example binaries that were stripped after the install).
# PKG...        pack only these packages. Default: all packages in /usr/local/var/pkg/db/installed.
#
# For each package, the script reads the file list that "pkg install" wrote
# (/usr/local/var/pkg/db/installed/PKG/manifest). It packs the files and links of that list,
# the empty directories of that list, and the database entry of the package.
# It writes OUTDIR/PKG-VERSION-openstep42-i386.tar.gz, adds it to OUTDIR/PACKAGES (name, version, file),
# and writes OUTDIR/SHA256SUMS over PACKAGES and every *.tar.gz in OUTDIR. Other tarballs stay out of PACKAGES.
#
# Rules:
# - The script changes nothing in the guest. It writes temporary files in /private/tmp/ospack.* and removes them.
# - It stops when a path is under /me or /usr/local/lib/claude, or looks like a credential.
# - It leaves out */info/dir. Several packages install this index file; the last one wins.
# - */lib/charset.alias is a shared gnulib file. Later builds rewrite it. The script packs it as it is now.
# - A file that changed after the install (newer than the manifest) is packed from its pristine copy FILE.orig-*.
#   If no such copy exists, the script stops (with --allow-changed: it packs the file as it is now).
#   Example: sshd_config after sshd/setup.sh.
# - Files keep their owner, group and mode (for example top: root, group kmem, mode 2755).
# - The guest needs /usr/local/bin/bash and /usr/local/bin/gnutar (the openstep-pkg packages bash and tar).
set -u
top="$(cd "$(dirname "$0")/.." && pwd)"
GUEST="$top/openstep-qemu-env/guest"
OUT=
ALLOW_CHANGED=no
while [ $# -gt 0 ]; do
  case "$1" in
    --guest) GUEST=$2; shift 2 ;;
    --vm) export OPENSTEP_VM=$2; shift 2 ;;
    -o) OUT=$2; shift 2 ;;
    --allow-changed) ALLOW_CHANGED=yes; shift ;;
    -h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d'; exit 0 ;;
    -*) echo "pack-packages: unknown option $1" >&2; exit 64 ;;
    *) break ;;
  esac
done
[ -n "$OUT" ] || { echo "pack-packages: give -o OUTDIR" >&2; exit 64; }
[ -x "$GUEST" ] || { echo "pack-packages: no guest control script $GUEST" >&2; exit 1; }
case "$OUT" in "$top"|"$top"/*) echo "pack-packages: OUTDIR must be outside the repository" >&2; exit 1 ;; esac
mkdir -p "$OUT" || exit 1
OUT="$(cd "$OUT" && pwd)"
. "$top/tools/guestlib.sh"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/ospack.XXXXXX") || exit 1
GWORK=/private/tmp/ospack.$$
trap 'rm -rf "$WORK"' EXIT
DB=/usr/local/var/pkg/db/installed

out=$(g "[ -x /usr/local/bin/bash ] && [ -x /usr/local/bin/gnutar ] && echo TOOLS-OK; mkdir $GWORK && echo MKDIR-OK")
need TOOLS-OK "$out" || { echo "pack-packages: the guest needs /usr/local/bin/bash and /usr/local/bin/gnutar" >&2; exit 1; }
need MKDIR-OK "$out" || { echo "pack-packages: cannot make $GWORK in the guest: $out" >&2; exit 1; }
cleanup_guest() { g "rm -rf $GWORK" >/dev/null; }
trap 'cleanup_guest; rm -rf "$WORK"' EXIT

# Installed packages: "PKG name version" lines.
list=$(g "cd $DB && for p in *; do [ -f \$p/version ] && [ -f \$p/manifest ] && echo PKG \$p \`cat \$p/version\`; done; echo LIST-OK")
need LIST-OK "$list" || { echo "pack-packages: cannot list $DB: $list" >&2; cleanup_guest; exit 1; }
pkgs=$(echo "$list" | awk '$1 == "PKG" {print $2}')
[ $# -gt 0 ] && pkgs="$*"

# Scan script (guest bash): one line per manifest entry: TYPE PATH.
# TYPE: f file, F file changed after install, l link, d directory, - missing. "O PATH ORIG" names a pristine copy.
# "DB PATH" lists the files of the database entry.
cat > "$WORK/scan.sh" <<'SCAN'
p=$1; db=/usr/local/var/pkg/db/installed/$p; m=$db/manifest
while IFS= read -r f; do
  if [ -L "$f" ]; then echo "l $f"
  elif [ -d "$f" ]; then echo "d $f"
  elif [ -f "$f" ]; then
    if [ "$f" -nt "$m" ]; then
      echo "F $f"
      for o in "$f".orig-*; do [ -f "$o" ] && { echo "O $f $o"; break; }; done
    else echo "f $f"; fi
  else echo "- $f"; fi
done < "$m"
for x in "$db"/*; do [ -f "$x" ] && echo "DB $x"; done
echo SCAN-OK
SCAN
gput "$WORK/scan.sh" "$GWORK/scan.sh" || { cleanup_guest; exit 1; }

# Mac-side filter: reads the scan, writes the tar list, the override list and the expected member list.
cat > "$WORK/filter.py" <<'PY'
import re, sys
scan, listf, ovf, expf, allow = sys.argv[1:6]
deny = re.compile(r'^/me(/|$)|^/usr/local/lib/claude(/|$)|ssh_host_|\.token$|authorized_keys|/\.ssh(/|$)|id_rsa|id_ed25519|id_ecdsa|\.netrc$|credentials')
types, orig, dbfiles = {}, {}, []
for line in open(scan):
    line = line.rstrip('\n')
    if line == 'SCAN-OK' or not line: continue
    t, _, rest = line.partition(' ')
    if t == 'O':
        f, o = rest.split(' ', 1); orig[f] = o
    elif t == 'DB': dbfiles.append(rest)
    elif t in ('f', 'F', 'l', 'd', '-'): types[rest] = t
    else: sys.exit('unexpected scan line: ' + line)
errors, members, overrides, skipped, shared, asis = [], [], [], [], [], []
paths = sorted(types)
for f in paths + dbfiles:
    if deny.search(f): errors.append('refused path (credential or private tree): ' + f)
for f in paths:
    t = types[f]
    if not f.startswith('/'): errors.append('relative manifest path: ' + f); continue
    if re.search(r'/info/dir$', f): skipped.append(f); continue
    if t == '-': errors.append('missing in the guest: ' + f)
    elif t == 'd':
        if not any(q.startswith(f + '/') for q in paths): members.append(f)
    elif t == 'F':
        if re.search(r'/lib/charset\.alias$', f): members.append(f); shared.append(f)
        elif f in orig: overrides.append((f, orig[f]))
        elif allow == 'yes': members.append(f); asis.append(f)
        else: errors.append('changed after install and no ' + f + '.orig-* copy: ' + f)
    else: members.append(f)
members += dbfiles
if errors:
    for e in errors: print('ERROR ' + e)
    sys.exit(1)
with open(listf, 'w') as fh:
    for f in members: fh.write(f[1:] + '\n')
with open(ovf, 'w') as fh:
    for f, o in overrides: fh.write(f[1:] + ' ' + o + '\n')
with open(expf, 'w') as fh:
    for f in [m[1:] for m in members] + [f[1:] for f, _ in overrides]: fh.write(f + '\n')
for f in skipped: print('skipped ' + f)
for f in shared: print('shared file, packed as it is now: ' + f)
for f in asis: print('changed after install, packed as it is now: ' + f)
for f, o in overrides: print('pristine ' + f + ' from ' + o)
print('members %d' % (len(members) + len(overrides)))
PY

status=0
for p in $pkgs; do
  ver=$(echo "$list" | awk -v p="$p" '$1 == "PKG" && $2 == p {print $3}')
  [ -n "$ver" ] || { echo "pack-packages: $p is not installed"; status=1; continue; }
  name="$p-$ver-openstep42-i386.tar.gz"
  echo "== $p $ver"
  rm -f "$WORK/scan.out"
  GUEST_TIMEOUT=1800 g "/usr/local/bin/bash $GWORK/scan.sh $p > $GWORK/scan.out 2>&1; echo DONE" >/dev/null
  g get "$GWORK/scan.out" "$WORK/scan.out" >/dev/null
  if ! tail -1 "$WORK/scan.out" 2>/dev/null | grep -qx SCAN-OK; then
    echo "pack-packages: scan of $p failed"; status=1; continue
  fi
  if ! python3 -I "$WORK/filter.py" "$WORK/scan.out" "$WORK/list" "$WORK/over" "$WORK/expect" "$ALLOW_CHANGED"; then
    echo "pack-packages: $p not packed"; status=1; continue
  fi
  gput "$WORK/list" "$GWORK/list" || { status=1; continue; }
  # Overrides: copy each pristine file to a stage tree under its real name, then append it to the tar.
  cat > "$WORK/tar.sh" <<SH
cd / || exit 1
rm -rf $GWORK/stage $GWORK/p.tar
/usr/local/bin/gnutar cf $GWORK/p.tar --no-recursion -T $GWORK/list || exit 1
SH
  while read -r rel orig; do
    # OPENSTEP mkdir has no -p: make each parent directory in turn.
    d=$GWORK/stage
    echo "[ -d $d ] || mkdir $d || exit 1" >> "$WORK/tar.sh"
    for c in $(dirname "$rel" | tr / ' '); do
      d=$d/$c; echo "[ -d $d ] || mkdir $d || exit 1" >> "$WORK/tar.sh"
    done
    cat >> "$WORK/tar.sh" <<SH
cp -p "$orig" "$GWORK/stage/$rel" || exit 1
/usr/local/bin/gnutar rf $GWORK/p.tar --no-recursion -C $GWORK/stage "$rel" || exit 1
SH
  done < "$WORK/over"
  echo "echo TAR-OK" >> "$WORK/tar.sh"
  gput "$WORK/tar.sh" "$GWORK/tar.sh" || { status=1; continue; }
  out=$(GUEST_TIMEOUT=1800 g "/bin/sh $GWORK/tar.sh 2>&1")
  need TAR-OK "$out" || { echo "pack-packages: guest tar of $p failed: $out"; status=1; continue; }
  rm -f "$WORK/p.tar"
  GUEST_TIMEOUT=1800 g get "$GWORK/p.tar" "$WORK/p.tar" >/dev/null
  g "rm -rf $GWORK/p.tar $GWORK/stage" >/dev/null
  [ -s "$WORK/p.tar" ] || { echo "pack-packages: download of $p failed"; status=1; continue; }
  # The tar must hold exactly the expected members.
  tar tf "$WORK/p.tar" | sed 's#/$##' | LC_ALL=C sort >| "$WORK/got"
  LC_ALL=C sort "$WORK/expect" >| "$WORK/expect.sorted"
  if ! cmp -s "$WORK/got" "$WORK/expect.sorted"; then
    echo "pack-packages: members of $p differ from the manifest:"; diff "$WORK/expect.sorted" "$WORK/got" | head -20
    status=1; continue
  fi
  if tar tf "$WORK/p.tar" | grep -Eq '^/|(^|/)\.\.(/|$)'; then
    echo "pack-packages: $p tar holds an absolute or .. path"; status=1; continue
  fi
  gzip -9n < "$WORK/p.tar" >| "$OUT/$name.tmp" && mv -f "$OUT/$name.tmp" "$OUT/$name" || { status=1; continue; }
  # Remove the older tarball of this package, but only one that PACKAGES lists (never another tool's file).
  old=$(awk -v p="$p" '$1 == p {print $3}' "$OUT/PACKAGES" 2>/dev/null)
  [ -n "$old" ] && [ "$old" != "$name" ] && rm -f "$OUT/$old"
  echo "$p $ver $name" >> "$WORK/packed"
  echo "wrote $name ($(wc -c < "$OUT/$name" | tr -d ' ') bytes, $(wc -l < "$WORK/expect" | tr -d ' ') members)"
done
cleanup_guest

# Index. PACKAGES lines: NAME VERSION FILE. It lists only the tarballs of this script:
# the old lines whose file still exists, then the packages of this run in the order of the command line.
# provision installs in this order (tar first), so give new packages in dependency order.
# Other tarballs in OUTDIR (for example optional ones from another tool) stay out of PACKAGES,
# so provision does not install them. SHA256SUMS covers PACKAGES and every tarball in OUTDIR.
touch "$WORK/packed"
( cd "$OUT" || exit 1
  { [ -f PACKAGES ] && awk 'FILENAME == ARGV[1] {new[$1] = 1; next} !($1 in new)' "$WORK/packed" PACKAGES |
      while read -r n v f; do [ -f "$f" ] && echo "$n $v $f"; done
    cat "$WORK/packed"; } >| PACKAGES.tmp && mv -f PACKAGES.tmp PACKAGES
  shasum -a 256 PACKAGES *.tar.gz >| SHA256SUMS.tmp && mv -f SHA256SUMS.tmp SHA256SUMS )
echo "index: $OUT/PACKAGES, checksums: $OUT/SHA256SUMS"
exit $status
