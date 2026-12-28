#!/bin/sh
# Regresion del pipe de estado entre dwl, el runner y dwlb.
# Extrae los scripts reales del instalador; no instala nada ni toca /usr/local.
set -u

TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO_DIR=$(CDPATH= cd -- "$TEST_DIR/.." && pwd)
INSTALLER="$REPO_DIR/install-dwl.sh"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dwl-session-tests.XXXXXX") || exit 1
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
ORIGINAL_PATH=$PATH
REAL_SLEEP=
for _sleep_path in /bin/sleep /usr/bin/sleep; do
  if [ -x "$_sleep_path" ]; then
    REAL_SLEEP=$_sleep_path
    break
  fi
done
if [ -z "$REAL_SLEEP" ]; then
  _sleep_path=$(command -v sleep 2>/dev/null || true)
  case $_sleep_path in
    */*) REAL_SLEEP=$_sleep_path ;;
  esac
fi
[ -n "$REAL_SLEEP" ] || exit 1

# Extraer los heredocs, no copiar una implementacion alternativa en las pruebas.
awk '/dwl-status-runner.*<<.RUN./ { p=1; next } p && /^RUN$/ { exit } p { print }' \
  "$INSTALLER" > "$TMP_ROOT/runner.sh" || exit 1
awk '/dwlb-toggle.*<<.TOG./ { p=1; next } p && /^TOG$/ { exit } p { print }' \
  "$INSTALLER" > "$TMP_ROOT/dwlb-toggle.sh" || exit 1
awk '/dwlb-flip.*<<.FLIP./ { p=1; next } p && /^FLIP$/ { exit } p { print }' \
  "$INSTALLER" > "$TMP_ROOT/dwlb-flip.sh" || exit 1
[ -s "$TMP_ROOT/runner.sh" ] && [ -s "$TMP_ROOT/dwlb-toggle.sh" ] && \
  [ -s "$TMP_ROOT/dwlb-flip.sh" ] || exit 1

# El runner real es infinito. Solo cambiamos su condicion de bucle en esta copia
# finita; los descriptores, el drenaje y las llamadas a dwlb son los reales.
IPC_MARKER="$TMP_ROOT/ipc-marker"
sed "s|/usr/local/share/dwl/ipc|$IPC_MARKER|g" "$TMP_ROOT/runner.sh" \
  > "$TMP_ROOT/runner-marker.sh" || exit 1
sed 's/^while :; do$/while [ ! -f "$TEST_STOP" ]; do/' \
  "$TMP_ROOT/runner-marker.sh" > "$TMP_ROOT/runner-finite.sh" || exit 1
# BusyBox ash tiene sleep como builtin: la ruta absoluta del mock evita que
# el builtin omita el mock y el bucle finito nunca reciba TEST_STOP.
sed "s|^\\([[:space:]]*\\)sleep \\([15]\\)$|\\1\"$TMP_ROOT/mock-bin/sleep\" \\2|" \
  "$TMP_ROOT/runner-finite.sh" > "$TMP_ROOT/runner-finite-sleep.sh" || exit 1
mv "$TMP_ROOT/runner-finite-sleep.sh" "$TMP_ROOT/runner-finite.sh" || exit 1
grep -Fq 'while [ ! -f "$TEST_STOP" ]; do' "$TMP_ROOT/runner-finite.sh" || exit 1
for script in "$TMP_ROOT/runner-finite.sh" "$TMP_ROOT/dwlb-toggle.sh" "$TMP_ROOT/dwlb-flip.sh"; do
  sh -n "$script" || exit 1
done
chmod +x "$TMP_ROOT/dwlb-toggle.sh" "$TMP_ROOT/dwlb-flip.sh" || exit 1

MOCK_BIN="$TMP_ROOT/mock-bin"
mkdir -p "$MOCK_BIN" || exit 1
cat > "$MOCK_BIN/dwlb" <<'EOF'
#!/bin/sh
{
  printf 'CALL'
  for arg in "$@"; do printf ' <%s>' "$arg"; done
  printf '\n'
} >> "$MOCK_LOG"
case " $* " in
  *" -status "*|*" -show "*|*" -hide "*|*" -set-top "*|*" -set-bottom "*) exit 0 ;;
esac
mode=
for arg in "$@"; do
  case $arg in -ipc|-no-ipc) mode=$arg ;; esac
done
case $mode in
  -no-ipc)
    # Simula el contrato de dwlb sin IPC: consume fd 0 hasta el EOF final.
    while IFS= read -r line; do
      printf 'STDIN <%s>\n' "$line" >> "$MOCK_LOG"
    done
    printf 'EOF\n' >> "$MOCK_LOG"
    ;;
  -ipc)
    # Con IPC dwlb no lee stdin; salir aqui evita dejar un proceso de prueba.
    exit 0
    ;;
  *) exit 1 ;;
esac
EOF
cat > "$MOCK_BIN/dwlb-status" <<'EOF'
#!/bin/sh
printf 'CUSTOM\n'
EOF
cat > "$MOCK_BIN/cat" <<'EOF'
#!/bin/sh
# Registra lo que el drenaje del runner consume del pipe de dwl.
while IFS= read -r line; do
  printf 'DRAIN <%s>\n' "$line" >> "$DRAIN_LOG"
done
EOF
cat > "$MOCK_BIN/sleep" <<'EOF'
#!/bin/sh
# Da tiempo al lector/drenaje y detiene la copia finita del runner.
"$REAL_SLEEP" 0.1
: > "$TEST_STOP"
EOF
cat > "$MOCK_BIN/pkill" <<'EOF'
#!/bin/sh
printf 'PKILL %s\n' "$*" >> "$MOCK_LOG"
exit 0
EOF
chmod +x "$MOCK_BIN/dwlb" "$MOCK_BIN/dwlb-status" "$MOCK_BIN/cat" \
  "$MOCK_BIN/sleep" "$MOCK_BIN/pkill" || exit 1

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

# Probar todos los shells disponibles; DWL_TEST_SHELLS permite una lista explicita.
TEST_SHELLS=${DWL_TEST_SHELLS:-}
if [ -z "$TEST_SHELLS" ]; then
  TEST_SHELLS=sh
  command -v dash >/dev/null 2>&1 && TEST_SHELLS="$TEST_SHELLS dash"
  command -v bash >/dev/null 2>&1 && TEST_SHELLS="$TEST_SHELLS bash"
fi

run_runner_case(){
  _shell=$1
  _mode=$2
  _hidden=${3:-normal}
  _dir="$TMP_ROOT/case-${_shell}-${_mode}-${_hidden}"
  mkdir -p "$_dir/home/Pictures" "$_dir/home/.config/dwlb" "$_dir/home/.cache" || return 1
  printf '%s\n' '-no-bottom' > "$_dir/home/.config/dwlb/config" || return 1
  if [ "$_hidden" = hidden ]; then
    : > "$_dir/home/.cache/dwlb-hidden" || return 1
  fi
  : > "$_dir/calls.log" || return 1
  : > "$_dir/drain.log" || return 1
  : > "$_dir/runner.err" || return 1
  rm -f "$_dir/stop" "$IPC_MARKER"
  [ "$_mode" != ipc ] || : > "$IPC_MARKER"
  (
    HOME="$_dir/home"
    MOCK_LOG="$_dir/calls.log"
    DRAIN_LOG="$_dir/drain.log"
    TEST_STOP="$_dir/stop"
    REAL_SLEEP="$REAL_SLEEP"
    PATH="$MOCK_BIN:$ORIGINAL_PATH"
    export HOME MOCK_LOG DRAIN_LOG TEST_STOP REAL_SLEEP PATH
    # El extremo escritor cierra el pipe al terminar; las 40 lineas caben en
    # el buffer, de modo que una regresion no deja al escritor bloqueado.
    i=0
    while [ "$i" -lt 40 ]; do
      printf 'HDMI-A-1 tags %s 1 1 0\n' "$i"
      i=$((i+1))
    done | "$_shell" "$TMP_ROOT/runner-finite.sh" \
      >"$_dir/runner.out" 2>"$_dir/runner.err"
  )
  _rc=$?
  if [ "$_rc" -ne 0 ]; then
    printf 'runner fallo (%s, %s, rc=%s):\n' "$_shell" "$_mode" "$_rc" >&2
    sed -n '1,30p' "$_dir/runner.err" >&2
    return 1
  fi
  [ -f "$_dir/stop" ] || return 1
  if [ "$_mode" = no-ipc ]; then
    _count=$(grep -c '^STDIN ' "$_dir/calls.log" || true)
    [ "$_count" -eq 40 ] || {
      printf 'sin IPC recibio %s lineas, expected 40\n' "$_count" >&2
      return 1
    }
    grep -Fq 'STDIN <HDMI-A-1 tags 39 1 1 0>' "$_dir/calls.log" || return 1
    grep -Fq -- '<-no-ipc>' "$_dir/calls.log" || return 1
    [ ! -s "$_dir/drain.log" ] || return 1
  else
    _count=$(grep -c '^DRAIN ' "$_dir/drain.log" || true)
    [ "$_count" -eq 40 ] || {
      printf 'IPC drenó %s lineas, expected 40\n' "$_count" >&2
      return 1
    }
    grep -Fq 'DRAIN <HDMI-A-1 tags 39 1 1 0>' "$_dir/drain.log" || return 1
    grep -Fq -- '<-ipc>' "$_dir/calls.log" || return 1
    if grep -q '^STDIN ' "$_dir/calls.log"; then return 1; fi
  fi
}

test_runner_uses_status_fd(){
  grep -Fq 'exec 3<&0' "$TMP_ROOT/runner.sh" || return 1
  grep -Fq 'cat <&3 3<&-' "$TMP_ROOT/runner.sh" || return 1
  grep -Fq 'dwlb "$@" <&3 3<&- &' "$TMP_ROOT/runner.sh" || return 1
  if grep -Eq 'mkfifo|dwlb-stdin' "$TMP_ROOT/runner.sh"; then return 1; fi
}

test_no_ipc_receives_status(){
  for _shell in $TEST_SHELLS; do
    command -v "$_shell" >/dev/null 2>&1 || continue
    run_runner_case "$_shell" no-ipc || return 1
    run_runner_case "$_shell" no-ipc hidden || return 1
  done
}

test_ipc_drains_status(){
  for _shell in $TEST_SHELLS; do
    command -v "$_shell" >/dev/null 2>&1 || continue
    run_runner_case "$_shell" ipc || return 1
  done
}

test_visibility_helpers_use_socket(){
  _dir="$TMP_ROOT/helpers"
  mkdir -p "$_dir/home/.config/dwlb" || return 1
  printf '%s\n' '-no-bottom' > "$_dir/home/.config/dwlb/config" || return 1
  : > "$_dir/calls.log" || return 1
  (
    HOME="$_dir/home"
    MOCK_LOG="$_dir/calls.log"
    DRAIN_LOG="$_dir/drain.log"
    TEST_STOP="$_dir/stop"
    REAL_SLEEP="$REAL_SLEEP"
    PATH="$MOCK_BIN:$ORIGINAL_PATH"
    export HOME MOCK_LOG DRAIN_LOG TEST_STOP REAL_SLEEP PATH
    "$TMP_ROOT/dwlb-toggle.sh" || exit 1
    "$TMP_ROOT/dwlb-toggle.sh" || exit 1
    "$TMP_ROOT/dwlb-flip.sh" || exit 1
    "$TMP_ROOT/dwlb-flip.sh" || exit 1
  ) || return 1
  grep -Fq 'CALL <-hide> <all>' "$_dir/calls.log" || return 1
  grep -Fq 'CALL <-show> <all>' "$_dir/calls.log" || return 1
  grep -Fq 'CALL <-set-top> <all>' "$_dir/calls.log" || return 1
  grep -Fq 'CALL <-set-bottom> <all>' "$_dir/calls.log" || return 1
  if grep -q '^PKILL ' "$_dir/calls.log"; then return 1; fi
}

run_test 'Runner conserva el pipe y no usa FIFO' test_runner_uses_status_fd
run_test 'dwlb sin IPC recibe el estado, incluso oculto' test_no_ipc_receives_status
run_test 'dwlb con IPC deja drenado el estado' test_ipc_drains_status
run_test 'Visibilidad y posicion no matan dwlb' test_visibility_helpers_use_socket

printf '1..%d\n' "$TEST_N"
[ "$FAILURES" -eq 0 ]
