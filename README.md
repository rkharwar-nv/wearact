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
2. Applies `diffusers-config-override.patch` (see [Fix](#fix-for-newer-diffusers)).
3. Creates `./WearAct/.venv` with Python 3.11, then installs torch 2.6.0+cu124 and `requirements.txt`.
4. Downloads `Wan-AI/Wan2.2-TI2V-5B` and `TaobaoTmall-AlgorithmProducts/WearAct-480p` into `./WearAct/weights`.

Downloads go faster if you set `HF_TOKEN` first. It's safe to run the script
again: it skips work that's already done.

## Run

```bash
./run_demo.sh
```

Startup takes about a minute while the model loads and warms up CUDA graphs.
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
- **Stop the demo:** `Ctrl+C`. Only one copy can run at a time, because each
  one uses port 7997.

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

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `conda: command not found` or `pip: command not found` | Use `./setup.sh` instead of the upstream commands. It doesn't need either one. |
| `CUDA not available` during setup | Check `nvidia-smi`. The driver must support CUDA 12.4. |
| `address already in use` on port 7997 | Another copy of the demo is running: `pkill -f streamedit.server.app` |
| `window_relative_rope needs a sliding window` | The patch wasn't applied. Run `git -C WearAct apply ../diffusers-config-override.patch` from this repo's folder. |
