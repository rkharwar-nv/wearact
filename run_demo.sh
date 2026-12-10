#!/usr/bin/env bash
# Launch the WearAct streaming demo on one GPU (default GPU 0) at http://localhost:7997.
set -euo pipefail
cd "$(dirname "$0")/WearAct"
source .venv/bin/activate
exec bash demo/run.sh --single-gpu --gpus "${GPU:-0}" --weights-dir ./weights "$@"
