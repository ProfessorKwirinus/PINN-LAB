#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")"
root="$(pwd)"
log="$root/QA_REPORT.txt"
run_tests() {
  local py="${PINN_PYTHON:-$HOME/Desktop/PINN_LAB/backend/.venv/bin/python}"
  if [[ ! -x "$py" && -x "$root/backend/.venv/bin/python" ]]; then py="$root/backend/.venv/bin/python"; fi
  printf 'PINN LAB — QA\n'
  date
  uname -sm
  if [[ ! -x "$py" ]]; then
    printf 'Python not found. Run bash setup.command here or provide PINN_PYTHON.\n'
    return 1
  fi
  "$py" --version
  printf '\n=== Godot / smoke test ===\n'
  PINN_PYTHON="$py" bash "$root/start.command" --self-test
  local native_status=$?
  printf '\nNATIVE_EXIT=%s\n' "$native_status"
  printf '\n=== Python / regression ===\n'
  (cd "$root/backend" && "$py" -m pytest -q)
  local python_status=$?
  printf '\nPYTHON_EXIT=%s\n' "$python_status"
  printf '\nReport: %s\n' "$log"
  if [[ "$native_status" -eq 0 && "$python_status" -eq 0 ]]; then
    printf 'AUTOMATED_QA_OK (visual review still required)\n'
    return 0
  fi
  printf 'QA_REQUIRES_REVIEW\n'
  return 1
}
run_tests 2>&1 | tee "$log"
exit "${PIPESTATUS[0]}"
