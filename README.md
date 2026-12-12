# Channel-Aware Speculative Decoding for Edge–Cloud LLM Inference

**Digital Communication Link Simulation & Interactive MATLAB/Python Demo**

This repository contains the complete source code, input data, and committed probability trace needed to run the **interactive 2-tab live demonstration (`demo_app`)**, reproduce the **full 50-prompt sweep (`main`)**, and regenerate **every figure and table** in the accompanying technical report. An edge draft model (`SmolLM2-135M-Instruct`) proposes tokens whose top-4 probabilities are formatted via uniform or $\mu$-law PCM, framed with CRC-16 and optional Hamming(7,4), whitened with an IEEE 802.11 additive scrambler, and sent over BPSK/QPSK/16-QAM + AWGN to a $12.7\times$ larger cloud verifier (`SmolLM2-1.7B-Instruct`) across 50 prompts in 5 complexity tiers (`5,402` token positions).

---

## Quick-Choose Setup Paths

Only install what you need:

| Path | Goal | What You Need | Entry Command |
| :--- | :--- | :--- | :--- |
| **Path A (Fastest)** | Instant MATLAB demo (`demo_app` Tab 1 + offline Tab 2), 1-min CLI demo (`demo`), and full 50-prompt paper sweep + every figure (`main`) | **MATLAB R2026a only** (uses committed `data/traces.mat`) | `demo_app` · `demo` · `main` |
| **Path B (Full Live Demo)** | Interactive `demo_app` **Tab 2 Live LLM** (matches the recorded demonstration video) | MATLAB R2026a + Python 3.12 `.venv` + 2 public Hugging Face SmolLM2 models + local server on port `8765` *(no `llama.cpp` needed)* | `live_compare.py --serve --port 8765` + `demo_app` |
| **Path C (Optional)** | Regenerate `data/traces.mat` and re-benchmark C++ `T_q`/`T_p` timings from scratch | Path B + optional `llama.cpp` (`llama-bench`) + 2 `Q8_0` GGUFs | `python python/export_trace.py` |

---

## 1. Software Versions, Hardware & Reproducibility

| Component | Version Used | Required For |
| :--- | :--- | :--- |
| **MATLAB** | R2026a (26.1) | All simulation stages, `demo_app`, `demo`, `main`, and figure scripts |
| **Communications Toolbox** | 26.1 | `quantiz`, `compand`, `crcConfig`/`crcGenerate`/`crcDetect`, `encode`/`decode`, `hammgen`, `syndtable`, `comm.PNSequence`, `pskmod`/`qammod` & demodulators, `awgn`, `berawgn`, `bercoding`, Simulink blocks |
| **Signal Processing Toolbox & DSP System Toolbox** | 26.1 | Dependencies of Communications Toolbox and Simulink link blocks |
| **Statistics and Machine Learning Toolbox** | 26.1 | `binofit`, `chi2gof`, `kstest`, `poissinv`, `randsample` |
| **Simulink** | 26.1 | Reference model `simulink/link_ref.slx` (validation check V7) |
| **Python + `python/requirements.txt`** | 3.12.10 (`torch==2.14.1`, `transformers==5.23.0`, `accelerate==1.15.0`, `tokenizers==0.23.3`, `safetensors==0.8.0`, `huggingface-hub==2.4.0`, `scipy==1.18.1`, `numpy==2.5.4`) | **Path B** (Tab 2 live LLM) and **Path C** (re-exporting `data/traces.mat`) |
| **`llama.cpp` (`llama-bench`)** | `1.1.0-dev` (build `12923`, commit `02227e87a`) | **Path C only** (optional Pass 3 C++ latency benchmark; not used by `demo_app` or `main`) |

- **Hardware:** Simulation only — no physical hardware required. Runs on **Windows, macOS, and Linux**; tested with a 4 GB CUDA GPU and CPU-only fallback (GPU simply speeds up Tab 2 live LLM inference).
- **Fixed Random Seed:** **`rng(42, 'twister')`** in MATLAB (`config/params.m`) and **`seed = 42`** in Python/NumPy/PyTorch. Every configuration resets `rng(42)` before running, so reruns reproduce the exact numbers in the paper and `results/grid.mat`.

---

## 2. Running the Interactive Live Demo (`demo_app`) — Windows / macOS / Linux

> **MATLAB-only shortcut (Path A):** If you only want Tab 1 (Digital Link Workbench) and offline trace replay in Tab 2, skip Steps 2.1–2.3 and jump straight to **Step 2.4**.

### Step 2.1 — Create Python Virtual Environment (Tab 2 Live LLM)

Clone the repository and open a terminal in `channel_aware_speculative_decoding/`:

```bash
git clone https://github.com/zanderivo/channel_aware_speculative_decoding.git
cd channel_aware_speculative_decoding
```

**Windows (PowerShell):**
```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
# NVIDIA CUDA GPU (recommended if available):
pip install torch==2.14.1 --index-url https://download.pytorch.org/whl/cu130
# OR CPU-only:
# pip install torch==2.14.1
pip install -r python/requirements.txt
```

**macOS / Linux (`bash` / `zsh`):**
```bash
python3.12 -m venv .venv      # or: python3 -m venv .venv
source .venv/bin/activate
# macOS / Linux CPU (or Linux CUDA with --index-url https://download.pytorch.org/whl/cu130):
pip install torch==2.14.1
pip install -r python/requirements.txt
```
*(Note: If `torch==2.14.1` is unavailable for a specific macOS/ARM wheel, run `pip install torch` and then install the remaining packages from `python/requirements.txt` — `live_compare.py` runs cleanly on CPU.)*

### Step 2.2 — Download Hugging Face Model Weights (Public, No Account Needed)

Both models are public under the Apache-2.0 license (`SmolLM2-135M-Instruct` ~260 MB; `SmolLM2-1.7B-Instruct` ~3.3 GB). With `.venv` active, run from the project root:

```bash
hf download HuggingFaceTB/SmolLM2-135M-Instruct --local-dir models/SmolLM2-135M-Instruct
hf download HuggingFaceTB/SmolLM2-1.7B-Instruct --local-dir models/SmolLM2-1.7B-Instruct
```

**Universal Python fallback** (if `hf` is not on your `PATH`):
```bash
python -c "from huggingface_hub import snapshot_download; [snapshot_download(f'HuggingFaceTB/{m}', local_dir=f'models/{m}') for m in ('SmolLM2-135M-Instruct','SmolLM2-1.7B-Instruct')]"
```

Verify that both folders now exist:
- `models/SmolLM2-135M-Instruct/` (contains `config.json`, `model.safetensors`, tokenizer files)
- `models/SmolLM2-1.7B-Instruct/` (contains `config.json`, `model.safetensors`, tokenizer files)

### Step 2.3 — Start the Warm Local LLM Server & Check Port `8765`

Warm Server mode loads both models into memory once (~8 s on GPU, ~15–25 s on CPU) and serves MATLAB over local HTTP (`http://127.0.0.1:8765`). This works identically on **Windows, macOS, and Linux** with zero MATLAB edits.

**Windows (PowerShell):**
```powershell
.\.venv\Scripts\python.exe python\live_compare.py --serve --port 8765
```

**macOS / Linux (`bash` / `zsh`):**
```bash
./.venv/bin/python python/live_compare.py --serve --port 8765
```

Wait until the terminal prints:
```text
[live_compare] Ready in ... s (...). Listening on http://127.0.0.1:8765
```
Leave this terminal running while using `demo_app` (press `Ctrl+C` to stop when finished).

**Port `8765` Verification & Troubleshooting:**
- **Health check:**
  - macOS / Linux / Git Bash: `curl http://127.0.0.1:8765/health`
  - Windows PowerShell: `Invoke-RestMethod http://127.0.0.1:8765/health`
  - Expected response: `{"status": "ok", "device": "..."}`
- **Firewall note:** The server binds strictly to loopback (`127.0.0.1`), so no external firewall rules or router port forwarding are needed.
- **If port `8765` is already in use:**
  - Windows: `netstat -ano | findstr :8765` then `taskkill /PID <pid> /F`
  - macOS / Linux: `lsof -i :8765` then `kill -9 <pid>`

### Step 2.4 — Launch `demo_app` in MATLAB & Walkthrough

In the MATLAB R2026a Command Window:
```matlab
cd('/path/to/channel_aware_speculative_decoding');
demo_app
```
Click **`Reset Defaults`** (top-right) anytime to reset all controls, plots, and chat panes.

1. **Tab 1 — Digital Link Workbench:**
   - Select a **Tier** or **Prompt (`#1–#50`)**, PCM law/bits (`Uniform` vs `mu-Law`, `2–8 b`), `gamma` (`1, 3, 5, 7`), Scrambler (`ON`/`OFF`), FEC (`CRC-16 only` vs `Hamming(7,4) + CRC-16`), Modulation (`BPSK`/`QPSK`/`16QAM`), RTT (`WAN 20 ms` / `MEC 5 ms`), and `Eb/N0` (`0–16 dB`).
   - Click **`Run Single Eb/N0 (Live)`** to transmit a live frame (constellation + CRC decision) and run Algorithm 1 (`rng(42)`), or **`Narrow Paper Sweep (4-10 dB)`** to trace the curve live.
   - At default paper settings (`All 50 Prompts`, `8 b Uniform`, Scrambler `ON`), the burgundy live square lands inside the gray `results/grid.mat` circle on the black Renewal Theory Eq. (4) curve (`EXACT MATCH`).
2. **Tab 2 — Inference Playground (Compare Mode):**
   - Confirm the status badge shows **`Engine: LIVE LLM (Warm Server :8765)`** (if the server is not running, it automatically falls back to **`Engine: Trace Replay (Offline MATLAB)`**).
   - **Token colors:** `[GREEN]` Accepted · `[BLUE]` Bonus (free `gamma + 1` streak token) · `[AMBER]` Replaced (clean link, draft disagreed) · `[RED]` CRC Drop (channel corruption caught by CRC-16, safe 1-token cloud fallback) · `[GRAY]` Direct 1.7B baseline.
   - **Key Demo Regimes** (all with `Seed = 42`, `Max Tokens = 48`, `RTT = WAN (20 ms)`):

| Regime | Compare Mode | Prompt | Mod | FEC | PCM | `gamma` | `Eb/N0` | What It Demonstrates |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **1. Clean Peak** | Direct vs. Spec | Preset `#21` *(or low-entropy text)* | `QPSK` | `CRC-16` | `8 b Uni` | `5` | `12 dB` | Mostly Green + Blue streak bonus tokens (`Pok = 1.000`, `~2.5×`) |
| **2. Fair 6 dB FEC Rescue** | Spec A vs. Spec B | Preset `#21` *(or custom)* | `QPSK` | A: `CRC-16`<br>B: `Hamming` | `8 b Uni` | `5` | **Both `6 dB`** | Equal-`Eb/N0` comparison: Hamming nearly doubles frame survival (`Pok 0.294 → 0.501`) |
| **3. High Entropy + Coarse PCM** | Direct vs. Spec | Preset `#19` *(T2 Sum)* | `QPSK` | `CRC-16` | **`2 b Uni`** | `5` | `12 dB` | Mostly Amber with `0` Red drops (`< 1×`) — non-channel bottleneck |
| **4. Naive Max Collapse** | Direct vs. Spec | Preset `#48` *(or any)* | **`16QAM`** | `CRC-16` | `8 b Uni` | **`7`** | **`6 dB`** | All Red (`Pok ≈ 0.000`, `0.43×`) — blind max rate + lookahead collapses |
| **5. Pareto: Noisy Knee** | Direct vs. Spec | Preset `#21` | `QPSK` | **`Hamming`** | **`3 b mu-Law`** | **`3`** | `6 dB` | Compact frame + FEC lifts survival in noise (`Pok = 0.704`) |
| **6. Pareto: Mid-SNR** | Direct vs. Spec | Preset `#21` | `QPSK` | `CRC-16` | **`3 b mu-Law`** | `5` *(or `7`)* | `10–12 dB` | Past `~9 dB` crossover, dropping FEC removes airtime overhead |
| **7. Pareto: High-SNR** | Direct vs. Spec | Preset `#21` | **`16QAM`** | `CRC-16` | **`3 b mu-Law`** | `5` *(or `7`)* | `15 dB` | Error-free `16-QAM` doubles bit rate (`200 → 400 kbps`) to hit ceiling |

---

## 3. Reproducing the Full 50-Prompt Paper Sweep & Every Figure (MATLAB Only)

No Python environment or model weights are needed because the 50-prompt probability trace (`data/traces.mat`) is included. Open MATLAB R2026a in `channel_aware_speculative_decoding/` and run:

| Command | What It Does | Runtime (Test Laptop) |
| :--- | :--- | :--- |
| `main` | Reuses cached `results/*.mat`, runs validation checks V0–V7, and regenerates **every figure** (`figures/out/*.pdf` & `png/`) and **every table** (`results/tables/report_numbers.txt`) | ~1.5 min |
| `FORCE = true; main` | Recomputes the **entire 50-prompt sweep from scratch** (`3.27 × 10^6` frames, BER, FER, PCM, throughput, Simulink V7, V0–V6, and all figures/tables) | ~24 min |
| `QUICK = true; main` | Smoke test with 10× smaller Monte Carlo budgets and 2-dB steps (writes to `results/quick/` and `figures/out/quick/`) | ~8 min |
| `demo` | 1-minute CLI verification: live 512-b frame constellation, QPSK BER (`10^6` bits/pt), 5 full-link `E[tau]` points matching `results/grid.mat`, and 5-tier speedup table | ~1 min |

*(Note: Pre-rendered `figures/out/` PDFs/PNGs are omitted from this minimal ZIP to keep the archive compact; running `main` regenerates every figure directly into `figures/out/`.)*

### Monte Carlo Stopping Rules (`config/params.m`, `rng(42)`)
- **Link-only BER (Fig. 5):** Random bits, stop at `200` information-bit errors or `10^7` bits; zero-error points are reported as the 95% upper bound `3/N`.
- **Full-link Algorithm 1 (Figs. 4c, 6, 7, 8):** Whole passes over the 50-prompt trace (`5,402` positions); stop when frame errors `>= 100` **and** 95% half-width of `E[tau]` `<= 0.04` tokens, or at `10^4` blocks.

### Figure & Table Regeneration Map

| Paper Item | Content | Script (`figures/`) | Simulation Stage (`src/`) |
| :--- | :--- | :--- | :--- |
| Figs. 1–2 | Block diagram & synchronous frame layout | TikZ in paper source | — |
| Fig. 3 | 5-tier complexity ladder (`alpha0`, `alpha_K`, `H(q)`) & acceptance vs. entropy | `make_fig_source.m` | `source/analyze_source.m` |
| Fig. 4 | Uniform vs. $\mu$-law PCM SQNR, `alpha(n_b)`, and full-link `E[tau]` vs. `n_b` | `make_fig_pcm.m` | `analysis/run_pcm_sweep.m`, `run_nb_link_sweep.m` |
| Fig. 5 | BER vs. `Eb/N0` (3 modulations × 2 codes) + exact theory + Simulink V7 | `make_fig_ber.m` | `analysis/run_ber_sweep.m`, `simulink/run_simulink_xcheck.m` |
| Fig. 6 | Frame error rate (`gamma = 5`) vs. exact theory | `make_fig_fer.m` | `analysis/run_link_grid.m` |
| Fig. 7 | `E[tau]` vs. `Eb/N0` (`gamma in {1,3,5,7}`) vs. Renewal Eq. (4) | `make_fig_tau.m` | `analysis/run_link_grid.m` |
| Fig. 8 | Throughput at `gamma*`, per-tier speedup, and optimal `gamma*` | `make_fig_throughput.m` | `analysis/run_throughput.m` |
| Tables I–VII | All paper numbers, validation, hand calculations, design comparisons | `make_tables.m` → `results/tables/report_numbers.txt` | All stages |

### Validation Checks Printed by `main` (`V0–V7`)
- **V0:** Lookup tables are bit-exact with MATLAB toolbox calls; scrambler matches `comm.PNSequence` with 1-to-1 error mapping.
- **V1:** PCM quantizer SQNR matches `6.02*n_b` dB on uniform input (plus full-scale sine reference).
- **V2:** Uncoded BER lies inside the 95% Clopper–Pearson interval of `berawgn`.
- **V3:** Hamming(7,4) corrects 100% of single-bit errors; CRC-16 detects double-bit decoder failures.
- **V4:** CRC-16 undetected error rate $\approx 2^{-16}$ on random errors; 100% of bursts $\le 16$ bits detected.
- **V5:** Ideal-link verifier matches trace-conditioned prediction within $2\sigma$.
- **V6:** Rejection sampling with quantized top-4 draft reproduces target distribution ($\chi^2$, KS test).
- **V7:** Simulink reference model (`simulink/link_ref.slx`) BER agrees with MATLAB BER (overlapping 95% CIs).

---

## 4. Optional: Regenerating `data/traces.mat` & `llama.cpp` Setup (Windows / macOS / Linux)

> **Not needed for `demo_app` or `main`.** Use this section only if you want to regenerate `data/traces.mat` and re-benchmark C++ `T_q`/`T_p` latencies via `python/export_trace.py`.

`export_trace.py` runs in three passes:
1. **Pass 1 & Pass 2 (PyTorch/Transformers):** Uses the Hugging Face weights downloaded in **Step 2.2** to generate and teacher-force all 50 prompts (`data/prompts.json`) and compute exact `H(q)`, `H(p)`, `alpha_0`, and top-16 probabilities.
2. **Pass 3 (Optional `llama.cpp` `Q8_0` benchmark):** Runs `llama-bench` on matched CPU bandwidth (4 threads) to measure `T_q` and `T_p(gamma)`. If `llama-bench` or the GGUF files are not present, `export_trace.py` automatically falls back to PyTorch timings without error.

### Installing `llama.cpp` (`llama-bench`)
- **Windows:** Download the prebuilt `llama-b*-bin-win-*.zip` archive from [ggml-org/llama.cpp Releases](https://github.com/ggml-org/llama.cpp/releases) and extract it into `tools/llama_cpp/` so that `tools/llama_cpp/llama-bench.exe` exists.
- **macOS:**
  ```bash
  brew install llama.cpp
  mkdir -p tools/llama_cpp
  ln -sf "$(which llama-bench)" tools/llama_cpp/llama-bench.exe
  ```
- **Linux:** Download a Linux release tarball from [ggml-org/llama.cpp Releases](https://github.com/ggml-org/llama.cpp/releases) (or build from source with `cmake -B build && cmake --build build --target llama-bench -j`), then link the binary:
  ```bash
  mkdir -p tools/llama_cpp
  ln -sf /path/to/llama-bench tools/llama_cpp/llama-bench.exe
  ```
*(The `.exe` symlink name on macOS/Linux matches the unmodified `LLAMA_BENCH` path in `python/export_trace.py` so the submitted code stays byte-for-byte identical to the recorded demonstration.)*

### Preparing the `Q8_0` GGUF Checkpoints (`models/gguf/`)
Place `SmolLM2-135M-Instruct-Q8_0.gguf` and `SmolLM2-1.7B-Instruct-Q8_0.gguf` inside `models/gguf/` either by converting the official Hugging Face weights from Step 2.2 using `llama.cpp`'s `convert_hf_to_gguf.py --outtype q8_0`, or by downloading matching `Q8_0` GGUF checkpoints from Hugging Face.

### Running the Export
```bash
python python/build_prompts.py          # rebuilds data/prompts.json from Spec-Bench + HumanEval
python python/export_trace.py --smoke 5 # optional 5-prompt sanity check (does not overwrite traces.mat)
python python/export_trace.py           # full 50-prompt export (~5 min on a 4 GB CUDA GPU)
```
*(Note: GPU sampling and measured latency vary slightly across hardware and driver versions; to reproduce the paper's exact tables and figures, use the committed `data/traces.mat`.)*

---

## 5. Folder Layout & Licenses

```text
channel_aware_speculative_decoding/
├── README.md                  this guide
├── demo_app.m                 interactive 2-tab MATLAB GUI (Live Demo)
├── demo.m                     1-minute CLI verification script
├── main.m                     single entry point (full 50-prompt sweep + figures)
├── config/params.m            all system parameters (Table II), seed = 42, QUICK mode
├── data/
│   ├── traces.mat             committed 50-prompt probability trace + timings (6.15 MB)
│   ├── prompts.json           50 prompts across 5 complexity tiers
│   ├── generations.json       target model generations (used by demo_app & inspection)
│   ├── spec_bench_question.jsonl  Spec-Bench source dataset
│   └── humaneval_0_24.json    HumanEval source subset
├── python/
│   ├── live_compare.py        warm HTTP server (:8765) & CLI engine for demo_app Tab 2
│   ├── export_trace.py        optional trace + llama.cpp timing export
│   ├── build_prompts.py       builds data/prompts.json
│   └── requirements.txt       pinned Python package versions
├── src/
│   ├── source/                load_trace.m, analyze_source.m
│   ├── tx/                    pcm_quantize.m, quantize_draft.m, build_frame.m,
│   │                          channel_encode.m, scramble.m, modulate.m
│   ├── channel/               awgn_ebn0.m
│   ├── rx/                    demodulate.m, channel_decode.m, parse_frame.m
│   ├── verify/                verify_block.m, tau_theory.m
│   ├── analysis/              run_link.m, run_link_grid.m, run_ber_sweep.m,
│   │                          run_pcm_sweep.m, run_nb_link_sweep.m,
│   │                          run_throughput.m, frame_statistics.m, theory_link.m
│   └── common/                link_tables.m
├── validation/                check_fast_path.m (V0), run_validation.m (V1–V6)
├── simulink/                  build_link_ref.m, run_simulink_xcheck.m (V7; auto-builds link_ref.slx)
├── figures/                   fig_style.m, make_fig_*.m, make_tables.m (regenerates Figs. 3–8)
└── results/                   cached full-run *.mat, tables/report_numbers.txt
```

**Excluded via `.gitignore`:** `.venv/`, `models/`, `tools/`, regenerated `figures/out/`, `results/quick/`, local `*.log` files, and auto-generated Simulink binaries/caches (`*.slx`, `*.slxc`, `slprj/`).

**Data & Model Licenses:**
- **Spec-Bench:** H. Xia *et al.*, Findings of ACL 2024 (Apache-2.0 / MIT subsets).
- **HumanEval:** M. Chen *et al.*, arXiv:2107.03374, 2021 (MIT License).
- **SmolLM2-135M-Instruct & SmolLM2-1.7B-Instruct:** Hugging Face (Apache-2.0 License).
