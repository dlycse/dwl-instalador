#!/bin/sh
# Pruebas POSIX sin root para los helpers Gentoo del instalador.
# No ejecuta el instalador, emerge real ni comandos de servicio.
set -u

TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
INSTALLER="$REPO_DIR/install-dwl.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dwl-gentoo-tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
MOCK_BIN="$TMP_ROOT/mock-bin"
mkdir -p "$MOCK_BIN" || exit 1

cat > "$MOCK_BIN/sudo" <<'EOF'
#!/bin/sh
[ -z "${SUDO_LOG:-}" ] || printf 'sudo %s\n' "$*" >> "$SUDO_LOG"
exec "$@"
EOF
cat > "$MOCK_BIN/emerge" <<'EOF'
#!/bin/sh
[ -z "${EMERGE_LOG:-}" ] || printf 'emerge %s\n' "$*" >> "$EMERGE_LOG"
case " $* " in
  *" --pretend "*) exit "${MOCK_PRETEND_RC:-0}" ;;
  *) exit "${MOCK_EMERGE_RC:-0}" ;;
esac
EOF
chmod +x "$MOCK_BIN/sudo" "$MOCK_BIN/emerge" || exit 1
PATH="$MOCK_BIN:$PATH"
export PATH

ok(){ :; }
warn(){ :; }

# Extrae las funciones reales; no se duplican sus implementaciones en las pruebas.
for fn in gentoo_use_atom_lines gentoo_write_use_flags gentoo_greetd_vt gentoo_firefox_package gentoo_emerge; do
  awk -v fn="$fn" '$0 ~ "^" fn "\\(\\)\\{" { p=1 } p { print } p && /^\}/ { exit }' "$INSTALLER" > "$TMP_ROOT/$fn.sh" || exit 1
  [ -s "$TMP_ROOT/$fn.sh" ] || exit 1
  . "$TMP_ROOT/$fn.sh" || exit 1
done

TEST_N=0
FAILURES=0
run_test(){
  _test_name=$1
  shift
  TEST_N=$((TEST_N+1))
  if "$@"; then
    printf 'ok %d - %s\n' "$TEST_N" "$_test_name"
  else
    printf 'not ok %d - %s\n' "$TEST_N" "$_test_name" >&2
    FAILURES=$((FAILURES+1))
  fi
}
assert_eq(){
  if [ "$1" != "$2" ]; then
    printf 'expected <%s>, got <%s>\n' "$2" "$1" >&2
    return 1
  fi
}
assert_file_has(){
  grep -Fq -- "$2" "$1" || {
    printf 'missing <%s> in %s\n' "$2" "$1" >&2
    return 1
  }
}

test_use_atom_lines(){
  _out="$TMP_ROOT/use-atoms.out"
  _expected="$TMP_ROOT/use-atoms.expected"
  gentoo_use_atom_lines 'sys-auth/seatd[server,elogind]' 'sys-apps/dbus' \
    'media-video/pipewire[-sound-server,-pipewire-alsa]' >"$_out" || return 1
  printf '%s\n' 'sys-auth/seatd server elogind' \
    'media-video/pipewire -sound-server -pipewire-alsa' >"$_expected" || return 1
  cmp -s "$_expected" "$_out"
}

set_gentoo_atoms(){
  GENTOO_SEATD='sys-auth/seatd[server,elogind]'
  GENTOO_DBUS='sys-apps/dbus[elogind]'
  GENTOO_PIPEWIRE='media-video/pipewire[sound-server,pipewire-alsa,elogind]'
  GENTOO_WIREPLUMBER='media-video/wireplumber[elogind]'
}

test_use_flags_directory_idempotent(){
  _case="$TMP_ROOT/use-directory"
  mkdir -p "$_case/package.use" || return 1
  DWL_GENTOO_USE_DEST="$_case/package.use"
  set_gentoo_atoms
  gentoo_write_use_flags || return 1
  _file="$_case/package.use/zz-dwl"
  [ -f "$_file" ] || return 1
  assert_file_has "$_file" 'sys-auth/seatd server elogind' || return 1
  assert_file_has "$_file" 'media-video/pipewire sound-server pipewire-alsa elogind' || return 1
  cp "$_file" "$_case/first" || return 1
  gentoo_write_use_flags || return 1
  cmp -s "$_case/first" "$_file" || return 1
  [ "$(wc -l < "$_file")" -eq 4 ]
}

test_use_flags_single_file_idempotent(){
  _case="$TMP_ROOT/use-file"
  mkdir -p "$_case" || return 1
  printf '%s\n' 'existing/package existing-flag' > "$_case/package.use" || return 1
  DWL_GENTOO_USE_DEST="$_case/package.use"
  set_gentoo_atoms
  gentoo_write_use_flags || return 1
  assert_file_has "$_case/package.use" 'existing/package existing-flag' || return 1
  assert_file_has "$_case/package.use" 'sys-auth/seatd server elogind' || return 1
  cp "$_case/package.use" "$_case/first" || return 1
  gentoo_write_use_flags || return 1
  cmp -s "$_case/first" "$_case/package.use"
}

test_use_flags_creates_directory(){
  _case="$TMP_ROOT/use-new"
  mkdir -p "$_case" || return 1
  DWL_GENTOO_USE_DEST="$_case/new-package.use"
  set_gentoo_atoms
  gentoo_write_use_flags || return 1
  [ -f "$_case/new-package.use/zz-dwl" ]
}

test_greetd_vt(){
  FAMILIA=gentoo; INIT_SYS=openrc
  assert_eq "$(gentoo_greetd_vt)" 7 || return 1
  INIT_SYS=systemd
  assert_eq "$(gentoo_greetd_vt)" 1 || return 1
  FAMILIA=devuan; INIT_SYS=openrc
  assert_eq "$(gentoo_greetd_vt)" 1
}

test_firefox_fallback(){
  gentoo_visible(){ [ "${1:-}" = 'www-client/firefox-bin' ]; }
  assert_eq "$(gentoo_firefox_package)" 'www-client/firefox-bin' || return 1
  gentoo_visible(){ return 1; }
  assert_eq "$(gentoo_firefox_package)" 'www-client/firefox'
}

test_emerge_pretend_and_ask(){
  _case="$TMP_ROOT/emerge"
  mkdir -p "$_case" || return 1
  WLR_LOG="$_case/pretend.log"
  EMERGE_LOG="$_case/emerge.log"
  SUDO_LOG="$_case/sudo.log"
  export WLR_LOG EMERGE_LOG SUDO_LOG
  : > "$EMERGE_LOG" || return 1
  DWL_NONINTERACTIVE=0
  gentoo_emerge 'media-video/pipewire[sound-server]' || return 1
  [ "$(wc -l < "$EMERGE_LOG")" -eq 2 ] || return 1
  assert_file_has "$EMERGE_LOG" '--ask --verbose' || return 1
  assert_file_has "$EMERGE_LOG" '--pretend' || return 1
  : > "$EMERGE_LOG" || return 1
  DWL_NONINTERACTIVE=1
  gentoo_emerge 'media-video/pipewire[sound-server]' || return 1
  assert_file_has "$EMERGE_LOG" '--ask=n' || return 1
}

test_emerge_stops_after_failed_pretend(){
  _case="$TMP_ROOT/emerge-failure"
  mkdir -p "$_case" || return 1
  WLR_LOG="$_case/pretend.log"
  EMERGE_LOG="$_case/emerge.log"
  SUDO_LOG="$_case/sudo.log"
  export WLR_LOG EMERGE_LOG SUDO_LOG
  : > "$EMERGE_LOG" || return 1
  MOCK_PRETEND_RC=1
  export MOCK_PRETEND_RC
  if gentoo_emerge 'media-video/pipewire[sound-server]'; then
    return 1
  fi
  [ "$(wc -l < "$EMERGE_LOG")" -eq 1 ] || return 1
  assert_file_has "$EMERGE_LOG" '--pretend'
}

test_static_safety_guards(){
  if grep -Fq 'rm -rf "${REAL_HOME:?}/dwl-instalador"' "$INSTALLER"; then
    return 1
  fi
  assert_file_has "$INSTALLER" 'vt = $GREETD_VT' || return 1
  assert_file_has "$INSTALLER" 'funtoo) FAMILIA="funtoo"' || return 1
  assert_file_has "$INSTALLER" 'Funtoo no esta soportado'
}

run_test 'USE atom lines' test_use_atom_lines
run_test 'USE flags directory is idempotent' test_use_flags_directory_idempotent
run_test 'USE flags single file is idempotent' test_use_flags_single_file_idempotent
run_test 'USE flags creates package.use directory' test_use_flags_creates_directory
run_test 'Gentoo OpenRC uses tty7 only' test_greetd_vt
run_test 'Firefox bin fallback' test_firefox_fallback
run_test 'emerge pretend and ask modes' test_emerge_pretend_and_ask
run_test 'emerge stops after failed pretend' test_emerge_stops_after_failed_pretend
run_test 'static safety guards' test_static_safety_guards

printf '1..%d\n' "$TEST_N"
[ "$FAILURES" -eq 0 ]
