#!/bin/sh
# Pruebas POSIX sin root para deteccion de distribuciones y derivadas.
# No ejecuta instalacion: los mocks de sudo/paquetes/red fallan si se llaman.
set -u

TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
INSTALLER="$REPO_DIR/install-dwl.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dwl-distro-tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
MOCK_BIN="$TMP_ROOT/mock-bin"
mkdir -p "$MOCK_BIN" || exit 1

for cmd in sudo pacman dnf apt-get xbps-install emerge portageq apk installpkg slackpkg curl wget git; do
  cat > "$MOCK_BIN/$cmd" <<'EOF'
#!/bin/sh
[ -z "${CALL_LOG:-}" ] || printf '%s %s\n' "${0##*/}" "$*" >> "$CALL_LOG"
exit 99
EOF
  chmod +x "$MOCK_BIN/$cmd" || exit 1
done
PATH="$MOCK_BIN:$PATH"
export PATH

# Extrae las funciones reales; no duplica su implementacion en las pruebas.
for fn in dwl_detect_distro dwl_check_distro_compatibility; do
  awk -v fn="$fn" '$0 ~ "^" fn "\\(\\)\\{" { p=1 } p { print } p && /^\}/ { exit }' "$INSTALLER" > "$TMP_ROOT/$fn.sh" || exit 1
  [ -s "$TMP_ROOT/$fn.sh" ] || exit 1
  . "$TMP_ROOT/$fn.sh" || exit 1
done

SYSTEMD_ROOT="$TMP_ROOT/systemd"
mkdir -p "$SYSTEMD_ROOT/system" || exit 1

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
assert_distro(){
  dwl_detect_distro "$1" "${2:-}" || return 1
  assert_eq "$FAMILIA" "$3" || return 1
  assert_eq "$DISTRO_DERIVADA" "$4"
}

test_base_distros(){
  assert_distro void '' void 0 || return 1
  assert_distro arch '' arch 0 || return 1
  assert_distro fedora '' fedora 0 || return 1
  assert_distro debian '' debian 0 || return 1
  assert_distro ubuntu '' debian 0 || return 1
  assert_distro gentoo '' gentoo 0 || return 1
  assert_distro devuan '' devuan 0
  assert_distro artix '' artix 0 || return 1
  assert_distro alpine '' alpine 0 || return 1
  assert_distro slackware '' slackware 0
}

test_common_derivatives(){
  assert_distro manjaro arch arch 1 || return 1
  assert_distro endeavouros arch arch 1 || return 1
  assert_distro garuda arch arch 1 || return 1
  assert_distro archcraft arch arch 1 || return 1
  assert_distro cachyos arch arch 1 || return 1
  assert_distro arcolinux arch arch 1 || return 1
  assert_distro parabola arch arch 1 || return 1
  assert_distro nobara fedora fedora 1 || return 1
  assert_distro linuxmint 'ubuntu debian' debian 1 || return 1
  assert_distro pop 'ubuntu debian' debian 1 || return 1
  assert_distro ubuntu-mate ubuntu debian 1 || return 1
  assert_distro ubuntu-budgie ubuntu debian 1 || return 1
  assert_distro zorin ubuntu debian 1 || return 1
  assert_distro elementary ubuntu debian 1 || return 1
  assert_distro kali debian debian 1 || return 1
  assert_distro raspbian debian debian 1 || return 1
  assert_distro neon ubuntu debian 1 || return 1
  assert_distro deepin debian debian 1 || return 1
  assert_distro kubuntu ubuntu debian 1 || return 1
  assert_distro xubuntu ubuntu debian 1 || return 1
  assert_distro lubuntu ubuntu debian 1 || return 1
  assert_distro ubuntustudio ubuntu debian 1
}

test_unknown_and_incompatible_derivatives(){
  assert_distro artix-derivative 'artix arch' artix 2 || return 1
  assert_distro alpine-derivative 'alpine' alpine 2 || return 1
  assert_distro slackware-derivative 'slackware' slackware 2 || return 1
  assert_distro funtoo gentoo funtoo 3 || return 1
  assert_distro funtoo-derivative 'funtoo gentoo' funtoo 3 || return 1
  assert_distro mystery 'debian ubuntu' debian 2 || return 1
  assert_distro mystery-arch arch arch 2 || return 1
  assert_distro mystery-void void void 2 || return 1
  assert_distro mystery-gentoo gentoo gentoo 2 || return 1
  assert_distro mystery-fedora fedora fedora 2 || return 1
  assert_distro mystery-devuan devuan devuan 2
}

test_known_derivative_requirements(){
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$SYSTEMD_ROOT/system"
    dwl_detect_distro manjaro arch
    dwl_check_distro_compatibility
  ) || return 1
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$SYSTEMD_ROOT/system"
    dwl_detect_distro linuxmint 'ubuntu debian'
    dwl_check_distro_compatibility
  ) || return 1
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$SYSTEMD_ROOT/system"
    dwl_detect_distro nobara fedora
    dwl_check_distro_compatibility
  )
}

test_mx_requires_systemd(){
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$TMP_ROOT/no-systemd"
    DWL_OSTREE_BOOTED="$TMP_ROOT/no-ostree"
    assert_distro mx debian debian 1 || exit 1
    if dwl_check_distro_compatibility; then exit 1; fi
    case "$COMPAT_REASON" in *MX*sysvinit*systemd*) exit 0 ;; *) exit 1 ;; esac
  ) || return 1
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$SYSTEMD_ROOT/system"
    DWL_OSTREE_BOOTED="$TMP_ROOT/no-ostree"
    dwl_detect_distro mx debian || exit 1
    dwl_check_distro_compatibility
  )
}

test_incompatible_requirements_are_explained(){
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$TMP_ROOT/no-systemd"
    dwl_detect_distro linuxmint 'ubuntu debian'
    if dwl_check_distro_compatibility; then exit 1; fi
    case "$COMPAT_REASON" in *systemd*) exit 0 ;; *) exit 1 ;; esac
  ) || return 1
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$TMP_ROOT/no-systemd"
    DWL_OSTREE_BOOTED="$TMP_ROOT/no-ostree"
    dwl_detect_distro artix arch || exit 1
    dwl_check_distro_compatibility
  ) || return 1
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$TMP_ROOT/no-systemd"
    DWL_OSTREE_BOOTED="$TMP_ROOT/no-ostree"
    dwl_detect_distro alpine '' || exit 1
    dwl_check_distro_compatibility
  ) || return 1
  (
    PATH="$MOCK_BIN"
    export PATH
    DWL_SYSTEMD_DIR="$TMP_ROOT/no-systemd"
    DWL_OSTREE_BOOTED="$TMP_ROOT/no-ostree"
    dwl_detect_distro slackware '' || exit 1
    dwl_check_distro_compatibility
  ) || return 1
  (
    dwl_detect_distro mystery 'debian ubuntu'
    if dwl_check_distro_compatibility; then exit 1; fi
    case "$COMPAT_REASON" in *"derivadas comunes"*) exit 0 ;; *) exit 1 ;; esac
  )
}

test_reject_before_privileges_or_packages(){
  _case="$TMP_ROOT/early"
  mkdir -p "$_case" || return 1
  for distro in funtoo mystery unknown; do
    case "$distro" in
      funtoo) _like=gentoo ;;
      mystery) _like='debian ubuntu' ;;
      unknown) _like= ;;
    esac
    printf 'ID=%s\nID_LIKE="%s"\n' "$distro" "$_like" > "$_case/os-release" || return 1
    _calls="$_case/$distro.calls"
    _out="$_case/$distro.out"
    rm -f "$_calls"
    if CALL_LOG="$_calls" DWL_OS_RELEASE="$_case/os-release" DWL_NONINTERACTIVE=1 \
      sh "$INSTALLER" > "$_out" 2>&1; then
      return 1
    fi
    if [ -e "$_calls" ]; then
      printf 'sudo, package manager or network command was called for %s\n' "$distro" >&2
      cat "$_calls" >&2
      return 1
    fi
    assert_file_has "$_out" 'No se instalarán paquetes' || return 1
    assert_file_has "$_out" "$distro" || return 1
  done
}

test_ostree_rejected_before_privileges(){
  _case="$TMP_ROOT/ostree"
  mkdir -p "$_case" || return 1
  : > "$_case/ostree-booted" || return 1
  printf 'ID=fedora\nID_LIKE="fedora"\n' > "$_case/os-release" || return 1
  _calls="$_case/calls"
  _out="$_case/out"
  rm -f "$_calls"
  if CALL_LOG="$_calls" DWL_OS_RELEASE="$_case/os-release" \
    DWL_SYSTEMD_DIR="$SYSTEMD_ROOT/system" DWL_OSTREE_BOOTED="$_case/ostree-booted" \
    DWL_NONINTERACTIVE=1 sh "$INSTALLER" > "$_out" 2>&1; then
    return 1
  fi
  if [ -e "$_calls" ]; then
    printf 'sudo, package manager or network command was called for ostree\n' >&2
    cat "$_calls" >&2
    return 1
  fi
  assert_file_has "$_out" 'sistemas inmutables (ostree)' || return 1
  assert_file_has "$_out" 'No se instalarán paquetes'
}

test_new_families_reach_init_gate(){
  for spec in 'artix openrc-init openrc' 'artix runit-init runit' 'artix s6-svscan s6' 'artix dinit dinit' 'alpine openrc-init openrc' 'slackware init slackware'; do
    set -- $spec
    _dist=$1; _pid=$2; _expected=$3
    _case="$TMP_ROOT/preflight-$_dist-$_pid"
    mkdir -p "$_case/proc/1" "$_case/etc/runlevels" "$_case/etc/rc.d" "$_case/etc/init.d" "$_case/run" "$_case/sbin" || return 1
    printf 'ID=%s\nID_LIKE=""\n' "$_dist" > "$_case/os-release"
    printf '%s\n' "$_pid" > "$_case/proc/1/comm"
    printf '/sbin/%s\0' "$_pid" > "$_case/proc/1/cmdline"
    ln -sf "$_pid" "$_case/sbin/init" || return 1
    printf 'id:3:initdefault:\n' > "$_case/etc/inittab"
    _calls="$_case/calls"; _out="$_case/out"
    rm -f "$_calls"
    if CALL_LOG="$_calls" DWL_OS_RELEASE="$_case/os-release" \
      DWL_NATIVE_PROC="$_case/proc" DWL_NATIVE_ETC="$_case/etc" \
      DWL_NATIVE_RUN="$_case/run" DWL_NATIVE_SBIN="$_case/sbin" \
      DWL_SYSTEMD_DIR="$_case/no-systemd" DWL_OSTREE_BOOTED="$_case/no-ostree" \
      DWL_NONINTERACTIVE=1 PATH="$MOCK_BIN:/usr/bin:/bin" \
      sh "$INSTALLER" >"$_out" 2>&1; then
      return 1
    fi
    assert_file_has "$_out" "Init detectado: $_expected" || return 1
    assert_file_has "$_out" 'Necesitas privilegios de sudo' || return 1
    if grep -E '^(pacman|apk|slackpkg|installpkg|curl|git) ' "$_calls" >/dev/null 2>&1; then
      printf 'package or network command called before init gate for %s\n' "$_dist" >&2
      return 1
    fi
  done
}

test_systemd_is_rejected_before_sudo_for_new_families(){
  for distro in artix alpine slackware; do
    _case="$TMP_ROOT/reject-systemd-$distro"
    mkdir -p "$_case/proc/1" "$_case/etc/rc.d" "$_case/etc/runlevels" "$_case/run" "$_case/sbin" || return 1
    printf 'ID=%s\nID_LIKE=""\n' "$distro" > "$_case/os-release"
    printf 'systemd\n' > "$_case/proc/1/comm"
    printf '/sbin/systemd\0' > "$_case/proc/1/cmdline"
    ln -sf systemd "$_case/sbin/init" || return 1
    printf 'id:3:initdefault:\n' > "$_case/etc/inittab"
    _calls="$_case/calls"; _out="$_case/out"
    rm -f "$_calls"
    if CALL_LOG="$_calls" DWL_OS_RELEASE="$_case/os-release" \
      DWL_NATIVE_PROC="$_case/proc" DWL_NATIVE_ETC="$_case/etc" \
      DWL_NATIVE_RUN="$_case/run" DWL_NATIVE_SBIN="$_case/sbin" \
      DWL_SYSTEMD_DIR="$_case/no-systemd" DWL_OSTREE_BOOTED="$_case/no-ostree" \
      DWL_NONINTERACTIVE=1 PATH="$MOCK_BIN:/usr/bin:/bin" \
      sh "$INSTALLER" >"$_out" 2>&1; then
      return 1
    fi
    [ ! -e "$_calls" ] || return 1
    assert_file_has "$_out" 'systemd' || return 1
  done
}

run_test 'Base distributions' test_base_distros
run_test 'Common derivatives' test_common_derivatives
run_test 'Unknown and incompatible derivatives' test_unknown_and_incompatible_derivatives
run_test 'Known derivative requirements' test_known_derivative_requirements
run_test 'MX Linux requires systemd' test_mx_requires_systemd
run_test 'Incompatible requirements are explained' test_incompatible_requirements_are_explained
run_test 'Rejection before privileges, packages or network' test_reject_before_privileges_or_packages
run_test 'Ostree rejection before privileges' test_ostree_rejected_before_privileges
run_test 'New families reach the native init gate' test_new_families_reach_init_gate
run_test 'Systemd rejection precedes sudo for new families' test_systemd_is_rejected_before_sudo_for_new_families

printf '1..%d\n' "$TEST_N"
[ "$FAILURES" -eq 0 ]
