#!/bin/sh
# Pruebas sin root de la deteccion y de los servicios Devuan.
# No instala paquetes, no arranca init y no toca /etc, /usr o /run reales.
set -u

TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
INSTALLER="$REPO_DIR/install-dwl.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dwl-devuan-tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
MOCK_BIN="$TMP_ROOT/mock-bin"
mkdir -p "$MOCK_BIN" || exit 1

# Extrae las funciones reales del instalador, en vez de duplicarlas en las pruebas.
awk '/^detect_devuan_init\(\)\{/{p=1} p{print} p && /^\}/{exit}' "$INSTALLER" > "$TMP_ROOT/detect.sh" || exit 1
awk '/^apt_disponible\(\)\{/{p=1} p{print} p && /^\}/{exit}' "$INSTALLER" > "$TMP_ROOT/apt-available.sh" || exit 1
awk '/^greeter_repo_available\(\)\{/{p=1} p{print} p && /^\}/{exit}' "$INSTALLER" > "$TMP_ROOT/greeter-repo.sh" || exit 1
awk '/^# ---------- Servicios nativos de Devuan ----------$/{p=1} /^# ---------- Gestor de sesion ya instalado/{p=0} p{print}' "$INSTALLER" > "$TMP_ROOT/services.sh" || exit 1
awk '/^wlroots_libinput133_fix\(\)\{/{p=1} p{print} p && /^\}/{exit}' "$INSTALLER" > "$TMP_ROOT/wlroots-fix.sh" || exit 1
[ -s "$TMP_ROOT/detect.sh" ] && [ -s "$TMP_ROOT/apt-available.sh" ] && [ -s "$TMP_ROOT/greeter-repo.sh" ] && [ -s "$TMP_ROOT/services.sh" ] && [ -s "$TMP_ROOT/wlroots-fix.sh" ] || exit 1

# Comandos simulados. MOCK_LOG registra cualquier llamada accidental a sv,
# systemctl, rc-service, etc.; las pruebas pueden afirmar que no ocurrio.
cat > "$MOCK_BIN/mock-command" <<'EOF'
#!/bin/sh
name=${0##*/}
printf '%s %s\n' "$name" "$*" >> "$MOCK_LOG"
case "$name" in
  ps)
    if [ "${1:-}" = "-p" ]; then printf '%s\n' "${MOCK_PID1_ARGS:-init}"; else printf '%s\n' "${MOCK_PS_COMM:-init}"; fi
    ;;
  pgrep) exit "${MOCK_PGREP_RC:-1}" ;;
  sleep) exit 0 ;;
  sv) exit "${MOCK_SV_RC:-0}" ;;
  update-rc.d) exit "${MOCK_UPDATE_RC_RC:-0}" ;;
  apt-get)
    if [ "${1:-}" = "-s" ]; then
      [ -z "${MOCK_APT_SIM:-}" ] || printf '%b\n' "$MOCK_APT_SIM"
      exit "${MOCK_APT_SIM_RC:-0}"
    fi
    if [ "${MOCK_CHECK_POLICY:-0}" = "1" ]; then
      [ -x "$DWL_DEVUAN_USR/sbin/policy-rc.d" ] || exit 92
      "$DWL_DEVUAN_USR/sbin/policy-rc.d" >/dev/null 2>&1
      [ "$?" -eq 101 ] || exit 94
      "$DWL_DEVUAN_USR/sbin/policy-rc.d" demo start >/dev/null 2>&1
      [ "$?" -eq 101 ] || exit 93
    fi
    exit "${MOCK_APT_RC:-0}"
    ;;
  apt-cache)
    [ "${1:-}" = "policy" ] || exit 0
    pkg=$2
    case " ${MOCK_APT_AVAILABLE:-} " in
      *" $pkg "*) printf '  Candidate: 1\n' ;;
      *) printf '  Candidate: (none)\n' ;;
    esac
    ;;
  pkg-config)
    if [ "${1:-}" = "--atleast-version=1.33.0" ] && [ "${2:-}" = "libinput" ]; then
      exit "${MOCK_LIBINPUT_133_RC:-1}"
    fi
    exit 0
    ;;
  service) exit "${MOCK_SERVICE_RC:-0}" ;;
  rc-service) exit "${MOCK_RC_SERVICE_RC:-0}" ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$MOCK_BIN/mock-command" || exit 1
for tool in ps pgrep pkill sleep sv service update-rc.d rc-update rc-service setupcon cpsv trigger_sv apt-get apt-cache pkg-config; do
  ln -s mock-command "$MOCK_BIN/$tool" || exit 1
done

# sudo se simula como ejecucion directa: todos los caminos apuntan a TMP_ROOT.
sudo(){ "$@"; }
ok(){ :; }
warn(){ :; }

# Cargar solo las funciones; el instalador completo sigue siendo interactivo.
unset DWL_DEVUAN_ETC DWL_DEVUAN_VAR DWL_DEVUAN_USR DWL_DEVUAN_LOCAL DWL_DEVUAN_RUN DWL_DEVUAN_PROC DWL_DEVUAN_SBIN
. "$TMP_ROOT/detect.sh"
. "$TMP_ROOT/apt-available.sh"
. "$TMP_ROOT/greeter-repo.sh"
. "$TMP_ROOT/services.sh"
. "$TMP_ROOT/wlroots-fix.sh"

new_case(){
  CASE=$(mktemp -d "$TMP_ROOT/case.XXXXXX") || return 1
  mkdir -p "$CASE/etc/runit/runsvdir/default" "$CASE/etc/sv" "$CASE/etc/init.d" \
    "$CASE/etc/default" "$CASE/etc/conf.d" "$CASE/usr/bin" "$CASE/usr/sbin" "$CASE/usr/lib/runit" \
    "$CASE/usr/local/sbin" "$CASE/var/log" "$CASE/run" "$CASE/proc/1" "$CASE/sbin" || return 1
  printf '%s\n' '# mock run_sysv_scripts: override-sysv.d' > "$CASE/usr/lib/runit/run_sysv_scripts"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/greetd"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/sbin/openrc-run"
  chmod +x "$CASE/usr/bin/greetd" "$CASE/usr/sbin/openrc-run" || return 1
  DWL_DEVUAN_ETC="$CASE/etc"
  DWL_DEVUAN_VAR="$CASE/var"
  DWL_DEVUAN_USR="$CASE/usr"
  DWL_DEVUAN_LOCAL="$CASE/usr/local"
  DWL_DEVUAN_RUN="$CASE/run"
  DWL_DEVUAN_PROC="$CASE/proc"
  DWL_DEVUAN_SBIN="$CASE/sbin"
  PATH="$CASE/usr/bin:$CASE/usr/sbin:$MOCK_BIN:/usr/bin:/bin"
  MOCK_LOG="$CASE/mock.log"
  : > "$MOCK_LOG"
  export DWL_DEVUAN_ETC DWL_DEVUAN_VAR DWL_DEVUAN_USR DWL_DEVUAN_LOCAL DWL_DEVUAN_RUN DWL_DEVUAN_PROC DWL_DEVUAN_SBIN
  export PATH MOCK_LOG
  INIT_SYS=sysvinit
  IN_SESSION=0
  DEFERRED=0
  FINAL_ERROR=0
  DEV_UAN_DEFERRED_SERVICES=""
  DEV_UAN_DEFERRED_DISABLE=""
  GREETD_BIN="$CASE/usr/bin/greetd"
  KB_LAYOUT=latam
  KB_CONSOLE=la-latin1
  MOCK_PS_COMM=init
  MOCK_PID1_ARGS=/sbin/init
  MOCK_PGREP_RC=1
  MOCK_SV_RC=0
  MOCK_UPDATE_RC_RC=0
  MOCK_SERVICE_RC=0
  MOCK_RC_SERVICE_RC=0
  MOCK_APT_RC=0
  MOCK_APT_SIM=""
  MOCK_APT_SIM_RC=0
  MOCK_APT_AVAILABLE=""
  MOCK_CHECK_POLICY=0
  MOCK_LIBINPUT_133_RC=1
  export MOCK_PS_COMM MOCK_PID1_ARGS MOCK_PGREP_RC MOCK_SV_RC MOCK_UPDATE_RC_RC MOCK_SERVICE_RC MOCK_RC_SERVICE_RC MOCK_APT_RC MOCK_APT_SIM MOCK_APT_SIM_RC MOCK_APT_AVAILABLE MOCK_CHECK_POLICY MOCK_LIBINPUT_133_RC
}

assert_eq(){
  if [ "$1" != "$2" ]; then
    printf 'expected <%s>, got <%s>\n' "$2" "$1" >&2
    return 1
  fi
}
assert_contains(){
  if ! grep -Fq "$2" "$1"; then
    printf 'missing <%s> in %s\n' "$2" "$1" >&2
    return 1
  fi
}
assert_not_contains(){
  if [ -f "$1" ] && grep -Fq "$2" "$1"; then
    printf 'unexpected <%s> in %s\n' "$2" "$1" >&2
    return 1
  fi
}
assert_no_command(){
  [ -f "$1" ] || return 0
  if awk -v wanted="$2" '$1 == wanted { found=1 } END { exit(found ? 0 : 1) }' "$1"; then
    printf 'unexpected command %s in %s\n' "$2" "$1" >&2
    return 1
  fi
  return 0
}
assert_no_sv(){
  assert_no_command "$MOCK_LOG" sv
}
assert_no_deferred_activation(){
  assert_no_command "$MOCK_LOG" sv || return 1
  assert_no_command "$MOCK_LOG" trigger_sv || return 1
  assert_no_command "$MOCK_LOG" service || return 1
  assert_no_command "$MOCK_LOG" rc-service || return 1
  assert_no_command "$MOCK_LOG" systemctl || return 1
}

pid1_init(){
  printf 'init\n' > "$CASE/proc/1/comm"
  printf '/sbin/init\0' > "$CASE/proc/1/cmdline"
  : > "$CASE/sbin/sysvinit"
  chmod +x "$CASE/sbin/sysvinit"
  ln -s "$CASE/sbin/sysvinit" "$CASE/sbin/init"
}

test_detect_sysvinit(){
  new_case || return 1
  pid1_init || return 1
  detect_devuan_init || return 1
  assert_eq "$INIT_SYS" sysvinit
}

test_detect_openrc_with_sysv_pid1(){
  new_case || return 1
  pid1_init || return 1
  mkdir -p "$CASE/run/openrc" || return 1
  # rc-update instalado por si solo no basta; /run/openrc si es runtime.
  detect_devuan_init || return 1
  assert_eq "$INIT_SYS" openrc
}

test_detect_openrc_pid1_name(){
  new_case || return 1
  printf 'openrc\n' > "$CASE/proc/1/comm"
  printf '/sbin/init\0' > "$CASE/proc/1/cmdline"
  MOCK_PS_COMM=openrc
  export MOCK_PS_COMM
  detect_devuan_init || return 1
  assert_eq "$INIT_SYS" openrc
}

test_detect_rejects_unknown_init_target(){
  new_case || return 1
  printf 'init\n' > "$CASE/proc/1/comm"
  printf '/sbin/init\0' > "$CASE/proc/1/cmdline"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/sbin/custom-init"
  chmod +x "$CASE/sbin/custom-init" || return 1
  ln -s "$CASE/sbin/custom-init" "$CASE/sbin/init" || return 1
  MOCK_PS_COMM=init
  export MOCK_PS_COMM
  if detect_devuan_init; then
    printf 'unknown init target was accepted as %s\n' "$INIT_SYS" >&2
    return 1
  fi
  return 0
}

test_detect_systemd_runtime_is_rejected(){
  new_case || return 1
  pid1_init || return 1
  mkdir -p "$CASE/run/systemd/system" || return 1
  detect_devuan_init || return 1
  assert_eq "$INIT_SYS" systemd
}

test_detect_runit(){
  new_case || return 1
  printf 'runsvdir\n' > "$CASE/proc/1/comm"
  printf '/sbin/runsvdir\0' > "$CASE/proc/1/cmdline"
  detect_devuan_init || return 1
  assert_eq "$INIT_SYS" runit
}

test_detect_rejects_unknown_pid1(){
  new_case || return 1
  printf 'python\n' > "$CASE/proc/1/comm"
  # Una cadena runit en argumentos no cambia la identidad del ejecutable.
  printf '/usr/bin/python /tmp/runit-test\0' > "$CASE/proc/1/cmdline"
  MOCK_PS_COMM=python
  export MOCK_PS_COMM
  if detect_devuan_init; then
    printf 'unknown PID 1 was accepted as %s\n' "$INIT_SYS" >&2
    return 1
  fi
  return 0
}

test_detect_rejects_unknown_pid1_with_runtime_markers(){
  new_case || return 1
  printf 'python\n' > "$CASE/proc/1/comm"
  printf '/usr/bin/python\0' > "$CASE/proc/1/cmdline"
  mkdir -p "$CASE/run/runit" "$CASE/run/openrc" || return 1
  MOCK_PS_COMM=runsvdir
  export MOCK_PS_COMM
  if detect_devuan_init; then
    printf 'unknown PID 1 was accepted from runtime markers\n' >&2
    return 1
  fi
  return 0
}

test_detect_rejects_unknown_pid1_with_runit_init_link(){
  new_case || return 1
  printf 'python\n' > "$CASE/proc/1/comm"
  printf '/usr/bin/python\0' > "$CASE/proc/1/cmdline"
  mkdir -p "$CASE/usr/lib/runit" || return 1
  printf '#!/bin/sh\n' > "$CASE/usr/lib/runit/runit-init"
  chmod +x "$CASE/usr/lib/runit/runit-init" || return 1
  ln -s "$CASE/usr/lib/runit/runit-init" "$CASE/sbin/init" || return 1
  if detect_devuan_init; then
    printf 'unknown PID 1 inherited runit from /sbin/init\n' >&2
    return 1
  fi
  return 0
}

test_detect_sysvinit_ignores_installed_runit_dir(){
  new_case || return 1
  pid1_init || return 1
  mkdir -p "$CASE/run/runit" || return 1
  detect_devuan_init || return 1
  assert_eq "$INIT_SYS" sysvinit
}

test_detect_sysvinit_ignores_runsvdir_service(){
  new_case || return 1
  pid1_init || return 1
  MOCK_PS_COMM=runsvdir
  export MOCK_PS_COMM
  detect_devuan_init || return 1
  assert_eq "$INIT_SYS" sysvinit
}

test_detect_rejects_unknown_generic_init(){
  new_case || return 1
  printf 'init\n' > "$CASE/proc/1/comm"
  printf '/sbin/custom-init\0' > "$CASE/proc/1/cmdline"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/sbin/custom-init"
  chmod +x "$CASE/sbin/custom-init" || return 1
  ln -s "$CASE/sbin/custom-init" "$CASE/sbin/init" || return 1
  MOCK_PS_COMM=init
  export MOCK_PS_COMM
  if detect_devuan_init; then
    printf 'unknown generic init was accepted as %s\n' "$INIT_SYS" >&2
    return 1
  fi
  return 0
}

make_wlroots_fixture(){
  _wlt_root="$CASE/wlroots"
  mkdir -p "$_wlt_root/backend/libinput" "$_wlt_root/include/wlr/types" || return 1
  _wlt_i=0
  : > "$_wlt_root/backend/libinput/meson.build"
  while [ "$_wlt_i" -lt 32 ]; do
    printf '%s\n' '# padding' >> "$_wlt_root/backend/libinput/meson.build"
    _wlt_i=$((_wlt_i+1))
  done
  printf '\t%s\n' "'HAVE_LIBINPUT_SWITCH_KEYPAD_SLIDE'," "libinput.version().version_compare('>=1.30.901')" >> "$_wlt_root/backend/libinput/meson.build"
  printf '%s\n' ')' >> "$_wlt_root/backend/libinput/meson.build"
  _wlt_i=0
  : > "$_wlt_root/backend/libinput/switch.c"
  while [ "$_wlt_i" -lt 36 ]; do
    printf '%s\n' '# padding' >> "$_wlt_root/backend/libinput/switch.c"
    _wlt_i=$((_wlt_i+1))
  done
  printf '\t\t%s\n' '*out = WLR_SWITCH_TYPE_KEYPAD_SLIDE;' 'return true;' >> "$_wlt_root/backend/libinput/switch.c"
  printf '%s\n' '#endif' >> "$_wlt_root/backend/libinput/switch.c"
  printf '\t%s\n' '}' 'return false;' >> "$_wlt_root/backend/libinput/switch.c"
  printf '%s\n' '}' >> "$_wlt_root/backend/libinput/switch.c"
  _wlt_i=0
  : > "$_wlt_root/include/wlr/types/wlr_switch.h"
  while [ "$_wlt_i" -lt 36 ]; do
    printf '%s\n' '# padding' >> "$_wlt_root/include/wlr/types/wlr_switch.h"
    _wlt_i=$((_wlt_i+1))
  done
  printf '\t%s\n' 'WLR_SWITCH_TYPE_LID,' 'WLR_SWITCH_TYPE_TABLET_MODE,' 'WLR_SWITCH_TYPE_KEYPAD_SLIDE,' >> "$_wlt_root/include/wlr/types/wlr_switch.h"
  printf '%s\n' '};' '' 'enum wlr_switch_state {' >> "$_wlt_root/include/wlr/types/wlr_switch.h"
  git -C "$_wlt_root" init -q || return 1
  git -C "$_wlt_root" config user.email test@example.invalid || return 1
  git -C "$_wlt_root" config user.name test || return 1
  git -C "$_wlt_root" add . || return 1
  git -C "$_wlt_root" commit -qm base
}

test_wlroots_libinput133_fix(){
  new_case || return 1
  make_wlroots_fixture || return 1
  WLR_SRC_DIR="$CASE"
  WLR_LOG="$CASE/wlroots-build.log"
  MOCK_LIBINPUT_133_RC=0
  export MOCK_LIBINPUT_133_RC
  wlroots_libinput133_fix || return 1
  grep -q 'HAVE_LIBINPUT_SWITCH_CAMERA_LENS_COVER' "$CASE/wlroots/backend/libinput/meson.build" || return 1
  grep -q 'case LIBINPUT_SWITCH_CAMERA_LENS_COVER:' "$CASE/wlroots/backend/libinput/switch.c" || return 1
  grep -q 'WLR_SWITCH_TYPE_CAMERA_LENS_COVER' "$CASE/wlroots/include/wlr/types/wlr_switch.h" || return 1
  git -C "$CASE/wlroots" diff --check || return 1
  git -C "$CASE/wlroots" diff > "$CASE/first.diff" || return 1
  wlroots_libinput133_fix || return 1
  git -C "$CASE/wlroots" diff > "$CASE/second.diff" || return 1
  cmp "$CASE/first.diff" "$CASE/second.diff" || return 1
  git -C "$CASE/wlroots" reset --hard -q HEAD || return 1
  MOCK_LIBINPUT_133_RC=1
  export MOCK_LIBINPUT_133_RC
  wlroots_libinput133_fix || return 1
  git -C "$CASE/wlroots" diff --quiet || return 1
}

test_greeter_repo_devuan_allows_agreety_fallback(){
  new_case || return 1
  FAMILIA=devuan
  MOCK_APT_AVAILABLE=greetd
  export MOCK_APT_AVAILABLE
  greeter_repo_available || return 1
}

test_greeter_repo_debian_still_requires_tuigreet(){
  new_case || return 1
  FAMILIA=debian
  MOCK_APT_AVAILABLE=greetd
  export MOCK_APT_AVAILABLE
  if greeter_repo_available; then
    printf 'Debian accepted greetd without tuigreet\n' >&2
    return 1
  fi
  return 0
}

test_greeter_repo_devuan_rejects_missing_greetd(){
  new_case || return 1
  FAMILIA=devuan
  if greeter_repo_available; then
    printf 'Devuan accepted a missing greetd and tuigreet\n' >&2
    return 1
  fi
  return 0
}

test_sysv_service_commands(){
  new_case || return 1
  INIT_SYS=sysvinit
  printf '#!/bin/sh\nexit 0\n' > "$CASE/etc/init.d/greetd"
  chmod +x "$CASE/etc/init.d/greetd" || return 1
  devuan_service_control greetd enable || return 1
  devuan_service_control greetd start || return 1
  assert_contains "$MOCK_LOG" 'update-rc.d greetd defaults' || return 1
  assert_contains "$MOCK_LOG" 'update-rc.d greetd enable' || return 1
  assert_contains "$MOCK_LOG" 'service greetd start' || return 1
  assert_not_contains "$MOCK_LOG" systemctl
}

test_openrc_service_commands(){
  new_case || return 1
  INIT_SYS=openrc
  printf '#!/bin/sh\nexit 0\n' > "$CASE/etc/init.d/greetd"
  chmod +x "$CASE/etc/init.d/greetd" || return 1
  devuan_service_control greetd enable || return 1
  devuan_service_control greetd start || return 1
  assert_contains "$MOCK_LOG" 'rc-update add greetd default' || return 1
  assert_contains "$MOCK_LOG" 'rc-service greetd start' || return 1
  assert_not_contains "$MOCK_LOG" systemctl
}

test_runit_enable_and_templates(){
  new_case || return 1
  INIT_SYS=runit
  mkdir -p "$CASE/etc/sv/greetd" || return 1
  printf '#!/bin/sh\nexec greetd\n' > "$CASE/etc/sv/greetd/run"
  chmod +x "$CASE/etc/sv/greetd/run" || return 1
  ln -s "$CASE/etc/runit/runsvdir/default" "$CASE/etc/service" || return 1
  devuan_runit_enable greetd || return 1
  [ -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  [ ! -e "$CASE/etc/sv/greetd/down" ] || return 1
  assert_no_sv || return 1
  # La prueba de plantilla parte sin un run nativo; uno nativo se conserva.
  rm "$CASE/etc/sv/greetd/run" || return 1
  devuan_write_greetd_runit || return 1
  assert_contains "$CASE/etc/sv/greetd/run" "exec $GREETD_BIN -c $CASE/etc/greetd/config.toml"
  sh -n "$CASE/etc/sv/greetd/run" || return 1
}

test_runit_deferred_session(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  ln -s "$CASE/etc/runit/runsvdir/default" "$CASE/etc/service" || return 1
  devuan_configure_greetd || return 1
  [ "$DEFERRED" -eq 1 ] || return 1
  [ -f "$CASE/etc/sv/greetd/down" ] || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  assert_no_sv || return 1
  assert_not_contains "$CASE/etc/runit/2" 'dwl-devuan-runit-deferred'
  assert_contains "$MOCK_LOG" 'update-rc.d dwl-devuan-runit-deferred defaults'
  assert_contains "$CASE/etc/dwl-devuan-runit-deferred.conf" 'ENABLE_SERVICES="greetd"'
  assert_contains "$CASE/etc/init.d/dwl-devuan-runit-deferred" '# Required-Start:    $remote_fs'
  assert_contains "$CASE/etc/init.d/dwl-devuan-runit-deferred" '# Required-Stop:     $remote_fs'
  [ -f "$CASE/etc/runit/override-sysv.d/greetd.block" ] || return 1
  [ -f "$CASE/etc/runit/override-sysv.d/lightdm.block" ] || return 1
  # El wrapper SysV se ejecuta despues, simulando el siguiente arranque;
  # no se ha modificado /etc/runit/2 ni el init activo.
  DWL_DEVUAN_ROOT="$CASE" "$CASE/etc/init.d/dwl-devuan-runit-deferred" start || return 1
  [ ! -e "$CASE/etc/sv/greetd/down" ] || return 1
  [ -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  assert_no_deferred_activation || return 1
  assert_no_command "$MOCK_LOG" cpsv || return 1
}

test_runit_active_greetd_run_is_preserved(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  mkdir -p "$CASE/etc/runit/runsvdir/default" "$CASE/usr/share/runit/sv.current/greetd" || return 1
  printf '#!/bin/sh\n# native active greetd\nexec greetd\n' > "$CASE/usr/share/runit/sv.current/greetd/run"
  chmod +x "$CASE/usr/share/runit/sv.current/greetd/run" || return 1
  cp "$CASE/usr/share/runit/sv.current/greetd/run" "$CASE/greetd.before" || return 1
  ln -s "$CASE/etc/runit/runsvdir/default" "$CASE/etc/service" || return 1
  ln -s "$CASE/usr/share/runit/sv.current/greetd" "$CASE/etc/runit/runsvdir/default/greetd" || return 1
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  devuan_configure_greetd || return 1
  cmp "$CASE/greetd.before" "$CASE/usr/share/runit/sv.current/greetd/run" || return 1
  assert_no_sv || return 1
}

test_runit_native_unlinked_run_is_preserved(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  mkdir -p "$CASE/etc/sv/greetd" || return 1
  printf '#!/bin/sh\n# native unlinked greetd\nexec greetd\n' > "$CASE/etc/sv/greetd/run"
  chmod +x "$CASE/etc/sv/greetd/run" || return 1
  cp "$CASE/etc/sv/greetd/run" "$CASE/greetd.before" || return 1
  devuan_write_greetd_runit || return 1
  cmp "$CASE/greetd.before" "$CASE/etc/sv/greetd/run" || return 1
  [ ! -e "$CASE/etc/sv/greetd/run.pre-dwl" ] || return 1
}

test_runit_custom_default_runsvdir(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  mkdir -p "$CASE/etc/runit/runsvdir/default" "$CASE/etc/runit/runsvdir/custom" || return 1
  printf 'custom\n' > "$CASE/etc/runit/default.runsvdir"
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  ln -s "$CASE/etc/runit/runsvdir/default" "$CASE/etc/service" || return 1
  devuan_configure_greetd || return 1
  # Simula runsvchdir al iniciar: el helper debe seguir /etc/service.
  rm "$CASE/etc/service" || return 1
  ln -s "$CASE/etc/runit/runsvdir/custom" "$CASE/etc/service" || return 1
  DWL_DEVUAN_ROOT="$CASE" "$CASE/etc/init.d/dwl-devuan-runit-deferred" start || return 1
  [ -L "$CASE/etc/runit/runsvdir/custom/greetd" ] || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
}

test_runit_deferred_preserves_manual_service_dir(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  ln -s "$CASE/etc/runit/runsvdir/default" "$CASE/etc/service" || return 1
  mkdir -p "$CASE/etc/sv/greetd" "$CASE/etc/runit/runsvdir/default/greetd" || return 1
  printf '#!/bin/sh\nexec greetd\n' > "$CASE/etc/sv/greetd/run"
  printf '#!/bin/sh\n# manual\nexec greetd\n' > "$CASE/etc/runit/runsvdir/default/greetd/run"
  chmod +x "$CASE/etc/sv/greetd/run" "$CASE/etc/runit/runsvdir/default/greetd/run" || return 1
  : > "$CASE/etc/runit/runsvdir/default/greetd/down"
  DEV_UAN_DEFERRED_SERVICES=greetd
  devuan_install_runit_deferred || return 1
  DWL_DEVUAN_ROOT="$CASE" "$CASE/etc/init.d/dwl-devuan-runit-deferred" start || return 1
  [ -d "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  [ ! -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  [ -f "$CASE/etc/runit/runsvdir/default/greetd/down" ] || return 1
}

test_runit_solo_rejects_deferred(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  mkdir -p "$CASE/etc/runit/runsvdir/solo" || return 1
  printf 'solo\n' > "$CASE/etc/runit/default.runsvdir"
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  ln -s "$CASE/etc/runit/runsvdir/solo" "$CASE/etc/service" || return 1
  if devuan_configure_greetd; then
    printf 'solo runlevel accepted deferred activation\n' >&2
    return 1
  fi
  [ ! -e "$CASE/etc/sv/greetd/down" ] || return 1
  [ ! -e "$CASE/etc/init.d/dwl-devuan-runit-deferred" ] || return 1
  assert_no_sv
}

test_runit_base_services_deferred(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  for tool in dbus-daemon seatd chronyd; do
    printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/$tool"
    chmod +x "$CASE/usr/bin/$tool" || return 1
  done
  for svc in dbus seatd chronyd; do
    mkdir -p "$CASE/etc/sv/$svc" || return 1
    printf '#!/bin/sh\n# native %s definition\n' "$svc" > "$CASE/etc/sv/$svc/run"
    chmod +x "$CASE/etc/sv/$svc/run" || return 1
    cp "$CASE/etc/sv/$svc/run" "$CASE/$svc.before"
  done
  devuan_enable_base_services || return 1
  printf '%s\n' "$DEV_UAN_DEFERRED_SERVICES" > "$CASE/deferred.list"
  assert_contains "$CASE/deferred.list" dbus || return 1
  assert_contains "$CASE/deferred.list" seatd || return 1
  assert_contains "$CASE/deferred.list" chronyd || return 1
  assert_no_deferred_activation || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/dbus" ] || return 1
  for svc in dbus seatd chronyd; do
    cmp "$CASE/$svc.before" "$CASE/etc/sv/$svc/run" || return 1
  done
}

test_runit_missing_base_service_deferred_without_start(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  for tool in dbus-daemon seatd chronyd; do
    printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/$tool"
    chmod +x "$CASE/usr/bin/$tool" || return 1
  done
  devuan_enable_base_services || return 1
  [ -x "$CASE/etc/sv/dbus/run" ] || return 1
  [ -x "$CASE/etc/sv/seatd/run" ] || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/dbus" ] || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/seatd" ] || return 1
  assert_no_deferred_activation
}

test_runit_deferred_cpsv_materializes_without_activation(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  # cpsv 'a' solo materializa la plantilla en CPSV_DEST; no enlaza el
  # runsvdir ni arranca el servicio. El mock conserva esa semantica.
  cat > "$CASE/usr/bin/cpsv" <<'EOF'
#!/bin/sh
printf 'cpsv %s\n' "$*" >> "$MOCK_LOG"
[ "$1" = "a" ] || exit 0
mkdir -p "$CPSV_DEST/$2" || exit 1
cp -a "$CPSV_SOURCE/$2/." "$CPSV_DEST/$2/" || exit 1
EOF
  chmod +x "$CASE/usr/bin/cpsv" || return 1
  for tool in dbus-daemon seatd chronyd; do
    printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/$tool"
    chmod +x "$CASE/usr/bin/$tool" || return 1
  done
  for svc in dbus seatd chronyd; do
    mkdir -p "$CASE/usr/share/runit/sv/$svc" || return 1
    printf '#!/bin/sh\n# package template\n' > "$CASE/usr/share/runit/sv/$svc/run"
    chmod +x "$CASE/usr/share/runit/sv/$svc/run" || return 1
  done
  devuan_enable_base_services || return 1
  assert_contains "$MOCK_LOG" 'cpsv a dbus' || return 1
  assert_no_deferred_activation || return 1
  for svc in dbus seatd chronyd; do
    [ -x "$CASE/etc/sv/$svc/run" ] || return 1
    [ ! -e "$CASE/etc/runit/runsvdir/default/$svc" ] || return 1
    [ ! -e "$CASE/etc/sv/$svc/down" ] || return 1
  done
}

test_runit_deferred_preserves_existing_sysv_block(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  mkdir -p "$CASE/etc/runit/override-sysv.d" || return 1
  printf '# administracion local\n' > "$CASE/etc/runit/override-sysv.d/greetd.block"
  cp "$CASE/etc/runit/override-sysv.d/greetd.block" "$CASE/block.before" || return 1
  DEV_UAN_DEFERRED_SERVICES=greetd
  devuan_install_runit_deferred || return 1
  cmp "$CASE/block.before" "$CASE/etc/runit/override-sysv.d/greetd.block" || return 1
  [ -f "$CASE/etc/runit/override-sysv.d/lightdm.block" ] || return 1
  assert_no_deferred_activation || return 1
}

test_runit_deferred_failure_removes_new_blocks(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  DEV_UAN_DEFERRED_SERVICES=greetd
  MOCK_UPDATE_RC_RC=1
  export MOCK_UPDATE_RC_RC
  if devuan_install_runit_deferred; then
    printf 'deferred runit setup hidden an update-rc.d failure\n' >&2
    return 1
  fi
  [ ! -e "$CASE/etc/runit/override-sysv.d/greetd.block" ] || return 1
  [ ! -e "$CASE/etc/runit/override-sysv.d/lightdm.block" ] || return 1
}

test_keyboard_xkb(){
  new_case || return 1
  INIT_SYS=openrc
  printf 'XKBLAYOUT="us"\nXKBVARIANT=""\n' > "$CASE/etc/default/keyboard"
  printf 'keymap="us"\n' > "$CASE/etc/conf.d/keymaps"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/etc/init.d/keymaps"
  chmod +x "$CASE/etc/init.d/keymaps" || return 1
  devuan_configure_keyboard || return 1
  assert_contains "$CASE/etc/default/keyboard" 'XKBLAYOUT="latam"'
  assert_not_contains "$CASE/etc/default/keyboard" 'XKBLAYOUT="la-latin1"'
  assert_contains "$CASE/etc/conf.d/keymaps" 'keymap="la-latin1"'
  assert_contains "$MOCK_LOG" setupcon
  assert_not_contains "$MOCK_LOG" loadkeys
}

test_native_sysv_greetd_is_preserved(){
  new_case || return 1
  INIT_SYS=sysvinit
  IN_SESSION=1
  printf '#!/bin/sh\nDAEMON=%s\n# native package script\n' "$GREETD_BIN" > "$CASE/etc/init.d/greetd"
  chmod +x "$CASE/etc/init.d/greetd" || return 1
  cp "$CASE/etc/init.d/greetd" "$CASE/native.before"
  devuan_write_greetd_sysv || return 1
  cmp "$CASE/native.before" "$CASE/etc/init.d/greetd" || return 1
  assert_contains "$CASE/etc/X11/default-display-manager" "$GREETD_BIN"
}

test_native_sysv_init_d_script_is_preserved(){
  new_case || return 1
  INIT_SYS=sysvinit
  IN_SESSION=1
  printf '#!/bin/sh\n### BEGIN INIT INFO\n### END INIT INFO\n. /lib/init/init-d-script\n# native package script\n' > "$CASE/etc/init.d/greetd"
  chmod +x "$CASE/etc/init.d/greetd" || return 1
  cp "$CASE/etc/init.d/greetd" "$CASE/native.before"
  devuan_write_greetd_sysv || return 1
  cmp "$CASE/native.before" "$CASE/etc/init.d/greetd" || return 1
  assert_contains "$CASE/etc/X11/default-display-manager" "$GREETD_BIN"
}

test_openrc_native_service_is_preserved(){
  new_case || return 1
  INIT_SYS=openrc
  printf '#!%s\n# native openrc greetd\n' "$CASE/usr/sbin/openrc-run" > "$CASE/etc/init.d/greetd"
  chmod +x "$CASE/etc/init.d/greetd" || return 1
  cp "$CASE/etc/init.d/greetd" "$CASE/native.before"
  devuan_write_greetd_openrc || return 1
  cmp "$CASE/native.before" "$CASE/etc/init.d/greetd" || return 1
  [ ! -e "$CASE/etc/init.d/greetd.pre-dwl" ] || return 1
}

test_openrc_greetd_template(){
  new_case || return 1
  INIT_SYS=openrc
  devuan_write_greetd_openrc || return 1
  assert_contains "$CASE/etc/init.d/greetd" "#!$CASE/usr/sbin/openrc-run"
  assert_contains "$CASE/etc/init.d/greetd" 'supervisor=supervise-daemon'
  assert_contains "$CASE/etc/init.d/greetd" "command=\"$GREETD_BIN\""
  sh -n "$CASE/etc/init.d/greetd" || return 1
  assert_not_contains "$MOCK_LOG" systemctl
}

test_generated_sysv_greetd_template(){
  new_case || return 1
  INIT_SYS=sysvinit
  devuan_write_greetd_sysv || return 1
  assert_contains "$CASE/etc/init.d/greetd" "DAEMON=\"$GREETD_BIN\""
  assert_contains "$CASE/etc/init.d/greetd" start-stop-daemon
  assert_contains "$CASE/etc/init.d/greetd" '# Required-Start:    $local_fs $remote_fs'
  assert_contains "$CASE/etc/init.d/greetd" '# Required-Stop:     $local_fs $remote_fs'
  sh -n "$CASE/etc/init.d/greetd" || return 1
  assert_contains "$CASE/etc/X11/default-display-manager" "$GREETD_BIN"
}

test_runit_non_session_start(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=0
  mkdir -p "$CASE/etc/sv/greetd/supervise" || return 1
  printf '#!/bin/sh\nexec greetd\n' > "$CASE/etc/sv/greetd/run"
  chmod +x "$CASE/etc/sv/greetd/run" || return 1
  ln -s "$CASE/etc/runit/runsvdir/default" "$CASE/etc/service" || return 1
  devuan_configure_greetd || return 1
  [ "$DEFERRED" -eq 0 ] || return 1
  assert_contains "$MOCK_LOG" 'sv restart'
  assert_not_contains "$MOCK_LOG" systemctl
}

test_runit_deferred_rejects_without_override_support(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  printf '#!/bin/sh\n# runit boot\n' > "$CASE/etc/runit/2"
  printf '%s\n' '# old run_sysv_scripts without overrides' > "$CASE/usr/lib/runit/run_sysv_scripts"
  if devuan_install_runit_deferred; then
    printf 'deferred runit was accepted without override-sysv.d support\n' >&2
    return 1
  fi
  [ ! -e "$CASE/etc/init.d/dwl-devuan-runit-deferred" ] || return 1
  [ ! -e "$CASE/etc/runit/override-sysv.d" ] || return 1
}

test_runit_no_emulate_refuses_deferred(){
  new_case || return 1
  INIT_SYS=runit
  IN_SESSION=1
  printf '#!/bin/sh\n# unchanged\n' > "$CASE/etc/runit/2"
  : > "$CASE/etc/runit/no.emulate.sysv"
  ln -s "$CASE/etc/runit/runsvdir/default" "$CASE/etc/service" || return 1
  if devuan_configure_greetd; then
    printf 'deferred runit was accepted with no.emulate.sysv\n' >&2
    return 1
  fi
  [ ! -e "$CASE/etc/sv/greetd/down" ] || return 1
  assert_not_contains "$CASE/etc/runit/2" 'dwl-devuan-runit-deferred'
  assert_no_sv
}

test_deferred_apt_restores_existing_policy(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=1
  APT_LOCK=""
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/sbin/policy-rc.d"
  chmod 640 "$CASE/usr/sbin/policy-rc.d" || return 1
  cp "$CASE/usr/sbin/policy-rc.d" "$CASE/policy.before" || return 1
  devuan_apt_install install -y demo || return 1
  cmp "$CASE/policy.before" "$CASE/usr/sbin/policy-rc.d" || return 1
  [ "$(stat -c %a "$CASE/usr/sbin/policy-rc.d")" = 640 ] || return 1
  assert_contains "$MOCK_LOG" 'apt-get install -y demo'
  [ -z "$(find "$CASE/usr/sbin" -name 'policy-rc.d.dwl-install-backup.*' -print)" ] || return 1
}

test_deferred_apt_restores_policy_on_failure(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=1
  APT_LOCK=""
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/sbin/policy-rc.d"
  cp "$CASE/usr/sbin/policy-rc.d" "$CASE/policy.before" || return 1
  MOCK_APT_RC=1
  export MOCK_APT_RC
  if devuan_apt_install install -y demo; then
    printf 'mock apt failure was hidden\n' >&2
    return 1
  fi
  cmp "$CASE/policy.before" "$CASE/usr/sbin/policy-rc.d" || return 1
}

test_deferred_apt_protects_sysv_session_too(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=sysvinit
  IN_SESSION=1
  APT_LOCK=""
  devuan_apt_install install -y demo || return 1
  [ ! -e "$CASE/usr/sbin/policy-rc.d" ] || return 1
  assert_contains "$MOCK_LOG" 'apt-get install -y demo'
}

test_deferred_apt_removes_temporary_policy(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=1
  APT_LOCK=""
  MOCK_CHECK_POLICY=1
  export MOCK_CHECK_POLICY
  devuan_apt_install install -y demo || return 1
  [ ! -e "$CASE/usr/sbin/policy-rc.d" ] || return 1
  assert_contains "$MOCK_LOG" 'apt-get install -y demo'
}

test_deferred_apt_rejects_systemd_transaction(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=1
  APT_LOCK=""
  MOCK_APT_SIM='Inst systemd [1] [2]'
  export MOCK_APT_SIM
  if devuan_apt_install install -y demo; then
    printf 'APT transaction with systemd was not rejected\n' >&2
    return 1
  fi
  [ ! -e "$CASE/usr/sbin/policy-rc.d" ] || return 1
  assert_not_contains "$MOCK_LOG" 'apt-get install -y demo'
}

test_deferred_apt_allows_libsystemd0_library(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=sysvinit
  IN_SESSION=1
  APT_LOCK=""
  # libseat-dev -> libseat1 -> libsystemd0: la biblioteca no es el daemon.
  MOCK_APT_SIM='Inst libseat-dev\nInst libseat1\nInst libsystemd0:amd64 [1] [2]'
  export MOCK_APT_SIM
  devuan_apt_install install -y libseat-dev || return 1
  assert_contains "$MOCK_LOG" 'apt-get install -y libseat-dev'
}

test_deferred_apt_rejects_init_swap(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=1
  APT_LOCK=""
  MOCK_APT_SIM='Remv runit-init [1]\nInst sysvinit-core [1] [2]'
  export MOCK_APT_SIM
  if devuan_apt_install install -y demo; then
    printf 'APT transaction that changes init was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y demo'
}

test_deferred_apt_allows_standalone_audio_transaction(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst libpipewire-0.3-modules\nInst pipewire-bin\nInst pipewire\nInst libwireplumber-0.5-0\nInst wireplumber\nInst systemd-standalone-sysusers\nInst systemd-standalone-tmpfiles\nInst libsystemd0:amd64'
  export MOCK_APT_SIM
  devuan_apt_install install -y pipewire wireplumber || return 1
  assert_contains "$MOCK_LOG" 'apt-get install -y pipewire wireplumber'
}

test_deferred_apt_rejects_audio_systemd_alternative(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst pipewire\nInst wireplumber\nInst systemd [1] [2]'
  export MOCK_APT_SIM
  if devuan_apt_install install -y pipewire wireplumber; then
    printf 'APT audio transaction selecting systemd was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y pipewire wireplumber'
}

test_deferred_apt_rejects_systemd_component(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst pipewire\nInst systemd-resolved:amd64'
  export MOCK_APT_SIM
  if devuan_apt_install install -y pipewire; then
    printf 'APT transaction with a systemd component was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y pipewire'
}

test_deferred_apt_rejects_systemd_removal(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst systemd-standalone-sysusers\nRemv systemd [1]'
  export MOCK_APT_SIM
  if devuan_apt_install install -y systemd-standalone-sysusers; then
    printf 'APT transaction removing systemd was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y systemd-standalone-sysusers'
}

test_deferred_apt_allows_active_init_upgrade(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst runit [2.1.2-56] [2.3.1-6]\nInst runit-services [0.9.1] [0.10.0]'
  export MOCK_APT_SIM
  devuan_apt_install install -y runit runit-services || return 1
  assert_contains "$MOCK_LOG" 'apt-get install -y runit runit-services'
}

test_deferred_apt_rejects_new_alternate_init(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=sysvinit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst openrc-init'
  export MOCK_APT_SIM
  if devuan_apt_install install -y openrc-init; then
    printf 'APT transaction installing an alternate init was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y openrc-init'
}

test_deferred_apt_rejects_new_active_init_package(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst runit-init'
  export MOCK_APT_SIM
  if devuan_apt_install install -y runit-init; then
    printf 'APT transaction installing a new init package was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y runit-init'
}

test_deferred_apt_rejects_systemd_sysv(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=sysvinit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst systemd-sysv [1] [2]'
  export MOCK_APT_SIM
  if devuan_apt_install install -y systemd-sysv; then
    printf 'APT transaction installing systemd-sysv was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y systemd-sysv'
}

test_deferred_apt_rejects_simulation_failure(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Inst libsystemd0'
  MOCK_APT_SIM_RC=1
  export MOCK_APT_SIM MOCK_APT_SIM_RC
  if devuan_apt_install install -y demo; then
    printf 'APT simulation failure was hidden\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y demo'
}

test_deferred_apt_rejects_init_purge(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  MOCK_APT_SIM='Purg runit-init [1]'
  export MOCK_APT_SIM
  if devuan_apt_install install -y demo; then
    printf 'APT transaction purging an init was not rejected\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y demo'
}

test_deferred_apt_rejects_parser_failure(){
  new_case || return 1
  FAMILIA=devuan
  INIT_SYS=runit
  IN_SESSION=0
  APT_LOCK=""
  awk(){ return 1; }
  if devuan_apt_install install -y demo; then
    printf 'APT simulation parser failure was hidden\n' >&2
    return 1
  fi
  assert_not_contains "$MOCK_LOG" 'apt-get install -y demo'
}

COUNT=0
FAILURES=0
run_test(){
  COUNT=$((COUNT+1))
  if ( "$@" ); then
    printf 'ok %d - %s\n' "$COUNT" "$1"
  else
    printf 'not ok %d - %s\n' "$COUNT" "$1" >&2
    FAILURES=$((FAILURES+1))
  fi
}

run_test test_detect_sysvinit
run_test test_detect_openrc_with_sysv_pid1
run_test test_detect_openrc_pid1_name
run_test test_detect_rejects_unknown_init_target
run_test test_detect_systemd_runtime_is_rejected
run_test test_detect_runit
run_test test_detect_rejects_unknown_pid1
run_test test_detect_rejects_unknown_pid1_with_runtime_markers
run_test test_detect_rejects_unknown_pid1_with_runit_init_link
run_test test_detect_sysvinit_ignores_installed_runit_dir
run_test test_detect_sysvinit_ignores_runsvdir_service
run_test test_detect_rejects_unknown_generic_init
run_test test_wlroots_libinput133_fix
run_test test_greeter_repo_devuan_allows_agreety_fallback
run_test test_greeter_repo_debian_still_requires_tuigreet
run_test test_greeter_repo_devuan_rejects_missing_greetd
run_test test_sysv_service_commands
run_test test_openrc_service_commands
run_test test_runit_enable_and_templates
run_test test_runit_deferred_session
run_test test_runit_active_greetd_run_is_preserved
run_test test_runit_native_unlinked_run_is_preserved
run_test test_runit_custom_default_runsvdir
run_test test_runit_deferred_preserves_manual_service_dir
run_test test_runit_solo_rejects_deferred
run_test test_runit_base_services_deferred
run_test test_runit_missing_base_service_deferred_without_start
run_test test_runit_deferred_cpsv_materializes_without_activation
run_test test_runit_deferred_preserves_existing_sysv_block
run_test test_runit_deferred_failure_removes_new_blocks
run_test test_keyboard_xkb
run_test test_native_sysv_greetd_is_preserved
run_test test_native_sysv_init_d_script_is_preserved
run_test test_openrc_native_service_is_preserved
run_test test_openrc_greetd_template
run_test test_generated_sysv_greetd_template
run_test test_runit_non_session_start
run_test test_runit_deferred_rejects_without_override_support
run_test test_runit_no_emulate_refuses_deferred
run_test test_deferred_apt_restores_existing_policy
run_test test_deferred_apt_restores_policy_on_failure
run_test test_deferred_apt_protects_sysv_session_too
run_test test_deferred_apt_removes_temporary_policy
run_test test_deferred_apt_rejects_systemd_transaction
run_test test_deferred_apt_allows_libsystemd0_library
run_test test_deferred_apt_rejects_init_swap
run_test test_deferred_apt_allows_standalone_audio_transaction
run_test test_deferred_apt_rejects_audio_systemd_alternative
run_test test_deferred_apt_rejects_systemd_component
run_test test_deferred_apt_rejects_systemd_removal
run_test test_deferred_apt_allows_active_init_upgrade
run_test test_deferred_apt_rejects_new_alternate_init
run_test test_deferred_apt_rejects_new_active_init_package
run_test test_deferred_apt_rejects_systemd_sysv
run_test test_deferred_apt_rejects_simulation_failure
run_test test_deferred_apt_rejects_init_purge
run_test test_deferred_apt_rejects_parser_failure

printf '1..%d\n' "$COUNT"
[ "$FAILURES" -eq 0 ] || exit 1
exit 0
