"""
export_trace.py -- one-time export of the language-model probability trace.

Runs the draft model (SmolLM2-135M-Instruct, M_q) and the target model
(SmolLM2-1.7B-Instruct, M_p) on the 50 prompts of data/prompts.json (5 graded
complexity tiers x 10 prompts) and stores per-position probabilities, entropies,
exact full-vocabulary acceptance alpha_0, and measured pass timings in
data/traces.mat.

Memory-safe sequential GPU loading (for 4 GB RTX 3050):
  1. Load ONLY target M_p (1.7B) in bfloat16 on CUDA (~3.3 GB VRAM).
     Generate up to 128 tokens per prompt at temperature 1.0 (seed 42 + i).
     Teacher-force on the sequence, slice only generated positions before
     softmax in float32, store top-256 and full-vocab P in float16 on CPU RAM.
     Benchmark target pass latency T_p(gamma) on GPU, then free M_p.
  2. Load draft M_q (135M) in float32 on CUDA, teacher-force all sequences,
     compute exact top-16, p_at_q, H(q), and exact full-vocab alpha_0 = sum min(P, Q).
     Benchmark PyTorch draft latency on CPU and GPU for reference.
  3. If local llama.cpp binaries and GGUF Q8_0 checkpoints are present under
     tools/llama_cpp and models/, benchmark both M_q (CPU) and M_p (GPU) in
     the same compiled C++ runtime so T_q / T_p reflects model compute rather
     than eager Python layer-dispatch overhead.

Run from the project root:
  python python/export_trace.py            # full 50-prompt export
  python python/export_trace.py --smoke 5  # 1 prompt per tier feasibility gate
"""
import argparse
import gc
import json
import platform
import re
import statistics
import subprocess
import time
from datetime import datetime
from pathlib import Path

import numpy as np
import scipy.io as sio
import torch
import transformers
from transformers import AutoModelForCausalLM, AutoTokenizer, GenerationConfig

ROOT = Path(__file__).resolve().parents[1]
DRAFT_DIR = ROOT / "models" / "SmolLM2-135M-Instruct"
TARGET_DIR = ROOT / "models" / "SmolLM2-1.7B-Instruct"
LLAMA_CLI = ROOT / "tools" / "llama_cpp" / "llama-completion.exe"
LLAMA_BENCH = ROOT / "tools" / "llama_cpp" / "llama-bench.exe"
DRAFT_GGUF = ROOT / "models" / "gguf" / "SmolLM2-135M-Instruct-Q8_0.gguf"
TARGET_GGUF = ROOT / "models" / "gguf" / "SmolLM2-1.7B-Instruct-Q8_0.gguf"

SEED = 42
MAX_NEW = 128          # tokens generated per prompt
TOP_Q = 16             # draft entries stored per position (K = 4 is used; 16 allows a K sweep)
TOP_P = 256            # target entries stored per position (statistics only)
GAMMAS = [0, 1, 3, 5, 7]
CTX = 128              # context length for timing
WARMUP, REPS = 10, 50


def load(model_dir, device, dtype):
    m = AutoModelForCausalLM.from_pretrained(model_dir, dtype=dtype)
    return m.to(device).eval()


def entropy_bits(P):
    return -(P * torch.log2(P.clamp_min(1e-30))).sum(-1)


@torch.inference_mode()
def time_pass(model, device, ctx_ids, n_new):
    """Median wall time of one forward pass over n_new tokens after a cached prefix."""
    sync = (lambda: torch.cuda.synchronize()) if device == "cuda" else (lambda: None)
    ctx = ctx_ids.to(device)
    prefix, new = ctx[:, :-n_new], ctx[:, -n_new:]
    pkv = model(prefix, use_cache=True).past_key_values
    times = []
    for r in range(WARMUP + REPS):
        sync()
        t0 = time.perf_counter()
        model(new, past_key_values=pkv, use_cache=True)
        sync()
        if r >= WARMUP:
            times.append(time.perf_counter() - t0)
        pkv.crop(-n_new)
    return statistics.median(times)


def bench_llama_cpp():
    """Benchmark compiled C++ llama.cpp latency on matched CPU bandwidth (Q8_0).

    Uses llama-bench JSON output:
      - Draft (135M Q8_0, matched CPU, -ngl 0 -t 4): T_q = 1 / tg_tok_per_s
      - Target (1.7B Q8_0, matched CPU, -ngl 0 -t 4): T_p(0) = 1 / tg_tok_per_s,
        plus batch-verification scaling via prompt-eval throughput for g+1 tokens.
      - Also records full-GPU Q8_0 timings (-ngl 99) for hardware transparency.
    """
    if not (LLAMA_BENCH.exists() and DRAFT_GGUF.exists() and TARGET_GGUF.exists()):
        return None
    # Draft on CPU (matched bandwidth, 4 threads)
    cmd_q = [
        str(LLAMA_BENCH), "-m", str(DRAFT_GGUF),
        "-p", "0", "-n", "128", "-ngl", "0", "-t", "4", "-r", "3", "-o", "json"
    ]
    res_q = json.loads(subprocess.check_output(cmd_q, text=True))
    tq_ts = next(r["avg_ts"] for r in res_q if r["n_gen"] > 0)
    tq_cpu = 1.0 / tq_ts

    # Target on matched CPU (4 threads, -n 64 for fast measurement)
    cmd_p = [
        str(LLAMA_BENCH), "-m", str(TARGET_GGUF),
        "-p", "128", "-n", "64", "-ngl", "0", "-t", "4", "-r", "3", "-o", "json"
    ]
    res_p = json.loads(subprocess.check_output(cmd_p, text=True))
    tg_ts = next(r["avg_ts"] for r in res_p if r["n_gen"] > 0)
    pp_ts = next(r["avg_ts"] for r in res_p if r["n_prompt"] > 0)
    tp0 = 1.0 / tg_ts
    tp_list = [tp0 + g / pp_ts for g in GAMMAS]

    # Also measure GPU Q8_0 (-ngl 99) for transparency
    res_qg = json.loads(subprocess.check_output([
        str(LLAMA_BENCH), "-m", str(DRAFT_GGUF),
        "-p", "0", "-n", "128", "-ngl", "99", "-r", "3", "-o", "json"
    ], text=True))
    tq_gpu = 1.0 / next(r["avg_ts"] for r in res_qg if r["n_gen"] > 0)

    res_pg = json.loads(subprocess.check_output([
        str(LLAMA_BENCH), "-m", str(TARGET_GGUF),
        "-p", "128", "-n", "128", "-ngl", "99", "-r", "3", "-o", "json"
    ], text=True))
    tp0_gpu_q8 = 1.0 / next(r["avg_ts"] for r in res_pg if r["n_gen"] > 0)

    print(f"[llama.cpp Q8_0 matched-BW] T_q = {tq_cpu*1e3:.2f} ms ({tq_ts:.1f} tok/s), "
          f"T_p(0) = {tp0*1e3:.2f} ms ({tg_ts:.1f} tok/s), pp128 = {pp_ts:.1f} tok/s")
    print(f"[llama.cpp Q8_0 GPU ref   ] T_q_gpu = {tq_gpu*1e3:.2f} ms, T_p_gpu = {tp0_gpu_q8*1e3:.2f} ms")
    return {
        "Tq_cpu": tq_cpu,
        "Tq_gpu": tq_gpu,
        "Tp_gpu": np.array(tp_list, dtype=np.float64),
        "Tp_gpu_q8": tp0_gpu_q8,
        "pp_ts": pp_ts,
        "tg_ts": tg_ts,
        "tq_ts": tq_ts,
        "engine": "llama.cpp-Q8_0-matched",
    }


def select_prompts(prompts, smoke_n):
    if smoke_n <= 0:
        return prompts
    # Pick 1 prompt from each tier when smoke_n == 5, or even slices
    tiers = sorted(set(p["tier"] for p in prompts))
    picked = []
    per_tier = max(1, smoke_n // len(tiers))
    for t in tiers:
        picked.extend([p for p in prompts if p["tier"] == t][:per_tier])
    return picked[:smoke_n]


@torch.no_grad()
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--smoke", type=int, default=0, help="Run feasibility smoke test on N prompts (e.g. 5)")
    args = ap.parse_args()

    torch.manual_seed(SEED)
    torch.backends.cuda.matmul.allow_tf32 = False
    torch.backends.cudnn.allow_tf32 = False
    dev = "cuda" if torch.cuda.is_available() else "cpu"
    all_prompts = json.loads((ROOT / "data" / "prompts.json").read_text(encoding="utf-8"))
    prompts = select_prompts(all_prompts, args.smoke)

    tok = AutoTokenizer.from_pretrained(TARGET_DIR)
    tok_q = AutoTokenizer.from_pretrained(DRAFT_DIR)
    assert tok.get_vocab() == tok_q.get_vocab(), "draft and target must share a vocabulary"

    gcfg = GenerationConfig(
        do_sample=True, temperature=1.0, top_k=0, top_p=1.0,
        max_new_tokens=MAX_NEW, eos_token_id=tok.eos_token_id,
        pad_token_id=tok.eos_token_id,
    )

    # =====================================================================
    # PASS 1: Target model (SmolLM2-1.7B-Instruct, bf16 on GPU)
    # =====================================================================
    target_dtype = torch.bfloat16 if (dev == "cuda" and torch.cuda.is_bf16_supported()) else torch.float32
    print(f"Loading target {TARGET_DIR.name} in {target_dtype} on {dev} ...")
    p_model = load(TARGET_DIR, dev, target_dtype)
    V = p_model.config.vocab_size
    assert V == 49152

    seq_records = []
    first_seq = None
    for i, pr in enumerate(prompts):
        ids = tok.apply_chat_template(
            [{"role": "user", "content": pr["text"]}],
            add_generation_prompt=True, return_tensors="pt", return_dict=True
        )["input_ids"].to(dev)
        L = ids.shape[1]
        torch.manual_seed(SEED + pr["id"])
        out = p_model.generate(ids, generation_config=gcfg)
        gen = out[0, L:]
        n = gen.numel()
        if first_seq is None or out.shape[1] > first_seq.shape[1]:
            first_seq = out.cpu()

        # Slice generated positions BEFORE float32 cast & softmax to minimize peak VRAM
        logits_gen = p_model(out, use_cache=False).logits[0, L - 1:-1].float()
        P = torch.softmax(logits_gen, dim=-1)
        pv, pi = P.topk(TOP_P, dim=-1)
        hp = entropy_bits(P).cpu().numpy().astype(np.float64)
        p_gen = P.gather(1, gen[:, None])[:, 0].cpu().numpy().astype(np.float64)

        seq_records.append({
            "pr": pr,
            "out_cpu": out.cpu(),
            "L": L,
            "n": n,
            "gen": gen.cpu().numpy().astype(np.int32),
            "P_cpu_f16": P.half().cpu(),          # ~12 MB max per prompt in CPU RAM
            "p_top_ids": pi.cpu().numpy().astype(np.int32),
            "p_top": pv.cpu().numpy().astype(np.float32),
            "p_gen": p_gen,
            "Hp": hp,
        })
        print(f"  [Pass 1 target {i+1:2d}/{len(prompts)}] T{pr['tier']} {pr['category']:13s} L={L:3d} n={n:3d}", flush=True)
        del logits_gen, P, pv, pi, out, ids
        if dev == "cuda":
            torch.cuda.empty_cache()

    # Time target in PyTorch (bf16 on GPU)
    ctx_use = min(CTX, first_seq.shape[1] - max(GAMMAS) - 2)
    tp_pt = [time_pass(p_model, dev, first_seq[:, :ctx_use + g + 1], g + 1) for g in GAMMAS]
    print("PyTorch T_p (GPU, bf16) = " + ", ".join(f"g={g}: {t*1e3:.2f} ms" for g, t in zip(GAMMAS, tp_pt)))

    # Unload target completely before loading draft
    del p_model
    gc.collect()
    if dev == "cuda":
        torch.cuda.empty_cache()

    # =====================================================================
    # PASS 2: Draft model (SmolLM2-135M-Instruct, float32)
    # =====================================================================
    print(f"Loading draft {DRAFT_DIR.name} in float32 on {dev} ...")
    q_model = load(DRAFT_DIR, dev, torch.float32)
    assert q_model.config.vocab_size == V

    cols = {k: [] for k in [
        "prompt_id", "pos", "gen_token", "q_top_ids", "q_top", "p_at_q",
        "p_top_ids", "p_top", "p_gen", "Hp", "Hq", "alpha0"
    ]}
    gens = []
    for i, rec in enumerate(seq_records):
        pr = rec["pr"]
        out = rec["out_cpu"].to(dev)
        L, n = rec["L"], rec["n"]
        logits_q = q_model(out, use_cache=False).logits[0, L - 1:-1].float()
        Q = torch.softmax(logits_q, dim=-1)
        qv, qi = Q.topk(TOP_Q, dim=-1)
        P_full = rec["P_cpu_f16"].to(dev, dtype=torch.float32)

        cols["prompt_id"].append(np.full(n, i + 1, np.int32))
        cols["pos"].append(np.arange(1, n + 1, dtype=np.int32))
        cols["gen_token"].append(rec["gen"])
        cols["q_top_ids"].append(qi.cpu().numpy().astype(np.int32))
        cols["q_top"].append(qv.cpu().numpy().astype(np.float64))
        cols["p_at_q"].append(P_full.gather(1, qi).cpu().numpy().astype(np.float64))
        cols["p_top_ids"].append(rec["p_top_ids"])
        cols["p_top"].append(rec["p_top"])
        cols["p_gen"].append(rec["p_gen"])
        cols["Hp"].append(rec["Hp"])
        cols["Hq"].append(entropy_bits(Q).cpu().numpy().astype(np.float64))
        cols["alpha0"].append(torch.minimum(P_full, Q).sum(-1).cpu().numpy().astype(np.float64))
        gens.append({
            **pr,
            "n_tokens": int(n),
            "mean_alpha0": float(cols["alpha0"][-1].mean()),
            "mean_Hq": float(cols["Hq"][-1].mean()),
            "generation": tok.decode(rec["gen"], skip_special_tokens=False),
        })
        print(f"  [Pass 2 draft  {i+1:2d}/{len(prompts)}] T{pr['tier']} {pr['category']:13s} "
              f"Hq={cols['Hq'][-1].mean():.2f} alpha0={cols['alpha0'][-1].mean():.3f}", flush=True)
        del logits_q, Q, P_full, qv, qi, out
        rec["P_cpu_f16"] = None

    ctx_q = first_seq[:, :ctx_use + 1]
    tq_pt_gpu = time_pass(q_model, dev, ctx_q, 1)
    q_cpu = load(DRAFT_DIR, "cpu", torch.float32)
    tq_pt_cpu = time_pass(q_cpu, "cpu", ctx_q, 1)
    print(f"PyTorch T_q (CPU) = {tq_pt_cpu*1e3:.2f} ms, T_q (GPU) = {tq_pt_gpu*1e3:.2f} ms")

    del q_model, q_cpu
    gc.collect()
    if dev == "cuda":
        torch.cuda.empty_cache()

    trace = {k: np.concatenate(v, 0) for k, v in cols.items()}

    # =====================================================================
    # PASS 3: Compiled C++ llama.cpp benchmark (if present)
    # =====================================================================
    llama_tm = bench_llama_cpp()
    if llama_tm is not None:
        tq_use = llama_tm["Tq_cpu"]
        tq_gpu_use = llama_tm["Tq_gpu"]
        tp_use = llama_tm["Tp_gpu"]
        tp_gpu_q8 = llama_tm["Tp_gpu_q8"]
        engine = llama_tm["engine"]
    else:
        tq_use = tq_pt_cpu
        tq_gpu_use = tq_pt_gpu
        tp_use = np.array(tp_pt, dtype=np.float64)
        tp_gpu_q8 = float(tp_pt[0])
        engine = "pytorch-eager"

    print("\n=== Per-tier summary ===")
    ptiers = np.array([p["tier"] for p in prompts])
    for t in sorted(set(ptiers)):
        idxs = [k + 1 for k, p in enumerate(prompts) if p["tier"] == t]
        mask = np.isin(trace["prompt_id"], idxs)
        print(f"  Tier {t}: n={mask.sum():4d} pos, H(q)={trace['Hq'][mask].mean():.3f}, "
              f"H(p)={trace['Hp'][mask].mean():.3f}, alpha0={trace['alpha0'][mask].mean():.4f}")
    print(f"Overall: {trace['alpha0'].size} positions, mean alpha0 = {trace['alpha0'].mean():.4f}, engine = {engine}")

    if args.smoke > 0:
        print("Smoke test complete; skipping overwrite of data/traces.mat and data/generations.json.")
        return

    meta = {
        "draft_model": "HuggingFaceTB/SmolLM2-135M-Instruct",
        "target_model": "HuggingFaceTB/SmolLM2-1.7B-Instruct",
        "seed": SEED, "max_new_tokens": MAX_NEW, "temperature": 1.0,
        "timing_engine": engine,
        "torch": torch.__version__, "transformers": transformers.__version__,
        "device": torch.cuda.get_device_name(0) if dev == "cuda" else "cpu",
        "cpu": platform.processor(), "cpu_threads": torch.get_num_threads(),
        "created": datetime.now().isoformat(timespec="seconds"),
    }
    timing = {
        "Tq_cpu": tq_use,
        "Tq_gpu": tq_gpu_use,
        "Tp_gpu": tp_use,
        "Tp_gpu_q8": tp_gpu_q8,
        "Tq_pt_cpu": tq_pt_cpu,
        "Tq_pt_gpu": tq_pt_gpu,
        "Tp_pt_gpu": np.array(tp_pt, dtype=np.float64),
        "gammas": np.array(GAMMAS, np.float64),
        "ctx": ctx_use, "reps": REPS, "warmup": WARMUP,
    }
    sio.savemat(
        ROOT / "data" / "traces.mat",
        {
            **trace,
            "timing": timing,
            "meta": meta,
            "prompt_tier": np.array([p["tier"] for p in prompts], dtype=np.int32),
            "prompt_tier_label": np.array([p["tier_label"] for p in prompts], dtype=object),
            "prompt_category": np.array([p["category"] for p in prompts], dtype=object),
            "prompt_source": np.array([p["source"] for p in prompts], dtype=object),
        },
        do_compression=True,
    )
    (ROOT / "data" / "generations.json").write_text(
        json.dumps(gens, indent=1, ensure_ascii=False), encoding="utf-8"
    )
    print(f"Saved data/traces.mat and data/generations.json.")


if __name__ == "__main__":
    main()
