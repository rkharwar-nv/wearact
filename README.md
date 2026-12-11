# wearact

How to install and run the real-time try-on demo from
[TaobaoTmall-AlgorithmProducts/WearAct](https://github.com/TaobaoTmall-AlgorithmProducts/WearAct)
on a plain Ubuntu GPU machine. Tested on a Brev H100 80GB (driver 580, Ubuntu,
system Python 3.12, no conda).

## Requirements

- Linux x86_64 with an NVIDIA GPU (the 480p model fits on one 80 GB H100) and a CUDA 12.4+ driver
- `git` and `curl`
- About 30 GB of free disk space (23 GB of weights plus the Python environment)

You don't need conda, pip, or a system `python`. The setup script installs
[uv](https://github.com/astral-sh/uv) if it's missing, and uses it to get Python 3.11.

## Install

```bash
git clone https://github.com/rkharwar-nv/wearact.git
cd wearact
./setup.sh
```

`setup.sh` does the following:

1. Clones upstream WearAct into `./WearAct`, pinned to commit `bef4d14`.
2. Applies two patches: `diffusers-config-override.patch` (see
   [Fix for newer diffusers](#fix-for-newer-diffusers)) and `release-gpu-memory-after-session.patch`
   (see [Fix for GPU memory between sessions](#fix-for-gpu-memory-between-sessions)). If a patch
   neither applies nor is already applied, the script stops with an error rather than skipping it.
3. Creates `./WearAct/.venv` with Python 3.11, then installs torch 2.6.0+cu124 and `requirements.txt`.
4. Downloads `Wan-AI/Wan2.2-TI2V-5B` and `TaobaoTmall-AlgorithmProducts/WearAct-480p` into `./WearAct/weights`.

Downloads go faster if you set `HF_TOKEN` first. It's safe to run the script
again: it skips work that's already done, so rerunning it is also how an existing
install picks up a new patch.

## Run

```bash
./run_demo.sh
```

To keep it running after you log out, start it in the background instead:

```bash
nohup ./run_demo.sh > demo.log 2>&1 < /dev/null &
```

Startup takes about 80 seconds while the model loads and warms up CUDA graphs.
It's ready when the log prints:

```
INFO:     Uvicorn running on http://0.0.0.0:7997
```

Open **http://localhost:7997** in a browser.

- **Remote machine (Brev, SSH):** forward port 7997 first, from the Ports panel in
  Cursor or VS Code, or with `ssh -L 7997:localhost:7997 <host>`. Use
  `localhost` rather than the machine's IP, because browsers only allow webcam
  access on `localhost` or HTTPS.
- **Using the demo:** the page has four panels.
  1. **01 Source:** choose Live Camera (allow webcam access) or Upload Video (an MP4).
  2. **04 Wardrobe:** pick one of the 88 built-in garments, or upload your own
     garment image in **03 Style & Direction**.
  3. **02 Outfit Result:** shows the try-on stream live. From here you can
     record the stream and export it as an MP4 or ZIP.

  `run_demo.sh` uses a single GPU. For full real-time speed (35 FPS), upstream
  uses 5 GPUs: from `WearAct/`, run
  `bash demo/run.sh --multi-gpu --gpus 0,1,2,3,4 --sp-size 4 --weights-dir ./weights`.
- **Different GPU:** `GPU=1 ./run_demo.sh`
- **Prompt enhancement:** export `OPENAI_API_KEY` or `GARMENT_CAPTION_API_URL`
  before launching. Without either, the demo runs with `--no-use-pe`.
- **Stop the demo:** `Ctrl+C`, or for a background copy
  `pkill -f '^python -m streamedit.server.app'`. Keep the `^`: without it, running the
  command as `ssh <host> 'pkill -f ...'` also matches, and kills, the remote shell running it.
  Only one copy can run at a time, because each one uses port 7997.

Recordings are saved to `WearAct/demo/output/recordings/`.

## Fix for newer diffusers

Upstream `requirements.txt` sets only minimum versions, so a fresh install gets
the latest `diffusers` (0.43 when this was written). In that version,
`ModelMixin.load_config()` ignores extra keyword arguments without any warning.
Upstream `WanDiffusionWrapper` passes `local_attn_size` and the other overrides
through `load_config`, so the model gets built with `local_attn_size=-1`. Startup
then fails with:

```
ValueError: window_relative_rope needs a sliding window to be relative to; ...
```

`diffusers-config-override.patch` applies those overrides to the loaded config
dict before `from_config` runs.

## Fix for GPU memory between sessions

Each streaming session runs on new CUDA streams. PyTorch's caching allocator keeps freed memory
reserved per stream, and upstream never releases it when a session closes. Every session
therefore leaves about 9 GB behind. On an 80 GB H100, memory measured 53, 62, 71 and then 80 GB
after consecutive sessions, so the next shopper's session fails.

`release-gpu-memory-after-session.patch` adds `torch.cuda.empty_cache()` after a session closes,
in `demo/src/streamedit/server/app.py`. Measured on an H100 after the patch (2026-12-11):

| | GPU memory |
| --- | --- |
| Idle, between sessions | about 26 GB, the same after 6 sessions in a row |
| While streaming | up to 36 GB |
| Switching garments within a session (every 10 s for 2 min) | no growth, 14 fps |

Lowering `--kv-reset-frames` does not help with this; it was tested and made no difference.

## Check your install

Do these after installing, after rerunning `setup.sh`, and before a demo:

1. **Both patches are in place.** From this repo's folder, both of these must print nothing and
   exit 0:
   ```bash
   git -C WearAct apply --check --reverse ../diffusers-config-override.patch
   git -C WearAct apply --check --reverse ../release-gpu-memory-after-session.patch
   ```
2. **It's healthy.** `curl -s localhost:7997/health` shows `"runtime_loaded":true`.
3. **It streams.** Open http://localhost:7997, start the camera, and pick a garment. The dressed
   video appears within about 10 seconds.
4. **Memory comes back.** Stop and start the stream three times. After each stop,
   `nvidia-smi --query-gpu=memory.used --format=csv` should be back at about 26 GB on an H100.
   If it climbs by about 9 GB each time, the memory patch isn't active: check step 1, then
   restart.

## Roll back

To return to upstream code at the pinned commit, with neither patch, stop the demo, then run
`git -C WearAct checkout .` and start it again. Startup will then fail on `diffusers` 0.43. To
remove only the memory patch, run
`git -C WearAct apply --reverse ../release-gpu-memory-after-session.patch` and restart.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `conda: command not found` or `pip: command not found` | Use `./setup.sh` instead of the upstream commands. It doesn't need either one. |
| `CUDA not available` during setup | Check `nvidia-smi`. The driver must support CUDA 12.4. |
| `address already in use` on port 7997 | Another copy of the demo is running: `pkill -f streamedit.server.app` |
| `window_relative_rope needs a sliding window` | The patch wasn't applied. Run `git -C WearAct apply ../diffusers-config-override.patch` from this repo's folder. |
| GPU memory grows about 9 GB per session and a later session fails | The memory patch is missing. Rerun `./setup.sh` (or `git -C WearAct apply ../release-gpu-memory-after-session.patch`), then restart. |
| `setup.sh` stops with `neither applies nor is already applied` | `WearAct/` has other local changes. Check `git -C WearAct status`; to start clean, run `git -C WearAct checkout .` and rerun `./setup.sh`. |
