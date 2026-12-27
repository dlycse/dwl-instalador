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
cat > "$MOCK_BIN/fc-list" <<'EOF'
#!/bin/sh
[ -z "${MOCK_FC_LIST:-}" ] || printf '%s\n' "$MOCK_FC_LIST"
exit "${MOCK_FC_LIST_RC:-0}"
EOF
chmod +x "$MOCK_BIN/sudo" "$MOCK_BIN/emerge" "$MOCK_BIN/fc-list" || exit 1
PATH="$MOCK_BIN:$PATH"
export PATH

ok(){ :; }
warn(){ :; }
info(){ :; }

# Extrae las funciones reales; no se duplican sus implementaciones en las pruebas.
for fn in gentoo_use_atom_lines gentoo_write_use_flags gentoo_greetd_vt gentoo_firefox_package gentoo_emerge dwl_filter_packages dwl_browser_command dwl_font_family nerd_font_github confirm_install; do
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
  DWL_SKIP_FIREFOX=0
  gentoo_visible(){ [ "${1:-}" = 'www-client/firefox-bin' ]; }
  assert_eq "$(gentoo_firefox_package)" 'www-client/firefox-bin' || return 1
  gentoo_visible(){ return 1; }
  assert_eq "$(gentoo_firefox_package)" 'www-client/firefox' || return 1
  DWL_SKIP_FIREFOX=1
  gentoo_visible(){ printf 'no debe consultar Portage al omitir Firefox\n' >&2; return 1; }
  assert_eq "$(gentoo_firefox_package)" ''
}

test_package_filter(){
  _out="$(dwl_filter_packages 'base-devel firefox nerd-fonts foot' firefox nerd-fonts)" || return 1
  assert_eq "$_out" 'base-devel foot'
}

test_font_fallback(){
  MOCK_FC_LIST='/usr/share/fonts/JetBrainsMonoNerd.ttf: JetBrainsMono Nerd Font'
  MOCK_FC_LIST_RC=0
  export MOCK_FC_LIST MOCK_FC_LIST_RC
  assert_eq "$(dwl_font_family)" 'JetBrainsMono Nerd Font' || return 1
  MOCK_FC_LIST='/usr/share/fonts/JetBrainsMono.ttf: JetBrains Mono'
  export MOCK_FC_LIST
  assert_eq "$(dwl_font_family)" 'JetBrains Mono' || return 1
  MOCK_FC_LIST=''
  MOCK_FC_LIST_RC=1
  export MOCK_FC_LIST MOCK_FC_LIST_RC
  assert_eq "$(dwl_font_family)" 'monospace' || return 1
  MOCK_FC_LIST_RC=0
  export MOCK_FC_LIST_RC
}

test_nerd_font_skip(){
  DWL_SKIP_NERD_FONTS=1
  REAL_HOME="$TMP_ROOT/nerd-home"
  mkdir -p "$REAL_HOME" || return 1
  curl(){ printf 'called\n' > "$TMP_ROOT/curl-called"; return 1; }
  nerd_font_github || return 1
  [ ! -e "$TMP_ROOT/curl-called" ]
}

test_cli_options(){
  sh "$INSTALLER" --without-firefox --without-nerd-fonts --help > "$TMP_ROOT/help.out" 2>&1 || return 1
  assert_file_has "$TMP_ROOT/help.out" '--without-firefox' || return 1
  assert_file_has "$TMP_ROOT/help.out" '--without-nerd-fonts' || return 1
  if sh "$INSTALLER" --opcion-invalida > "$TMP_ROOT/invalid.out" 2>&1; then
    return 1
  fi
  assert_file_has "$TMP_ROOT/invalid.out" 'Opcion no reconocida'
}

test_install_confirmation(){
  CYAN=""; R=""
  DWL_NONINTERACTIVE=1
  confirm_install "Instalar Firefox?" >/dev/null || return 1
  DWL_NONINTERACTIVE=0
  printf 'n\n' > "$TMP_ROOT/answer"
  if confirm_install "Instalar Firefox?" < "$TMP_ROOT/answer" >/dev/null; then
    return 1
  fi
  printf 's\n' > "$TMP_ROOT/answer"
  confirm_install "Instalar Firefox?" < "$TMP_ROOT/answer" >/dev/null || return 1
  : > "$TMP_ROOT/answer"
  confirm_install "Instalar Firefox?" < "$TMP_ROOT/answer" >/dev/null || return 1
  assert_file_has "$INSTALLER" 'Instalar Nerd Fonts?' || return 1
  assert_file_has "$INSTALLER" 'se veran peor esteticamente'
}

test_browser_detection(){
  _bin="$TMP_ROOT/browser-bin"
  mkdir -p "$_bin" || return 1
  for browser in firefox chromium; do
    printf '#!/bin/sh\nexit 0\n' > "$_bin/$browser" || return 1
    chmod +x "$_bin/$browser" || return 1
  done
  (
    PATH="$_bin"
    export PATH
    DWL_SKIP_FIREFOX=0
    assert_eq "$(dwl_browser_command)" firefox
  ) || return 1
  (
    PATH="$_bin"
    export PATH
    DWL_SKIP_FIREFOX=1
    assert_eq "$(dwl_browser_command)" chromium
  ) || return 1
  rm -f "$_bin/chromium" || return 1
  (
    PATH="$_bin"
    export PATH
    DWL_SKIP_FIREFOX=1
    assert_eq "$(dwl_browser_command)" firefox
  ) || return 1
  rm -f "$_bin/firefox" || return 1
  (
    PATH="$_bin"
    export PATH
    DWL_SKIP_FIREFOX=1
    if dwl_browser_command >/dev/null 2>&1; then exit 1; fi
  ) || return 1
}

test_browser_shortcut(){
  _case="$TMP_ROOT/keys"
  mkdir -p "$_case" || return 1
  awk '/^KEYS_FILE=/{p=1} p{print} p && /^rm -f /{exit}' "$INSTALLER" > "$_case/keys-block.sh" || return 1
  [ -s "$_case/keys-block.sh" ] || return 1
  for browser in firefox chromium wmenu-run; do
    _dir="$_case/$browser"
    mkdir -p "$_dir" || return 1
    printf '%s\n' 'static const Key keys[] = {' '  { MODKEY, XKB_KEY_b, spawn, SHCMD("old-browser &") },' '};' > "$_dir/config.h" || return 1
    (
      cd "$_dir" || exit 1
      BROWSER_CMD=$browser
      DWL_SKIP_FIREFOX=1
      . "$_case/keys-block.sh"
    ) || return 1
    grep -Fq "SHCMD(\"$browser &\")" "$_dir/config.h" || return 1
    if grep -Fq 'old-browser' "$_dir/config.h"; then return 1; fi
    grep -Fq 'XKB_KEY_r' "$_dir/config.h" || return 1
    [ "$(grep -c 'XKB_KEY_b' "$_dir/config.h")" -eq 1 ] || return 1
  done
  _dir="$_case/no-array"
  mkdir -p "$_dir" || return 1
  printf '%s\n' '  { MODKEY, XKB_KEY_b, spawn, SHCMD("old-browser &") },' > "$_dir/config.h" || return 1
  (
    cd "$_dir" || exit 1
    BROWSER_CMD=chromium
    . "$_case/keys-block.sh"
  ) || return 1
  grep -Fq 'old-browser' "$_dir/config.h"
}

test_browser_cheatsheet(){
  _case="$TMP_ROOT/cheatsheet"
  mkdir -p "$_case/home" || return 1
  awk '/^cat > "\$REAL_HOME\/Atajos.txt"/{p=1} p{print} p && /^sed -i/{exit}' "$INSTALLER" > "$_case/block.sh" || return 1
  [ -s "$_case/block.sh" ] || return 1
  (
    REAL_HOME="$_case/home"
    BROWSER_CMD=chromium
    . "$_case/block.sh"
  ) || return 1
  grep -Fq 'Super + B                chromium' "$_case/home/Atajos.txt" || return 1
  if grep -Fq '__BROWSER__' "$_case/home/Atajos.txt"; then return 1; fi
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

test_emerge_retry_keeps_output(){
  if grep -Fq 'gentoo_emerge "$p" >/dev/null 2>&1' "$INSTALLER"; then
    printf 'emerge retry output is suppressed\n' >&2
    return 1
  fi
  assert_file_has "$INSTALLER" 'gentoo_emerge "$p" || warn "No se pudo instalar: $p"'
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
run_test 'Firefox fallback and omission' test_firefox_fallback
run_test 'Optional package filtering' test_package_filter
run_test 'Font family fallback' test_font_fallback
run_test 'Nerd Fonts download omission' test_nerd_font_skip
run_test 'CLI options and help' test_cli_options
run_test 'Install confirmation and aesthetic warning' test_install_confirmation
run_test 'Browser detection for Super+B' test_browser_detection
run_test 'Browser shortcut replacement and fallback' test_browser_shortcut
run_test 'Browser name in shortcuts cheatsheet' test_browser_cheatsheet
run_test 'emerge pretend and ask modes' test_emerge_pretend_and_ask
run_test 'emerge stops after failed pretend' test_emerge_stops_after_failed_pretend
run_test 'emerge retry keeps output visible' test_emerge_retry_keeps_output
run_test 'static safety guards' test_static_safety_guards

printf '1..%d\n' "$TEST_N"
[ "$FAILURES" -eq 0 ]
