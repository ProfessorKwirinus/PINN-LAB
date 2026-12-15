#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root="$(pwd)"
py="${PINN_PYTHON:-$root/backend/.venv/bin/python}"
port=8771
if [[ ! -x "$py" ]]; then
  printf 'Спочатку виконайте bash setup.command або задайте PINN_PYTHON.\n'; exit 1
fi
if ! "$py" -c 'import socket,sys;s=socket.socket();s.bind(("127.0.0.1",int(sys.argv[1])));s.close()' "$port" 2>/dev/null; then
  printf 'Порт %s зайнятий. Зупиніть попередній PINN LAB через Ctrl+C у його Terminal.\n' "$port"; exit 1
fi
cd "$root/backend"
"$py" -m uvicorn lab.api:app --host 127.0.0.1 --port "$port" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
for i in {1..150}; do
  if curl -fsS "http://127.0.0.1:$port/health" >/dev/null 2>&1; then break; fi
  if ! kill -0 "$pid" 2>/dev/null; then printf 'Backend не стартував.\n'; exit 1; fi
  sleep .2
done
curl -fsS "http://127.0.0.1:$port/health" >/dev/null
printf '\nЛокальне ядро PINN LAB запущено.\n'
if [[ "${1:-}" == "--backend-only" ]]; then wait "$pid"; exit; fi
GODOT="${GODOT_BIN:-}"
if [[ -z "$GODOT" ]]; then
  for name in godot godot4; do
    if command -v "$name" >/dev/null 2>&1; then GODOT="$(command -v "$name")"; break; fi
  done
fi
if [[ -z "$GODOT" && "$(uname)" == Darwin ]]; then
  while IFS= read -r bundle; do
    [[ -d "$bundle/Contents/MacOS" ]] || continue
    exe="$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$bundle/Contents/Info.plist" 2>/dev/null || true)"
    if [[ -n "$exe" && -x "$bundle/Contents/MacOS/$exe" ]]; then GODOT="$bundle/Contents/MacOS/$exe"; break; fi
  done < <(printf '%s\n' /Applications/Godot.app "$HOME/Applications/Godot.app"; mdfind 'kMDItemFSName == "*Godot*.app"cd' 2>/dev/null || true; find "$HOME/Downloads" "$HOME/Desktop" /Applications "$HOME/Applications" -maxdepth 3 -iname '*godot*.app' -type d -prune 2>/dev/null || true)
fi
if [[ -z "$GODOT" || ! -x "$GODOT" ]]; then
  printf 'Godot не знайдено автоматично. Ядро працює.\nУ Godot натисніть Імпорт і виберіть:\n%s/frontend/project.godot\nПотім натисніть F5. Не закривайте цей Terminal.\n' "$root"
  wait "$pid"; exit
fi
printf 'Godot: %s\n' "$GODOT"
if ! "$GODOT" --headless --path "$root/frontend" --editor --import --quit; then
  printf 'Імпорт Godot не завершено. Перевірте повідомлення у Terminal.\n'; exit 1
fi
if [[ "${1:-}" == "--visual-test" ]]; then
  "$GODOT" --path "$root/frontend" res://tests/visual_review.tscn
  exit $?
fi
if [[ "${1:-}" == "--polish-test" ]]; then
  "$GODOT" --path "$root/frontend" res://tests/polish_review.tscn
  exit $?
fi
log="$(mktemp)"
if [[ "${1:-}" == "--expanded-test" ]]; then
  if ! "$GODOT" --headless --path "$root/frontend" res://tests/expanded_review.tscn >"$log" 2>&1 || ! grep -q 'PINN_EXPANDED_OK' "$log" || grep -Eq 'SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Failed to load script|Assertion failed' "$log"; then
    cat "$log"; rm -f "$log"; exit 1
  fi
  cat "$log"; rm -f "$log"; exit 0
fi
if [[ "${1:-}" == "--workspace-test" ]]; then
  if ! "$GODOT" --headless --path "$root/frontend" res://tests/smoke_scientific_workspace.tscn --quit-after 120000 >"$log" 2>&1 || ! grep -q 'PINN_SCIENTIFIC_WORKSPACE_OK' "$log" || grep -Eq 'SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Failed to load script|Assertion failed' "$log"; then
    cat "$log"; rm -f "$log"; exit 1
  fi
  cat "$log"; rm -f "$log"; exit 0
fi
if [[ "${1:-}" == "--forward-test" ]]; then
  if ! "$GODOT" --headless --path "$root/frontend" res://tests/smoke_forward_replay.tscn --quit-after 60000 >"$log" 2>&1 || ! grep -q 'PINN_FORWARD_REPLAY_OK' "$log" || grep -Eq 'SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Failed to load script|Assertion failed' "$log"; then
    cat "$log"; rm -f "$log"; exit 1
  fi
  cat "$log"; rm -f "$log"; exit 0
fi
if [[ "${1:-}" == "--self-test" ]]; then
  if ! "$GODOT" --headless --path "$root/frontend" res://tests/smoke_release.tscn --quit-after 1800 >"$log" 2>&1 || ! grep -q 'PINN_SMOKE_OK' "$log" || grep -Eq 'SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Failed to load script|Assertion failed' "$log"; then
    cat "$log"; rm -f "$log"; exit 1
  fi
  cat "$log"; rm -f "$log"; exit 0
fi
if ! "$GODOT" --headless --path "$root/frontend" --quit-after 8 >"$log" 2>&1 || grep -Eq 'SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Failed to load script|Assertion failed|Failed to load script' "$log"; then
  cat "$log"; rm -f "$log"; printf 'Перевірка Godot не пройдена.\n'; exit 1
fi
rm -f "$log"
"$GODOT" --path "$root/frontend" -- --scientific-lab
