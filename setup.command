#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/backend"
PYTHON=python3
if command -v python3.12 >/dev/null 2>&1; then PYTHON=python3.12; fi
if ! "$PYTHON" -c 'import sys; sys.exit(0 if sys.version_info[:2] in ((3,11),(3,12)) else 1)'; then
  printf 'Потрібен Python 3.11 або 3.12. Встановіть Python 3.12 і повторіть.\n'
  exit 1
fi
if [[ "$(uname)" == Darwin && "$(uname -m)" == x86_64 ]]; then
  printf 'Сучасний PyTorch не підтримує macOS x86_64. Для Apple Silicon запустіть Terminal без Rosetta; для Intel Mac використовуйте Windows/Linux VM. Деталі в README.md.\n'
  exit 1
fi
"$PYTHON" -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
if [[ "$(uname)" == Linux ]]; then
  python -m pip install torch --index-url https://download.pytorch.org/whl/cpu
fi
python -m pip install -r requirements.txt
python -m pytest -q
python verify_checkpoint.py
printf '\nГотово. Запустіть start.command\n'
