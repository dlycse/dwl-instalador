#!/bin/sh
# Pruebas aisladas de los helpers nativos de Slackware.
set -u

TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
INSTALLER="$REPO_DIR/install-dwl.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dwl-slackware-tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
MOCK_BIN="$TMP_ROOT/bin"
mkdir -p "$MOCK_BIN" || exit 1

cat > "$MOCK_BIN/slackpkg" <<'EOF'
#!/bin/sh
printf 'slackpkg %s\n' "$*" >> "${MOCK_LOG:?}"
if [ "${1:-}" = "search" ]; then
  for _p in ${MOCK_AVAILABLE:-}; do
    case "$_p" in
      *"${2:-}"*) printf '[uninstalled] - %s-1.0-x86_64-1\n' "$_p" ;;
    esac
  done
fi
exit "${MOCK_SLACKPKG_RC:-0}"
EOF
cat > "$MOCK_BIN/installpkg" <<'EOF'
#!/bin/sh
printf 'installpkg %s\n' "$*" >> "${MOCK_LOG:?}"
exit "${MOCK_INSTALLPKG_RC:-0}"
EOF
cat > "$MOCK_BIN/pkg-config" <<'EOF'
#!/bin/sh
printf 'pkg-config %s\n' "$*" >> "${MOCK_LOG:?}"
exit 1
EOF
cat > "$MOCK_BIN/loginctl" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$MOCK_BIN/"* || exit 1

for fn in native_command slackware_package_available slackware_package_present \
  slackware_pick_package slackware_required_package_choice slackware_install_local_packages slackware_install_packages; do
  awk -v fn="$fn" '$0 ~ "^" fn "\\(\\)\\{" { p=1 } p { print } p && /^\}/ { exit }' \
    "$INSTALLER" > "$TMP_ROOT/$fn.sh" || exit 1
  [ -s "$TMP_ROOT/$fn.sh" ] || exit 1
  . "$TMP_ROOT/$fn.sh" || exit 1
done

DWL_NATIVE_LOCAL="$TMP_ROOT/local"
DWL_NATIVE_USR="$TMP_ROOT/usr"
DWL_NATIVE_SBIN="$TMP_ROOT/sbin"
DWL_NATIVE_ETC="$TMP_ROOT/etc"
DWL_NATIVE_RUN="$TMP_ROOT/run"
DWL_NATIVE_VAR="$TMP_ROOT/var"
mkdir -p "$DWL_NATIVE_LOCAL/bin" "$DWL_NATIVE_LOCAL/sbin" "$DWL_NATIVE_USR/bin" \
  "$DWL_NATIVE_USR/sbin" "$DWL_NATIVE_SBIN" "$DWL_NATIVE_ETC" "$DWL_NATIVE_RUN" "$DWL_NATIVE_VAR" || exit 1
PATH="$MOCK_BIN:/usr/bin:/bin"
MOCK_LOG="$TMP_ROOT/commands.log"
MOCK_AVAILABLE=""
export PATH MOCK_LOG MOCK_AVAILABLE DWL_NATIVE_LOCAL DWL_NATIVE_USR DWL_NATIVE_SBIN \
  DWL_NATIVE_ETC DWL_NATIVE_RUN DWL_NATIVE_VAR
: > "$MOCK_LOG"

sudo(){
  printf 'sudo %s\n' "$*" >> "$MOCK_LOG"
  "$@"
}
warn(){ printf 'warn %s\n' "$*" >> "$MOCK_LOG"; }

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
reset_log(){ : > "$MOCK_LOG"; MOCK_AVAILABLE=""; export MOCK_AVAILABLE; }

test_exact_repository_match(){
  reset_log
  MOCK_AVAILABLE="foo foobar"; export MOCK_AVAILABLE
  slackware_package_available foo || return 1
  if slackware_package_available fo; then
    printf 'partial package name was accepted\n' >&2
    return 1
  fi
}

test_required_missing_fails_before_install(){
  reset_log
  if slackware_install_packages missingpkg required; then
    printf 'missing required package was accepted\n' >&2
    return 1
  fi
  assert_log_lacks "$MOCK_LOG" 'slackpkg install'
}

test_optional_missing_is_warning_only(){
  reset_log
  slackware_install_packages missingpkg optional || return 1
  assert_log_has "$MOCK_LOG" 'warn Paquetes opcionales no disponibles: missingpkg'
}

test_required_available_uses_slackpkg(){
  reset_log
  MOCK_AVAILABLE="foo"; export MOCK_AVAILABLE
  slackware_install_packages foo required || return 1
  assert_log_has "$MOCK_LOG" 'slackpkg install foo'
}

test_local_package_uses_installpkg(){
  reset_log
  _local="$TMP_ROOT/local-package.txz"
  : > "$_local"
  DWL_SLACKWARE_PACKAGES="$_local"
  export DWL_SLACKWARE_PACKAGES
  slackware_install_local_packages || return 1
  assert_log_has "$MOCK_LOG" "installpkg $_local"
}

test_libseat_uses_seatd_package(){
  reset_log
  MOCK_AVAILABLE="seatd"; export MOCK_AVAILABLE
  assert_choice=$(slackware_required_package_choice libseat) || return 1
  [ "$assert_choice" = seatd ] || {
    printf 'libseat resolved to <%s>, expected seatd\n' "$assert_choice" >&2
    return 1
  }
}

test_loginctl_alone_is_not_elogind(){
  reset_log
  if slackware_package_present elogind; then
    printf 'loginctl was mistaken for elogind\n' >&2
    return 1
  fi
}

run_test 'Repository package matching is exact' test_exact_repository_match
run_test 'Missing required package fails before install' test_required_missing_fails_before_install
run_test 'Missing optional package only warns' test_optional_missing_is_warning_only
run_test 'Available required package uses slackpkg' test_required_available_uses_slackpkg
run_test 'Local package uses installpkg' test_local_package_uses_installpkg
run_test 'libseat resolves to the seatd package' test_libseat_uses_seatd_package
run_test 'loginctl alone does not prove elogind' test_loginctl_alone_is_not_elogind

printf '1..%d\n' "$TEST_N"
[ "$FAILURES" -eq 0 ]
