#!/bin/sh
# Pruebas POSIX sin red del helper que descarga dwl y dwlb.
set -u

TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
INSTALLER="$REPO_DIR/install-dwl.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dwl-source-tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
MOCK_BIN="$TMP_ROOT/mock-bin"
mkdir -p "$MOCK_BIN" || exit 1

cat > "$MOCK_BIN/sudo" <<'EOF'
#!/bin/sh
[ "${1:-}" != "-u" ] || shift 2
exec "$@"
EOF
cat > "$MOCK_BIN/git" <<'EOF'
#!/bin/sh
printf 'git %s\n' "$*" >> "$GIT_LOG"
[ "${1:-}" = "clone" ] || exit 0
shift
url=$1
dest=$2
count=0
[ ! -f "$COUNT_FILE" ] || count=$(cat "$COUNT_FILE")
count=$((count + 1))
printf '%s\n' "$count" > "$COUNT_FILE"
[ "$count" -ge "${SUCCESS_ON:-999}" ] || exit 1
[ "${MOCK_NO_CREATE:-0}" = "1" ] && exit 0
mkdir -p "$dest/.git"
EOF
cat > "$MOCK_BIN/sleep" <<'EOF'
#!/bin/sh
printf 'sleep %s\n' "$*" >> "$SLEEP_LOG"
exit 0
EOF
chmod +x "$MOCK_BIN/sudo" "$MOCK_BIN/git" "$MOCK_BIN/sleep" || exit 1
PATH="$MOCK_BIN:$PATH"
export PATH

warn(){ printf '%s\n' "$1" >> "$WARN_LOG"; }
info(){ :; }
REAL_USER=test-user
export REAL_USER

# Extrae la función real del instalador; no se duplica su implementación.
awk -v fn=clone_source_with_retry '
  $0 ~ "^" fn "\\(\\)\\{" { p=1 }
  p { print }
  p && /^\}/ { exit }
' "$INSTALLER" > "$TMP_ROOT/clone_source_with_retry.sh" || exit 1
[ -s "$TMP_ROOT/clone_source_with_retry.sh" ] || exit 1
. "$TMP_ROOT/clone_source_with_retry.sh" || exit 1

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

setup_case(){
  _case=$1
  mkdir -p "$_case" || return 1
  GIT_LOG="$_case/git.log"
  COUNT_FILE="$_case/count"
  SLEEP_LOG="$_case/sleep.log"
  WARN_LOG="$_case/warn.log"
  SUCCESS_ON=999
  MOCK_NO_CREATE=0
  export GIT_LOG COUNT_FILE SLEEP_LOG WARN_LOG SUCCESS_ON MOCK_NO_CREATE
  : > "$GIT_LOG" || return 1
  : > "$SLEEP_LOG" || return 1
  : > "$WARN_LOG" || return 1
}

test_clone_retries_transient_failure(){
  (
    setup_case "$TMP_ROOT/retry" || exit 1
    SUCCESS_ON=2
    export SUCCESS_ON
    CDPATH= cd -- "$TMP_ROOT/retry" || exit 1
    clone_source_with_retry dwl https://example.invalid/dwl.git 2 0 || exit 1
    [ -d dwl/.git ] || exit 1
    [ "$(cat "$COUNT_FILE")" -eq 2 ] || exit 1
    [ "$(wc -l < "$GIT_LOG")" -eq 2 ] || exit 1
    grep -Fq 'reintentando (2 de 2)' "$WARN_LOG"
  )
}

test_clone_stops_after_failed_attempts(){
  (
    setup_case "$TMP_ROOT/failure" || exit 1
    CDPATH= cd -- "$TMP_ROOT/failure" || exit 1
    if clone_source_with_retry dwl https://example.invalid/dwl.git 2 0; then
      exit 1
    fi
    [ "$(cat "$COUNT_FILE")" -eq 2 ] || exit 1
    [ "$(wc -l < "$GIT_LOG")" -eq 2 ] || exit 1
    [ ! -e dwl ] || exit 1
  )
}

test_clone_requires_created_directory(){
  (
    setup_case "$TMP_ROOT/no-directory" || exit 1
    SUCCESS_ON=1
    MOCK_NO_CREATE=1
    export SUCCESS_ON MOCK_NO_CREATE
    CDPATH= cd -- "$TMP_ROOT/no-directory" || exit 1
    if clone_source_with_retry dwl https://example.invalid/dwl.git 2 0; then
      exit 1
    fi
    [ "$(cat "$COUNT_FILE")" -eq 2 ] || exit 1
    grep -Fq 'termino sin crear el directorio dwl' "$WARN_LOG"
  )
}

test_installer_guards_both_source_downloads(){
  grep -Fq 'if ! clone_source_with_retry dwl https://codeberg.org/dwl/dwl.git; then' "$INSTALLER" || return 1
  grep -Fq 'if ! clone_source_with_retry dwlb https://github.com/kolunmi/dwlb.git; then' "$INSTALLER"
}

run_test 'Clone retries a transient failure' test_clone_retries_transient_failure
run_test 'Clone stops after failed attempts' test_clone_stops_after_failed_attempts
run_test 'Clone requires the source directory' test_clone_requires_created_directory
run_test 'Installer guards dwl and dwlb downloads' test_installer_guards_both_source_downloads

printf '1..%d\n' "$TEST_N"
[ "$FAILURES" -eq 0 ]
