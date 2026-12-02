#!/bin/sh
# bootstrap.sh: check the Mac prerequisites and fetch the parts' dependencies.
# It does not download OPENSTEP media, QEMU or drivers, and it does not touch the guest.
set -e
top="$(cd "$(dirname "$0")" && pwd)"
cd "$top"

missing=
for p in clang swiftc git make perl python3 curl node npm shasum; do
  if command -v "$p" >/dev/null 2>&1; then echo "ok:      $p"; else echo "MISSING: $p"; missing="$missing $p"; fi
done
q="${OPENSTEP_QEMU:-openstep-qemu-env/openstep-qemu/openstep-qemu-11.1.1-44cbe18-macos-arm64}"
case "$q" in /*) ;; *) q="$top/$q" ;; esac
if [ -x "$q/bin/qemu-system-i386" ] || [ -x "$q" ]; then
  echo "ok:      patched QEMU ($q)"
else
  echo "WARNING: no patched QEMU at $q"
  echo "         Unpack an ostrich/openstep-qemu release there, or set OPENSTEP_QEMU."
fi
[ -z "$missing" ] || { echo "Install the missing programs first:$missing" >&2; exit 1; }

# Submodules (a clone without --recursive has empty part folders).
if [ ! -f openstep-xtools/fetch-musl.sh ] || [ ! -f openstep-claude/fetch-cli.sh ]; then
  git submodule update --init --recursive
fi

echo "== openstep-xtools: musl"
openstep-xtools/fetch-musl.sh
echo "== openstep-claude: cli.js (c) Anthropic PBC, from npm"
openstep-claude/fetch-cli.sh
echo "== openstep-claude: BearSSL and quickjs-ng"
openstep-claude/fetch-deps.sh
echo "== openstep-claude: npm packages"
(cd openstep-claude && npm ci --silent)

cat <<'TXT'

Done. Next steps (see README.md, "Setup order"):
  1. Supply the OPENSTEP disk image, QEMU and the drivers; start openstep-qemu-env/run-patched.sh.
  2. With the VM running: openstep-xtools/fetch-sysroot.sh
  3. Build and install Claude Code: see openstep-claude/README.md.
TXT
