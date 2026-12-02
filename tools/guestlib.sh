# guestlib.sh: shared Mac-side functions for provision and tools/pack-packages.sh. Source it; do not run it.
# Set GUEST (path of the guest control script) and, for a build VM, export OPENSTEP_VM first.
# The guest agent takes one client at a time, and its exit code is unreliable.
# So every call retries on a refused connection, and callers check a sentinel line in the output.

# g ARGS...: run the guest control script; retry while another client holds the agent socket.
g() {
  _i=0
  while :; do
    _out=$("$GUEST" "$@" 2>&1)
    case "$_out" in
      *ConnectionRefused*|*"synchronization failed"*|*"Connection refused"*)
        _i=$((_i + 1))
        if [ $_i -ge 20 ]; then echo "$_out"; return 1; fi
        perl -e 'select(undef,undef,undef,15)' ;;
      *) echo "$_out"; return 0 ;;
    esac
  done
}

# gput LOCAL /GUEST: copy a file into the guest. Returns 1 if the guest has no file of the same size after the copy.
gput() {
  g put "$1" "$2" >/dev/null
  _size=$(wc -c < "$1" | tr -d ' ')
  case "$(g "ls -l '$2'")" in
    *" $_size "*) return 0 ;;
    *) echo "gput: copy of $1 to $2 failed" >&2; return 1 ;;
  esac
}

# gscript NAME: read a /bin/sh script from stdin, copy it to the guest work directory and run it as root.
# GUEST_TIMEOUT applies. Prints the output.
gscript() {
  _f="$WORK/$1.sh"
  rm -f "$_f"
  cat > "$_f"
  gput "$_f" "$GWORK/$1.sh" || return 1
  g "/bin/sh $GWORK/$1.sh 2>&1"
}

# need TEXT OUTPUT: succeed if OUTPUT holds the sentinel TEXT.
need() {
  case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac
}
