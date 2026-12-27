#!/bin/sh
# Pruebas POSIX sin root de Artix, Alpine y Slackware.
# Extrae las funciones reales del instalador y usa un root temporal.
set -u

TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
INSTALLER="$REPO_DIR/install-dwl.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dwl-nonsystemd-tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
MOCK_BIN="$TMP_ROOT/mock-bin"
mkdir -p "$MOCK_BIN" || exit 1

cat > "$MOCK_BIN/mock-command" <<'EOF'
#!/bin/sh
name=${0##*/}
[ -z "${MOCK_LOG:-}" ] || printf '%s %s\n' "$name" "$*" >> "$MOCK_LOG"
case "$name" in
  rc-update)
    if [ "${1:-}" = "show" ]; then printf 'default | greetd dbus seatd\n'; fi
    exit "${MOCK_RC_UPDATE_RC:-0}"
    ;;
  rc-service) exit "${MOCK_RC_SERVICE_RC:-0}" ;;
  sv)
    if [ "${1:-}" = "status" ]; then printf 'run: test service\n'; fi
    exit "${MOCK_SV_RC:-0}"
    ;;
  s6) exit "${MOCK_S6_RC:-0}" ;;
  dinitctl) exit "${MOCK_DINITCTL_RC:-0}" ;;
  sleep|loadkeys) exit 0 ;;
  pgrep) exit 1 ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$MOCK_BIN/mock-command" || exit 1
for tool in rc-update rc-service sv s6 dinitctl sleep loadkeys pgrep; do
  ln -s mock-command "$MOCK_BIN/$tool" || exit 1
done
cat > "$MOCK_BIN/apk" <<'EOF'
#!/bin/sh
[ -z "${MOCK_LOG:-}" ] || printf 'apk %s\n' "$*" >> "$MOCK_LOG"
mode=${MOCK_APK_MODE:-none}
cmd=${1:-}
[ "$#" -eq 0 ] || shift
case "$cmd" in
  policy)
    pkg=${1:-}
    case "$mode:$pkg" in
      series:wlroots0.20-dev) printf 'wlroots0.20-dev policy:\n0.20.3-r1:\nrepo\n' ;;
      legacy:wlroots-dev) printf 'V:0.20.2-r0\n' ;;
      old:wlroots-dev) printf '0.19.2-r0:\n' ;;
    esac
    ;;
  search)
    for pkg in "$@"; do :; done
    case "$mode:$pkg" in
      series:wlroots0.20-dev) printf 'wlroots0.20-dev-0.20.3-r1\n' ;;
      legacy:wlroots-dev) printf 'wlroots-dev-0.20.2-r0\n' ;;
      old:wlroots-dev) printf 'wlroots-dev-0.19.2-r0\n' ;;
    esac
    ;;
esac
exit 0
EOF
chmod +x "$MOCK_BIN/apk" || exit 1

sudo(){
  [ -z "${MOCK_LOG:-}" ] || printf 'sudo %s\n' "$*" >> "$MOCK_LOG"
  "$@"
}
ok(){ :; }
warn(){ :; }
info(){ :; }

awk '/^detect_native_init\(\)\{/{p=1} p{print} p && /^\}/{exit}' "$INSTALLER" > "$TMP_ROOT/detect.sh" || exit 1
awk '/^wlr_repo_check\(\)\{/{p=1} p{print} p && /^\}/{exit}' "$INSTALLER" > "$TMP_ROOT/wlr.sh" || exit 1
awk '/^# ---------- Init nativos: Artix, Alpine y Slackware ----------$/{p=1} /^# ---------- Servicios nativos de Devuan ----------$/{p=0} p{print}' "$INSTALLER" > "$TMP_ROOT/native.sh" || exit 1
[ -s "$TMP_ROOT/detect.sh" ] && [ -s "$TMP_ROOT/wlr.sh" ] && [ -s "$TMP_ROOT/native.sh" ] || exit 1
. "$TMP_ROOT/detect.sh" || exit 1
. "$TMP_ROOT/wlr.sh" || exit 1
. "$TMP_ROOT/native.sh" || exit 1
# No hay gestos de otros gestores en estas pruebas de servicio.
dm_installed(){ return 1; }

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
assert_log_has(){
  grep -F -- "$2" "$1" >/dev/null 2>&1 || {
    printf 'missing log <%s> in %s\n' "$2" "$1" >&2
    return 1
  }
}
assert_log_lacks(){
  if grep -F -- "$2" "$1" >/dev/null 2>&1; then
    printf 'unexpected log <%s> in %s\n' "$2" "$1" >&2
    return 1
  fi
}

new_case(){
  CASE=$(mktemp -d "$TMP_ROOT/case.XXXXXX") || return 1
  mkdir -p "$CASE/etc/init.d" "$CASE/etc/runlevels" "$CASE/etc/conf.d" \
    "$CASE/etc/rc.d" "$CASE/etc/runit/sv" "$CASE/etc/runit/runsvdir/default" \
    "$CASE/etc/s6/sv" "$CASE/etc/s6/adminsv/default/contents.d" \
    "$CASE/etc/dinit.d/boot.d" "$CASE/usr/bin" "$CASE/usr/lib/dinit.d" \
    "$CASE/usr/local/sbin" "$CASE/var/log" "$CASE/run/runit/service" \
    "$CASE/proc/1" "$CASE/sbin" || return 1
  printf 'id:3:initdefault:\n' > "$CASE/etc/inittab"
  printf '#!/bin/sh\nif [ -x /etc/rc.d/rc.4.local ]; then\n  exec /bin/bash /etc/rc.d/rc.4.local\nfi\n' > "$CASE/etc/rc.d/rc.4"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/greetd"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/dbus-daemon"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/seatd"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/chronyd"
  chmod +x "$CASE/usr/bin/"* || return 1
  DWL_NATIVE_ETC="$CASE/etc"
  DWL_NATIVE_RUN="$CASE/run"
  DWL_NATIVE_VAR="$CASE/var"
  DWL_NATIVE_USR="$CASE/usr"
  DWL_NATIVE_LOCAL="$CASE/usr/local"
  DWL_NATIVE_SBIN="$CASE/sbin"
  DWL_NATIVE_PROC="$CASE/proc"
  DWL_SYSTEMD_DIR="$CASE/no-systemd"
  PATH="$CASE/usr/bin:$MOCK_BIN:/usr/bin:/bin"
  MOCK_LOG="$CASE/commands.log"
  : > "$MOCK_LOG"
  export DWL_NATIVE_ETC DWL_NATIVE_RUN DWL_NATIVE_VAR DWL_NATIVE_USR \
    DWL_NATIVE_LOCAL DWL_NATIVE_SBIN DWL_NATIVE_PROC DWL_SYSTEMD_DIR PATH MOCK_LOG
  GREETD_BIN="$CASE/usr/bin/greetd"
  GREETD_VT=7
  IN_SESSION=0
  DEFERRED=0
  GREETD_BOOT_ONLY=0
  FINAL_ERROR=0
  NATIVE_DEFERRED_SERVICES=""
}

set_pid1(){
  _sp_name=$1
  printf '%s\n' "$_sp_name" > "$CASE/proc/1/comm"
  printf '/sbin/%s\0' "$_sp_name" > "$CASE/proc/1/cmdline"
  ln -sf "$_sp_name" "$CASE/sbin/init"
}

test_detect_artix_inits(){
  for pair in 'openrc-init openrc' 'runit-init runit' 's6-svscan s6' 'dinit dinit'; do
    new_case || return 1
    set -- $pair
    FAMILIA=artix
    set_pid1 "$1"
    detect_native_init || return 1
    assert_eq "$INIT_SYS" "$2" || return 1
  done
}

test_detect_alpine_slackware_and_systemd(){
  new_case || return 1
  FAMILIA=alpine
  set_pid1 init
  mkdir -p "$CASE/run/openrc"
  detect_native_init || return 1
  assert_eq "$INIT_SYS" openrc || return 1
  new_case || return 1
  FAMILIA=slackware
  set_pid1 init
  detect_native_init || return 1
  assert_eq "$INIT_SYS" slackware || return 1
  new_case || return 1
  FAMILIA=artix
  set_pid1 systemd
  detect_native_init || return 1
  assert_eq "$INIT_SYS" systemd
}

test_openrc_backend(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=openrc
  native_write_openrc_service greetd /usr/bin/greetd '-c /etc/greetd/config.toml' || return 1
  [ -x "$CASE/etc/init.d/greetd" ] || return 1
  native_init_enable_boot greetd || return 1
  native_init_start greetd || return 1
  assert_log_has "$MOCK_LOG" 'rc-update add greetd default' || return 1
  assert_log_has "$MOCK_LOG" 'rc-service greetd start'
}

test_runit_backend(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=runit
  native_write_runit_service greetd /usr/bin/greetd '-c /etc/greetd/config.toml' || return 1
  native_runit_enable_now greetd || return 1
  native_init_start greetd || return 1
  [ -L "$CASE/run/runit/service/greetd" ] || return 1
  [ -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  assert_log_has "$MOCK_LOG" 'sv start'
}

test_s6_backend(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=s6
  native_write_s6_service greetd /usr/bin/greetd '-c /etc/greetd/config.toml' || return 1
  [ "$(cat "$CASE/etc/s6/adminsv/greetd/type")" = longrun ] || return 1
  native_init_enable_boot greetd || return 1
  native_s6_live_install || return 1
  native_init_start greetd || return 1
  assert_log_has "$MOCK_LOG" 's6 repo sync' || return 1
  assert_log_has "$MOCK_LOG" 's6 set enable greetd' || return 1
  assert_log_has "$MOCK_LOG" 's6 live start greetd'
}

test_dinit_backend(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=dinit
  native_write_dinit_service greetd /usr/bin/greetd '-c /etc/greetd/config.toml' || return 1
  native_init_enable_boot greetd || return 1
  native_init_start greetd || return 1
  native_init_status greetd || return 1
  [ -L "$CASE/etc/dinit.d/boot.d/greetd" ] || return 1
  assert_log_has "$MOCK_LOG" 'dinitctl start greetd' || return 1
  assert_log_has "$MOCK_LOG" 'dinitctl is-started greetd' || return 1
  assert_log_lacks "$MOCK_LOG" 'dinitctl enable'
}

test_runit_reuses_native_logind_alias(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=runit
  mkdir -p "$CASE/etc/runit/sv/seatd" "$CASE/etc/runit/runsvdir/default" || return 1
  printf '#!/bin/sh\nexec /usr/bin/seatd\n' > "$CASE/etc/runit/sv/seatd/run" || return 1
  chmod 755 "$CASE/etc/runit/sv/seatd/run" || return 1
  ln -s seatd "$CASE/etc/runit/sv/logind" || return 1
  ln -s ../../sv/logind "$CASE/etc/runit/runsvdir/default/logind" || return 1
  native_service_exists seatd || return 1
  assert_eq "$(native_runit_boot_target seatd)" logind || return 1
  native_init_enable_boot seatd || return 1
  [ -L "$CASE/etc/runit/runsvdir/default/logind" ] || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/seatd" ] && [ ! -L "$CASE/etc/runit/runsvdir/default/seatd" ] || return 1
  native_runit_enable_now seatd || return 1
  [ -L "$CASE/run/runit/service/logind" ] || return 1
  [ ! -e "$CASE/run/runit/service/seatd" ] && [ ! -L "$CASE/run/runit/service/seatd" ] || return 1
  native_init_start seatd || return 1
  assert_log_has "$MOCK_LOG" 'sv start ' || return 1
  assert_log_has "$MOCK_LOG" 'logind' || return 1
  native_init_disable_boot seatd || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/logind" ] && [ ! -L "$CASE/etc/runit/runsvdir/default/logind" ]
}

test_dinit_reuses_native_logind_bundle(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=dinit
  mkdir -p "$CASE/etc/dinit.d" || return 1
  cat > "$CASE/etc/dinit.d/seatd" <<'EOF'
type = process
command = /usr/bin/seatd
EOF
  cat > "$CASE/etc/dinit.d/logind" <<'EOF'
type = internal
depends-on = seatd
EOF
  native_service_exists seatd || return 1
  assert_eq "$(native_dinit_boot_target seatd)" logind || return 1
  native_init_enable_boot seatd || return 1
  [ -L "$CASE/etc/dinit.d/boot.d/logind" ] || return 1
  [ ! -e "$CASE/etc/dinit.d/boot.d/seatd" ] && [ ! -L "$CASE/etc/dinit.d/boot.d/seatd" ] || return 1
  native_init_start seatd || return 1
  native_init_status seatd || return 1
  assert_log_has "$MOCK_LOG" 'dinitctl start logind' || return 1
  assert_log_has "$MOCK_LOG" 'dinitctl is-started logind' || return 1
  native_init_disable_boot seatd || return 1
  [ ! -e "$CASE/etc/dinit.d/boot.d/logind" ] && [ ! -L "$CASE/etc/dinit.d/boot.d/logind" ]
}

test_openrc_preserves_native_boot_runlevel(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=openrc
  native_write_openrc_service seatd /usr/bin/seatd '' || return 1
  mkdir -p "$CASE/etc/runlevels/boot" || return 1
  ln -s ../init.d/seatd "$CASE/etc/runlevels/boot/seatd" || return 1
  native_init_enable_boot seatd || return 1
  assert_log_lacks "$MOCK_LOG" 'rc-update add seatd default' || return 1
  native_init_disable_boot seatd || return 1
  assert_log_has "$MOCK_LOG" 'rc-update del seatd boot'
}

test_slackware_backend(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  native_ensure_service greetd || return 1
  [ -x "$CASE/etc/rc.d/rc.4.greetd" ] || return 1
  [ ! -e "$CASE/etc/rc.d/rc.greetd" ] || return 1
  sh -n "$CASE/etc/rc.d/rc.4.greetd" || return 1
  native_init_enable_boot greetd || return 1
  assert_file_has "$CASE/etc/rc.d/rc.4.local" 'greetd/config.toml' || return 1
  assert_file_has "$CASE/etc/rc.d/rc.4.local" 'exec ' || return 1
  cmp -s "$CASE/etc/rc.d/rc.4.greetd" "$CASE/etc/rc.d/rc.4.local" || return 1
  assert_file_has "$CASE/etc/inittab" 'id:4:initdefault:' || return 1
  native_init_enable_boot greetd || return 1
  [ "$(grep -c '^exec ' "$CASE/etc/rc.d/rc.4.local")" -eq 1 ] || return 1
  if native_init_start greetd; then
    printf 'greetd was started through the non-native live path\n' >&2
    return 1
  fi
  assert_log_lacks "$MOCK_LOG" 'rc.greetd start'
}

test_slackware_native_greetd_boot_is_preserved(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  cat > "$CASE/etc/rc.d/rc.4.greetd" <<'EOF'
#!/bin/sh
# native SBo marker
exec /usr/bin/greetd -c /etc/greetd/config.toml
EOF
  chmod 644 "$CASE/etc/rc.d/rc.4.greetd" || return 1
  native_ensure_service greetd || return 1
  native_init_enable_boot greetd || return 1
  assert_file_has "$CASE/etc/rc.d/rc.4.local" 'native SBo marker' || return 1
  [ ! -e "$CASE/etc/rc.d/rc.greetd" ] || return 1
  [ -x "$CASE/etc/rc.d/rc.4.local" ]
}

test_slackware_greetd_configuration_defers_live_start(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware; IN_SESSION=0
  native_configure_greetd || return 1
  [ "$DEFERRED" -eq 1 ] && [ "$GREETD_BOOT_ONLY" -eq 1 ] || return 1
  [ -f "$CASE/etc/rc.d/rc.4.local" ] || return 1
  [ ! -e "$CASE/etc/rc.d/rc.greetd" ] || return 1
  [ ! -e "$CASE/usr/local/sbin/dwl-enable-greetd" ] || return 1
  assert_log_lacks "$MOCK_LOG" 'rc.greetd start'
}

test_native_definition_is_preserved(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=openrc
  printf '#!/sbin/openrc-run\n# native marker\n' > "$CASE/etc/init.d/greetd"
  native_write_openrc_service greetd /usr/bin/other '' || return 1
  assert_file_has "$CASE/etc/init.d/greetd" 'native marker'
}

test_deferred_runit_does_not_start(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=runit; IN_SESSION=1
  native_configure_greetd || return 1
  [ "$DEFERRED" -eq 1 ] || return 1
  [ ! -e "$CASE/run/runit/service/greetd" ] || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/greetd" ] && [ ! -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  assert_log_lacks "$MOCK_LOG" 'sv ' || return 1
  assert_file_has "$CASE/etc/runit/rc.local" 'install-dwl-boot.d' || return 1
  assert_file_has "$CASE/etc/runit/install-dwl-boot.d/greetd" 'ln -sfn' || return 1
  [ -x "$CASE/usr/local/sbin/dwl-enable-greetd" ]
}

test_deferred_s6_does_not_install_live(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=s6; IN_SESSION=1
  native_configure_greetd || return 1
  [ "$DEFERRED" -eq 1 ] || return 1
  assert_log_lacks "$MOCK_LOG" 's6 live' || return 1
  assert_log_has "$MOCK_LOG" 's6 set enable greetd' || return 1
  [ -x "$CASE/usr/local/sbin/dwl-enable-greetd" ]
}

test_s6_reuses_native_bundle(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=s6
  mkdir -p "$CASE/etc/s6/sv/logind/contents.d" "$CASE/etc/s6/sv/seatd-srv" || return 1
  printf 'bundle\n' > "$CASE/etc/s6/sv/logind/type"
  : > "$CASE/etc/s6/sv/logind/contents.d/seatd"
  printf 'longrun\n' > "$CASE/etc/s6/sv/seatd-srv/type"
  native_service_exists seatd || return 1
  assert_eq "$(native_s6_boot_target seatd)" logind || return 1
  native_init_enable_boot seatd || return 1
  assert_log_has "$MOCK_LOG" 's6 set enable logind' || return 1
  [ ! -e "$CASE/etc/s6/adminsv/seatd/type" ]
}

test_deferred_runit_uses_boot_hook_only(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=runit; IN_SESSION=1
  native_write_runit_service greetd /usr/bin/greetd '-c /etc/greetd/config.toml' || return 1
  native_configure_greetd || return 1
  native_configure_greetd || return 1
  [ "$(grep -c '^# install-dwl: runit boot hooks$' "$CASE/etc/runit/rc.local")" -eq 1 ] || return 1
  [ ! -e "$CASE/etc/runit/runsvdir/default/greetd" ] && [ ! -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  [ ! -e "$CASE/run/runit/service/greetd" ] || return 1
  assert_log_lacks "$MOCK_LOG" 'sv start' || return 1
  # Simula el hook completo de rc.local al arrancar: solo crea el enlace
  # default; el runsvdir activo decide entonces si lo supervisa.
  sh -n "$CASE/etc/runit/rc.local" || return 1
  sh "$CASE/etc/runit/rc.local" || return 1
  [ -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  [ ! -e "$CASE/run/runit/service/greetd" ] || return 1
}

test_deferred_runit_disable_preserves_live_link(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=runit; IN_SESSION=1
  native_write_runit_service greetd /usr/bin/greetd '-c /etc/greetd/config.toml' || return 1
  native_runit_enable_now greetd || return 1
  native_init_disable_boot greetd || return 1
  [ -L "$CASE/etc/runit/runsvdir/default/greetd" ] || return 1
  [ -L "$CASE/run/runit/service/greetd" ] || return 1
  assert_file_has "$CASE/etc/runit/install-dwl-boot.d/greetd" 'rm -f' || return 1
  assert_log_lacks "$MOCK_LOG" 'sv down'
}

test_slackware_honors_existing_local_hook(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  printf '#!/bin/sh\n# custom greetd hook\nexec /usr/bin/greetd\n' > "$CASE/etc/rc.d/rc.4.local"
  native_ensure_service greetd || return 1
  native_init_enable_boot greetd || return 1
  assert_file_has "$CASE/etc/rc.d/rc.4.local" 'custom greetd hook' || return 1
  assert_log_lacks "$MOCK_LOG" 'rc.4 start'
}

test_slackware_refuses_to_replace_other_local_manager(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  printf '#!/bin/sh\nexec /usr/bin/sddm\n' > "$CASE/etc/rc.d/rc.4.local"
  native_ensure_service greetd || return 1
  if native_init_enable_boot greetd; then
    printf 'an existing non-greetd rc.4.local was replaced\n' >&2
    return 1
  fi
  assert_file_has "$CASE/etc/rc.d/rc.4.local" 'sddm'
}

test_detect_rejects_unknown_pid1_with_stale_init_link(){
  new_case || return 1
  FAMILIA=artix
  set_pid1 python
  ln -sf runit-init "$CASE/sbin/init"
  INIT_SYS=
  if detect_native_init; then
    printf 'unknown PID 1 was classified from a stale init link\n' >&2
    return 1
  fi
  [ -z "${INIT_SYS:-}" ]
}

test_slackware_uses_native_rc_names(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  cat > "$CASE/etc/rc.d/rc.messagebus" <<'EOF'
#!/bin/sh
printf '%s\n' "$0 $*" >> "$MOCK_LOG"
case "${1:-}" in
  start) exit 0 ;;
  stop) exit 0 ;;
  status) exit 0 ;;
esac
EOF
  chmod +x "$CASE/etc/rc.d/rc.messagebus" || return 1
  native_service_exists dbus || return 1
  assert_eq "$(slackware_rc_name dbus)" messagebus || return 1
  native_init_start dbus || return 1
  assert_log_has "$MOCK_LOG" 'rc.messagebus start' || return 1
  cat > "$CASE/etc/rc.d/rc.chrony" <<'EOF'
#!/bin/sh
printf '%s\n' "$0 $*" >> "$MOCK_LOG"
case "${1:-}" in
  status) exit 0 ;;
esac
EOF
  chmod +x "$CASE/etc/rc.d/rc.chrony" || return 1
  native_init_status chrony || return 1
  assert_log_has "$MOCK_LOG" 'rc.chrony status'
}

test_slackware_local_dbus_uses_messagebus_name(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  native_write_slackware_service dbus /usr/bin/dbus-daemon '--system --nofork' || return 1
  [ -f "$CASE/etc/rc.d/rc.messagebus" ] || return 1
  [ ! -e "$CASE/etc/rc.d/rc.dbus" ] || return 1
  native_service_exists dbus || return 1
  sh -n "$CASE/etc/rc.d/rc.messagebus"
}

test_slackware_rejects_unsupported_status_action(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  cat > "$CASE/etc/rc.d/rc.elogind" <<'EOF'
#!/bin/sh
case "${1:-}" in
  start) exit 0 ;;
  stop) exit 0 ;;
esac
EOF
  chmod +x "$CASE/etc/rc.d/rc.elogind" || return 1
  if native_init_status elogind; then
    printf 'unsupported status action was reported as successful\n' >&2
    return 1
  fi
  assert_log_lacks "$MOCK_LOG" 'rc.elogind status'
}

test_native_chrony_name_selection(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=dinit
  printf 'type = process\ncommand = /usr/bin/chronyd -d\n' > "$CASE/etc/dinit.d/chronyd" || return 1
  assert_eq "$(native_choose_chrony_service)" chronyd || return 1
  new_case || return 1
  FAMILIA=artix; INIT_SYS=openrc
  printf '#!/sbin/openrc-run\n' > "$CASE/etc/init.d/chrony" || return 1
  assert_eq "$(native_choose_chrony_service)" chrony
}

test_session_manager_selection(){
  new_case || return 1
  FAMILIA=artix; INIT_SYS=openrc
  assert_eq "$(native_choose_session_manager)" seatd || return 1
  rm -f "$CASE/usr/bin/seatd"
  printf '#!/bin/sh\nexit 0\n' > "$CASE/usr/bin/elogind"
  chmod +x "$CASE/usr/bin/elogind" || return 1
  assert_eq "$(native_choose_session_manager)" elogind
}

test_slackware_seatd_is_library_only(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  cat > "$CASE/etc/rc.d/rc.seatd" <<'EOF'
#!/bin/sh
case "${1:-}" in
  start|stop|status) exit 0 ;;
esac
EOF
  chmod 755 "$CASE/etc/rc.d/rc.seatd" || return 1
  if native_init_enable_boot seatd; then
    printf 'seatd was enabled as a Slackware daemon\n' >&2
    return 1
  fi
  if native_ensure_service seatd; then
    printf 'seatd service definition was created in Slackware\n' >&2
    return 1
  fi
  [ ! -e "$CASE/etc/rc.d/rc.local" ] || return 1
  assert_log_lacks "$MOCK_LOG" 'rc.seatd start'
}

test_slackware_session_manager_is_elogind(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  # seatd esta presente en el fixture, pero el SlackBuild oficial lo compila
  # con elogind y no debe seleccionarse como segundo gestor activo.
  assert_eq "$(native_choose_session_manager)" elogind
}

test_slackware_rc_local_hook_is_idempotent(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  cat > "$CASE/etc/rc.d/rc.chrony" <<'EOF'
#!/bin/sh
case "${1:-}" in
  start|stop|status) exit 0 ;;
esac
EOF
  chmod 755 "$CASE/etc/rc.d/rc.chrony" || return 1
  native_init_enable_boot chrony || return 1
  assert_file_has "$CASE/etc/rc.d/rc.local" 'rc.chrony start' || return 1
  native_init_enable_boot chrony || return 1
  [ "$(grep -c 'rc.chrony start' "$CASE/etc/rc.d/rc.local")" -eq 1 ] || return 1
  native_init_disable_boot chrony || return 1
  [ ! -x "$CASE/etc/rc.d/rc.chrony" ] || return 1
  if grep -Fq 'rc.chrony start' "$CASE/etc/rc.d/rc.local"; then
    printf 'disabled chrony hook remained in rc.local\n' >&2
    return 1
  fi
}

test_slackware_greetd_disable_is_conservative(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  native_init_enable_boot greetd || return 1
  native_init_disable_boot greetd || return 1
  [ ! -e "$CASE/etc/rc.d/rc.4.local" ] || return 1
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  printf '#!/bin/sh\nexec /usr/bin/greetd\n# custom hook\n' > "$CASE/etc/rc.d/rc.4.local"
  printf '#!/bin/sh\nexec /usr/bin/greetd\n' > "$CASE/etc/rc.d/rc.4.greetd"
  if native_init_disable_boot greetd; then
    printf 'a customized rc.4.local was removed\n' >&2
    return 1
  fi
  assert_file_has "$CASE/etc/rc.d/rc.4.local" 'custom hook'
}

test_slackware_ignores_legacy_rc_greetd(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  printf '#!/bin/sh\nexit 0\n' > "$CASE/etc/rc.d/rc.greetd"
  if native_service_exists greetd; then
    printf 'legacy rc.greetd was mistaken for the runlevel 4 hook\n' >&2
    return 1
  fi
}

test_slackware_local_alias_needs_rc_local(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  cat > "$CASE/etc/rc.d/rc.dbus" <<'EOF'
#!/bin/sh
case "${1:-}" in
  start|stop|status) exit 0 ;;
esac
EOF
  chmod 755 "$CASE/etc/rc.d/rc.dbus" || return 1
  native_init_enable_boot dbus || return 1
  assert_file_has "$CASE/etc/rc.d/rc.local" 'rc.dbus start'
}

test_slackware_native_rc_m_needs_no_local_duplicate(){
  new_case || return 1
  FAMILIA=slackware; INIT_SYS=slackware
  cat > "$CASE/etc/rc.d/rc.elogind" <<'EOF'
#!/bin/sh
case "${1:-}" in
  start|stop) exit 0 ;;
esac
EOF
  chmod 755 "$CASE/etc/rc.d/rc.elogind" || return 1
  native_init_enable_boot elogind || return 1
  [ ! -e "$CASE/etc/rc.d/rc.local" ]
}

test_alpine_wlr_package_probe(){
  new_case || return 1
  FAMILIA=alpine
  WLR_SERIE=0.20
  MOCK_APK_MODE=series
  export MOCK_APK_MODE
  wlr_repo_check || return 1
  assert_eq "$WLR_PKG" wlroots0.20-dev || return 1
  assert_eq "$WLR_REPO_VER" 0.20.3-r1 || return 1
  MOCK_APK_MODE=legacy
  export MOCK_APK_MODE
  wlr_repo_check || return 1
  assert_eq "$WLR_PKG" wlroots-dev || return 1
  assert_eq "$WLR_REPO_VER" 0.20.2-r0 || return 1
  MOCK_APK_MODE=old
  export MOCK_APK_MODE
  if wlr_repo_check; then
    printf 'wlroots 0.19 was accepted as 0.20\n' >&2
    return 1
  fi
  [ -z "$WLR_PKG" ] && [ -z "$WLR_REPO_VER" ]
}

run_test 'Detect all Artix init systems' test_detect_artix_inits
run_test 'Detect Alpine, Slackware and systemd' test_detect_alpine_slackware_and_systemd
run_test 'OpenRC native commands' test_openrc_backend
run_test 'Artix runit paths and commands' test_runit_backend
run_test 'Artix s6 commands' test_s6_backend
run_test 'Artix dinit commands' test_dinit_backend
run_test 'Artix runit reuses native logind alias' test_runit_reuses_native_logind_alias
run_test 'Artix dinit reuses native logind bundle' test_dinit_reuses_native_logind_bundle
run_test 'OpenRC preserves a native boot runlevel' test_openrc_preserves_native_boot_runlevel
run_test 'Slackware rc.d and runlevel 4' test_slackware_backend
run_test 'Slackware preserves native SBo greetd boot script' test_slackware_native_greetd_boot_is_preserved
run_test 'Slackware greetd configuration does not start live' test_slackware_greetd_configuration_defers_live_start
run_test 'Preserve native service definitions' test_native_definition_is_preserved
run_test 'Deferred runit does not start services' test_deferred_runit_does_not_start
run_test 'Deferred s6 does not install live state' test_deferred_s6_does_not_install_live
run_test 's6 reuses native bundle names' test_s6_reuses_native_bundle
run_test 'Deferred runit uses a boot hook without a live link' test_deferred_runit_uses_boot_hook_only
run_test 'Deferred runit disable preserves the live link' test_deferred_runit_disable_preserves_live_link
run_test 'Slackware preserves a referenced local hook' test_slackware_honors_existing_local_hook
run_test 'Slackware does not replace another local manager' test_slackware_refuses_to_replace_other_local_manager
run_test 'Unknown PID 1 rejects a stale init link' test_detect_rejects_unknown_pid1_with_stale_init_link
run_test 'Slackware uses native rc.d names' test_slackware_uses_native_rc_names
run_test 'Local Slackware D-Bus uses messagebus name' test_slackware_local_dbus_uses_messagebus_name
run_test 'Slackware rejects unsupported status action' test_slackware_rejects_unsupported_status_action
run_test 'Native chrony name selection avoids duplicates' test_native_chrony_name_selection
run_test 'Session manager selection avoids duplicates' test_session_manager_selection
run_test 'Slackware keeps seatd as a library only' test_slackware_seatd_is_library_only
run_test 'Slackware keeps elogind as the session manager' test_slackware_session_manager_is_elogind
run_test 'Slackware rc.local hook is idempotent' test_slackware_rc_local_hook_is_idempotent
run_test 'Slackware greetd disable preserves custom hooks' test_slackware_greetd_disable_is_conservative
run_test 'Slackware ignores legacy rc.greetd detection' test_slackware_ignores_legacy_rc_greetd
run_test 'Slackware local alias needs rc.local' test_slackware_local_alias_needs_rc_local
run_test 'Slackware rc.M service needs no local duplicate' test_slackware_native_rc_m_needs_no_local_duplicate
run_test 'Alpine wlroots probe checks name and series' test_alpine_wlr_package_probe

printf '1..%d\n' "$TEST_N"
[ "$FAILURES" -eq 0 ]
