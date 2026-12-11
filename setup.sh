#!/usr/bin/env bash
# One-shot setup for the WearAct real-time demo on a CUDA Linux box.
# Clones upstream WearAct into ./WearAct, applies two patches, creates a uv
# venv (Python 3.11) and downloads weights (~23 GB) to ./WearAct/weights.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
UPSTREAM_URL=https://github.com/TaobaoTmall-AlgorithmProducts/WearAct.git
UPSTREAM_REV=bef4d142d40a0f27642da315761404a082c4309c

if ! command -v uv >/dev/null 2>&1; then
  curl -LsSf https://astral.sh/uv/install.sh | sh
  export PATH="$HOME/.local/bin:$PATH"
fi

cd "$HERE"
if [ ! -d WearAct ]; then
  git clone "$UPSTREAM_URL" WearAct
  git -C WearAct checkout -q "$UPSTREAM_REV"
fi
for patch in diffusers-config-override.patch release-gpu-memory-after-session.patch; do
  if git -C WearAct apply --check "$HERE/$patch" 2>/dev/null; then
    git -C WearAct apply "$HERE/$patch"
    echo "applied $patch"
  elif git -C WearAct apply --check --reverse "$HERE/$patch" 2>/dev/null; then
    echo "already applied: $patch"
  else
    echo "ERROR: $patch neither applies nor is already applied; WearAct has local changes." >&2
    exit 1
  fi
done

cd WearAct
[ -d .venv ] || uv venv -p 3.11 .venv
source .venv/bin/activate
uv pip install torch torchvision --index-url https://download.pytorch.org/whl/cu124
uv pip install -r requirements.txt
python -c "import torch; assert torch.cuda.is_available(), 'CUDA not available'; print('torch', torch.__version__, 'cuda ok')"

python scripts/download_weights.py --hub hf --base-repo Wan-AI/Wan2.2-TI2V-5B \
  --model-repo TaobaoTmall-AlgorithmProducts/WearAct-480p --output ./weights

echo
echo "Setup complete. Start the demo with: ./run_demo.sh"
