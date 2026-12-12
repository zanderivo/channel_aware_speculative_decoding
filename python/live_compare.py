r"""
live_compare.py -- Live side-by-side Direct (SmolLM2-1.7B) vs. Channel-Aware
Speculative Decoding (SmolLM2-135M -> PCM/CRC/Hamming/AWGN -> SmolLM2-1.7B).

Designed to be called by demo_app.m (Tab 3) in either:
  1. Warm local HTTP server mode (recommended for live demo / Q&A, ~2-4 s/run):
       .venv\Scripts\python.exe python/live_compare.py --serve --port 8765
  2. One-shot CLI mode:
       .venv\Scripts\python.exe python/live_compare.py --prompt "..." --gamma 5 \
           --mod QPSK --code none --ebn0 10 --nb 8 --law uniform --profile wan \
           --max_tokens 48 --seed 42

VRAM-safe for 4 GB GPUs (RTX 3050):
  - Target SmolLM2-1.7B-Instruct runs in bfloat16 on CUDA (~3.3 GB VRAM).
  - Draft  SmolLM2-135M-Instruct runs in float32 on CPU  (~0.5 GB RAM),
    mirroring the physical edge-CPU / cloud-GPU architecture.
r"""
from __future__ import annotations

import argparse
import json
import math
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import numpy as np
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

ROOT = Path(__file__).resolve().parents[1]
DRAFT_DIR = ROOT / "models" / "SmolLM2-135M-Instruct"
TARGET_DIR = ROOT / "models" / "SmolLM2-1.7B-Instruct"

# Paper matched-bandwidth llama.cpp Q8_0 timings (Table II, results/tables/report_numbers.txt)
TQ_MS = 5.69
TP_GAMMAS = np.array([0, 1, 3, 5, 7], dtype=np.float64)
TP_MS = np.array([56.54, 58.60, 62.72, 66.85, 70.98], dtype=np.float64)
THETA0_STREAM = 1000.0 / TP_MS[0]  # 17.6866 tok/s
S_BAUD = 100e3                      # B = 100 kHz, d = 0 -> S = 100 kbaud
K_TOP = 4
MU_LAW = 255.0


def qfunc(x: float) -> float:
    return 0.5 * math.erfc(x / math.sqrt(2.0))


def ber_awgn(ebn0_db: float, mod: str) -> tuple[float, float]:
    r"""Return (Pb, Ps) matching MATLAB berawgn for BPSK, QPSK, and Gray 16-QAM.r"""
    g = 10.0 ** (ebn0_db / 10.0)
    if mod in ("BPSK", "QPSK"):
        pb = qfunc(math.sqrt(2.0 * g))
        if mod == "BPSK":
            return pb, pb
        ps = 1.0 - (1.0 - pb) ** 2
        return pb, ps
    if mod == "16QAM":
        # Exact Gray-mapped rectangular 16-QAM (Proakis / MATLAB berawgn)
        a = math.sqrt(0.4 * g)
        # Symbol error probability for 4-PAM on each axis: Ps_pam = (3/2) Q(sqrt(2*a^2))
        q1 = 0.5 * math.erfc(a)
        p_axis = 1.5 * q1
        ps = 1.0 - (1.0 - p_axis) ** 2
        # Exact Gray 16-QAM bit error rate:
        pb = 0.25 * (3.0 * 0.5 * math.erfc(a) + 2.0 * 0.5 * math.erfc(3.0 * a) - 0.5 * math.erfc(5.0 * a))
        return max(pb, 0.0), max(ps, 0.0)
    raise ValueError(f"Unknown modulation: {mod}")


def link_frame_survival(mod: str, code: str, ebn0_db: float, gamma: int, nb: int) -> dict:
    r"""Compute Nf, Ntx, airtime_ms, and exact theoretical Pok matching theory_link.m.r"""
    bps_map = {"BPSK": 1, "QPSK": 2, "16QAM": 4}
    r = bps_map[mod]
    nf = 32 + gamma * K_TOP * (16 + nb)
    if code == "hamming":
        rc = 4.0 / 7.0
        n_coded = (nf // 4) * 7
        n_pad = (-n_coded) % r
        ntx = n_coded + n_pad
        pc, _ = ber_awgn(ebn0_db + 10.0 * math.log10(rc), mod)
        pw = 1.0 - (1.0 - pc) ** 7 - 7.0 * pc * ((1.0 - pc) ** 6)
        pok = max(0.0, min(1.0, (1.0 - pw) ** (nf // 4)))
    else:
        rc = 1.0
        n_pad = (-nf) % r
        ntx = nf + n_pad
        pb, ps = ber_awgn(ebn0_db, mod)
        if mod == "16QAM":
            pok = max(0.0, min(1.0, (1.0 - ps) ** (ntx // 4)))
        else:
            pok = max(0.0, min(1.0, (1.0 - pb) ** nf))
    airtime_ms = 1000.0 * ntx / (r * S_BAUD)
    return {
        "Nf": int(nf),
        "Ntx": int(ntx),
        "Rc": rc,
        "bitsPerSym": r,
        "airtime_ms": airtime_ms,
        "Pok": float(pok),
    }


def pcm_quantize_probs(q_top: np.ndarray, nb: int, law: str) -> np.ndarray:
    r"""Exact midpoint uniform or mu-law PCM on [0, 1], matching src/tx/pcm_quantize.m.r"""
    x = np.clip(q_top.astype(np.float64), 0.0, 1.0)
    if law == "mulaw":
        y = np.log1p(MU_LAW * x) / math.log1p(MU_LAW)
    else:
        y = x
    L = 2 ** nb
    idx = np.clip(np.floor(y * L), 0, L - 1)
    yr = (idx + 0.5) / L
    if law == "mulaw":
        xr = (np.expm1(yr * math.log1p(MU_LAW))) / MU_LAW
    else:
        xr = yr
    s = float(xr.sum())
    return xr / s if s > 0 else np.full_like(xr, 1.0 / len(xr))


def entropy_bits_torch(probs: torch.Tensor) -> float:
    return float(-(probs * torch.log2(probs.clamp_min(1e-30))).sum().item())


class SpeculativeEngine:
    def __init__(self) -> None:
        self.dev_p = "cuda" if torch.cuda.is_available() else "cpu"
        self.dtype_p = (
            torch.bfloat16
            if (self.dev_p == "cuda" and torch.cuda.is_bf16_supported())
            else torch.float32
        )
        self.dev_q = "cpu"
        self.dtype_q = torch.float32

        t0 = time.perf_counter()
        self.tok = AutoTokenizer.from_pretrained(TARGET_DIR)
        self.p_model = AutoModelForCausalLM.from_pretrained(
            TARGET_DIR, dtype=self.dtype_p
        ).to(self.dev_p).eval()
        self.q_model = AutoModelForCausalLM.from_pretrained(
            DRAFT_DIR, dtype=self.dtype_q
        ).to(self.dev_q).eval()
        self.load_s = time.perf_counter() - t0
        self.device_label = (
            f"Target: {torch.cuda.get_device_name(0)} (bf16) | Draft: CPU (fp32)"
            if self.dev_p == "cuda"
            else "Target & Draft: CPU (fp32)"
        )

    @torch.inference_mode()
    def compare(
        self,
        prompt: str,
        gamma: int = 5,
        mod: str = "QPSK",
        code: str = "none",
        ebn0: float = 10.0,
        nb: int = 8,
        law: str = "uniform",
        profile: str = "wan",
        max_tokens: int = 48,
        seed: int = 42,
        temperature: float = 1.0,
    ) -> dict:
        rng = np.random.default_rng(seed)
        link = link_frame_survival(mod, code, ebn0, gamma, nb)
        pok = link["Pok"]

        input_ids = self.tok.apply_chat_template(
            [{"role": "user", "content": prompt}],
            add_generation_prompt=True,
            return_tensors="pt",
            return_dict=True,
        )["input_ids"]
        prompt_len = int(input_ids.shape[1])

        # Prefill both models on the prompt
        t_start = time.perf_counter()
        out_p = self.p_model(input_ids.to(self.dev_p), use_cache=True)
        pkv_p = out_p.past_key_values
        p_next_logits = out_p.logits[0, -1, :].float()

        out_q = self.q_model(input_ids.to(self.dev_q), use_cache=True)
        pkv_q = out_q.past_key_values
        q_next_logits = out_q.logits[0, -1, :].float()

        eos_id = self.tok.eos_token_id
        cur_len = prompt_len

        tokens_out: list[dict] = []
        gen_ids: list[int] = []
        n_blocks = 0
        n_crc_drops = 0
        n_accepted = 0
        n_replaced = 0
        n_bonus = 0
        hqs: list[float] = []
        alphas: list[float] = []

        def softmax_temp(logits: torch.Tensor) -> torch.Tensor:
            if temperature <= 1e-4:
                probs = torch.zeros_like(logits)
                probs[int(torch.argmax(logits).item())] = 1.0
                return probs
            return torch.softmax(logits / temperature, dim=-1)

        def crop_to(pkv, target_len: int) -> None:
            cur = pkv.get_seq_length()
            if cur > target_len:
                pkv.crop(-(cur - target_len))

        def sample_categorical_np(probs_t: torch.Tensor) -> int:
            probs_np = probs_t.detach().cpu().numpy().astype(np.float64)
            probs_np = np.maximum(probs_np, 0.0)
            s = probs_np.sum()
            if s <= 0:
                return int(torch.argmax(probs_t).item())
            probs_np /= s
            return int(rng.choice(len(probs_np), p=probs_np))

        while len(gen_ids) < max_tokens:
            n_blocks += 1
            step_g = min(gamma, max_tokens - len(gen_ids))

            # ---- Edge: draft step_g tokens with top-K + PCM quantize-then-sample ----
            draft_ids: list[int] = []
            draft_qhat_maps: list[dict[int, float]] = []
            draft_q_sel: list[float] = []
            draft_hqs: list[float] = []
            draft_full_q: list[torch.Tensor] = []

            q_cur_logits = q_next_logits
            for i in range(step_g):
                q_prob = softmax_temp(q_cur_logits)
                draft_hqs.append(entropy_bits_torch(q_prob))
                draft_full_q.append(q_prob)

                vals, idxs = torch.topk(q_prob, K_TOP)
                idxs_np = idxs.cpu().numpy()
                vals_np = vals.cpu().numpy()
                qhat_np = pcm_quantize_probs(vals_np, nb, law)
                pick = int(rng.choice(K_TOP, p=qhat_np))
                tok_id = int(idxs_np[pick])
                draft_ids.append(tok_id)
                draft_q_sel.append(float(qhat_np[pick]))
                draft_qhat_maps.append({int(idxs_np[k]): float(qhat_np[k]) for k in range(K_TOP)})

                if i < step_g - 1:
                    step_in = torch.tensor([[tok_id]], dtype=torch.long, device=self.dev_q)
                    q_out = self.q_model(step_in, past_key_values=pkv_q, use_cache=True)
                    pkv_q = q_out.past_key_values
                    q_cur_logits = q_out.logits[0, -1, :].float()

            # ---- Channel: CRC-16 frame survival draw ----
            frame_ok = bool(rng.random() < pok)

            if not frame_ok:
                # Frame discarded by CRC-16 -> target emits 1 exact token alone
                n_crc_drops += 1
                p0 = softmax_temp(p_next_logits)
                # Compute alpha at position 0 for diagnostics
                q0_map = draft_qhat_maps[0]
                a0 = sum(min(float(p0[tid].item()), qv) for tid, qv in q0_map.items())
                hqs.append(draft_hqs[0])
                alphas.append(a0)

                tok_id = sample_categorical_np(p0)
                gen_ids.append(tok_id)
                tokens_out.append({
                    "id": tok_id,
                    "text": self.tok.decode([tok_id], skip_special_tokens=False),
                    "status": "crc_drop",
                    "Hq": round(draft_hqs[0], 3),
                    "alpha": round(a0, 3),
                })

                # Advance target by 1 token, rollback draft KV cache to cur_len and feed emitted token
                cur_len += 1
                crop_to(pkv_q, cur_len - 1)
                t_in_p = torch.tensor([[tok_id]], dtype=torch.long, device=self.dev_p)
                out_p = self.p_model(t_in_p, past_key_values=pkv_p, use_cache=True)
                pkv_p = out_p.past_key_values
                p_next_logits = out_p.logits[0, -1, :].float()

                t_in_q = torch.tensor([[tok_id]], dtype=torch.long, device=self.dev_q)
                out_q = self.q_model(t_in_q, past_key_values=pkv_q, use_cache=True)
                pkv_q = out_q.past_key_values
                q_next_logits = out_q.logits[0, -1, :].float()

                if tok_id == eos_id:
                    break
                continue

            # ---- Cloud: verify all step_g draft tokens in ONE parallel target pass ----
            draft_tensor = torch.tensor([draft_ids], dtype=torch.long, device=self.dev_p)
            out_p_ver = self.p_model(draft_tensor, past_key_values=pkv_p, use_cache=True)
            pkv_p = out_p_ver.past_key_values
            # Logits for position 0 came from p_next_logits; positions 1..step_g come from out_p_ver.logits[0, 0..step_g-1]
            ver_logits = torch.cat(
                [p_next_logits.unsqueeze(0), out_p_ver.logits[0, :, :].float()], dim=0
            )  # shape: (step_g + 1, V)

            emitted_in_block: list[int] = []
            rejected_at = -1
            for i in range(step_g):
                p_i = softmax_temp(ver_logits[i])
                tid = draft_ids[i]
                q_val = draft_q_sel[i]
                p_val = float(p_i[tid].item())
                q_map = draft_qhat_maps[i]
                a_i = sum(min(float(p_i[k_id].item()), qv) for k_id, qv in q_map.items())
                hqs.append(draft_hqs[i])
                alphas.append(a_i)

                accept_prob = min(1.0, p_val / max(q_val, 1e-30))
                if rng.random() < accept_prob:
                    n_accepted += 1
                    emitted_in_block.append(tid)
                    gen_ids.append(tid)
                    tokens_out.append({
                        "id": tid,
                        "text": self.tok.decode([tid], skip_special_tokens=False),
                        "status": "accepted",
                        "Hq": round(draft_hqs[i], 3),
                        "alpha": round(a_i, 3),
                    })
                    if tid == eos_id or len(gen_ids) >= max_tokens:
                        rejected_at = i
                        break
                else:
                    # First rejection: sample replacement from norm(max(0, p - qhat))
                    rejected_at = i
                    n_replaced += 1
                    q_vec = torch.zeros_like(p_i)
                    for k_id, qv in q_map.items():
                        q_vec[k_id] = qv
                    resid = torch.clamp(p_i - q_vec, min=0.0)
                    if float(resid.sum().item()) <= 1e-12:
                        resid = p_i
                    rep_id = sample_categorical_np(resid)
                    emitted_in_block.append(rep_id)
                    gen_ids.append(rep_id)
                    tokens_out.append({
                        "id": rep_id,
                        "text": self.tok.decode([rep_id], skip_special_tokens=False),
                        "status": "replaced",
                        "Hq": round(draft_hqs[i], 3),
                        "alpha": round(a_i, 3),
                    })
                    break

            if rejected_at == -1 and len(gen_ids) < max_tokens:
                # All step_g drafts accepted -> sample bonus token from p_{step_g}
                p_bonus = softmax_temp(ver_logits[step_g])
                bonus_id = sample_categorical_np(p_bonus)
                n_bonus += 1
                emitted_in_block.append(bonus_id)
                gen_ids.append(bonus_id)
                tokens_out.append({
                    "id": bonus_id,
                    "text": self.tok.decode([bonus_id], skip_special_tokens=False),
                    "status": "bonus",
                    "Hq": round(draft_hqs[-1], 3),
                    "alpha": round(alphas[-1], 3),
                })

            if gen_ids[-1] == eos_id or len(gen_ids) >= max_tokens:
                break

            # Sync KV caches to cur_len + len(emitted_in_block)
            n_emit = len(emitted_in_block)
            if rejected_at == -1:
                # Target cache already has cur_len + step_g; feed only bonus token
                cur_len += n_emit
                t_b = torch.tensor([[emitted_in_block[-1]]], dtype=torch.long, device=self.dev_p)
                out_p2 = self.p_model(t_b, past_key_values=pkv_p, use_cache=True)
                pkv_p = out_p2.past_key_values
                p_next_logits = out_p2.logits[0, -1, :].float()

                # Draft cache has cur_len - 2 (step_g - 1 tokens fed); feed last draft + bonus
                tail_q = torch.tensor([emitted_in_block[-2:]], dtype=torch.long, device=self.dev_q)
                out_q2 = self.q_model(tail_q, past_key_values=pkv_q, use_cache=True)
                pkv_q = out_q2.past_key_values
                q_next_logits = out_q2.logits[0, -1, :].float()
            else:
                # Crop target cache back to cur_len + rejected_at (accepted drafts), then feed replacement
                crop_to(pkv_p, cur_len + rejected_at)
                t_rep = torch.tensor([[emitted_in_block[-1]]], dtype=torch.long, device=self.dev_p)
                out_p2 = self.p_model(t_rep, past_key_values=pkv_p, use_cache=True)
                pkv_p = out_p2.past_key_values
                p_next_logits = out_p2.logits[0, -1, :].float()

                # Crop draft cache back to cur_len + rejected_at, then feed replacement
                crop_to(pkv_q, cur_len + rejected_at)
                q_rep = torch.tensor([[emitted_in_block[-1]]], dtype=torch.long, device=self.dev_q)
                out_q2 = self.q_model(q_rep, past_key_values=pkv_q, use_cache=True)
                pkv_q = out_q2.past_key_values
                q_next_logits = out_q2.logits[0, -1, :].float()
                cur_len += n_emit

        wall_s = time.perf_counter() - t_start
        n_tok = max(len(gen_ids), 1)
        mean_tau = n_tok / max(n_blocks, 1)
        mean_hq = float(np.mean(hqs)) if hqs else 0.0
        mean_alpha = float(np.mean(alphas)) if alphas else 0.0

        # Paper Eq. (3) matched-bandwidth llama.cpp throughput model
        trtt_ms = 20.0 if profile == "wan" else 5.0
        tp_g_ms = float(np.interp(gamma, TP_GAMMAS, TP_MS))
        tblk_ms = gamma * TQ_MS + link["airtime_ms"] + trtt_ms + tp_g_ms
        spec_tok_s = mean_tau / (tblk_ms / 1000.0)
        speedup = spec_tok_s / THETA0_STREAM
        passes_saved_pct = 100.0 * (1.0 - n_blocks / n_tok)

        full_text = self.tok.decode(gen_ids, skip_special_tokens=True)
        return {
            "mode": "live_llm",
            "device": self.device_label,
            "prompt": prompt,
            "config": {
                "gamma": gamma,
                "mod": mod,
                "code": code,
                "ebn0": ebn0,
                "nb": nb,
                "law": law,
                "profile": profile,
                "seed": seed,
            },
            "text": full_text,
            "tokens": tokens_out,
            "n_tokens": n_tok,
            "direct_passes": n_tok,
            "spec_passes": n_blocks,
            "n_accepted": n_accepted,
            "n_replaced": n_replaced,
            "n_bonus": n_bonus,
            "n_crc_drops": n_crc_drops,
            "passes_saved_pct": round(passes_saved_pct, 1),
            "mean_Hq": round(mean_hq, 3),
            "mean_alpha": round(mean_alpha, 3),
            "mean_tau": round(mean_tau, 3),
            "Pok_theory": round(pok, 4),
            "Nf": link["Nf"],
            "Ntx": link["Ntx"],
            "airtime_ms": round(link["airtime_ms"], 3),
            "Tblk_ms": round(tblk_ms, 2),
            "direct_tok_s": round(THETA0_STREAM, 2),
            "spec_tok_s": round(spec_tok_s, 2),
            "speedup": round(speedup, 2),
            "direct_ms_per_tok": round(TP_MS[0], 2),
            "spec_ms_per_tok": round(tblk_ms / max(mean_tau, 1e-6), 2),
            "wall_s": round(wall_s, 2),
        }

    @torch.inference_mode()
    def run_direct(
        self,
        prompt: str,
        max_tokens: int = 48,
        seed: int = 42,
        temperature: float = 1.0,
        profile: str = "wan",
    ) -> dict:
        """Autoregressive target-only generation on SmolLM2-1.7B (no draft model, no uplink)."""
        rng = np.random.default_rng(seed)
        input_ids = self.tok.apply_chat_template(
            [{"role": "user", "content": prompt}],
            add_generation_prompt=True,
            return_tensors="pt",
            return_dict=True,
        )["input_ids"].to(self.dev_p)

        t_start = time.perf_counter()
        out_p = self.p_model(input_ids, use_cache=True)
        pkv_p = out_p.past_key_values
        next_logits = out_p.logits[0, -1, :].float()
        eos_id = self.tok.eos_token_id

        tokens_out: list[dict] = []
        gen_ids: list[int] = []
        hps: list[float] = []

        for _ in range(max_tokens):
            if temperature <= 1e-4:
                probs = torch.zeros_like(next_logits)
                probs[int(torch.argmax(next_logits).item())] = 1.0
            else:
                probs = torch.softmax(next_logits / temperature, dim=-1)
            hp = entropy_bits_torch(probs)
            hps.append(hp)
            probs_np = np.maximum(probs.detach().cpu().numpy().astype(np.float64), 0.0)
            s = probs_np.sum()
            tok_id = int(rng.choice(len(probs_np), p=probs_np / s)) if s > 0 else int(torch.argmax(probs).item())

            gen_ids.append(tok_id)
            tokens_out.append({
                "id": tok_id,
                "text": self.tok.decode([tok_id], skip_special_tokens=False),
                "status": "direct",
                "Hq": round(hp, 3),
                "alpha": 1.0,
            })
            if tok_id == eos_id:
                break
            step_in = torch.tensor([[tok_id]], dtype=torch.long, device=self.dev_p)
            out_p = self.p_model(step_in, past_key_values=pkv_p, use_cache=True)
            pkv_p = out_p.past_key_values
            next_logits = out_p.logits[0, -1, :].float()

        wall_s = time.perf_counter() - t_start
        n_tok = max(len(gen_ids), 1)
        full_text = self.tok.decode(gen_ids, skip_special_tokens=True)
        return {
            "mode": "direct_llm",
            "device": self.device_label,
            "prompt": prompt,
            "config": {"mode": "direct", "profile": profile, "seed": seed},
            "text": full_text,
            "tokens": tokens_out,
            "n_tokens": n_tok,
            "direct_passes": n_tok,
            "spec_passes": n_tok,
            "n_accepted": 0,
            "n_replaced": 0,
            "n_bonus": 0,
            "n_crc_drops": 0,
            "passes_saved_pct": 0.0,
            "mean_Hq": round(float(np.mean(hps)) if hps else 0.0, 3),
            "mean_alpha": 1.0,
            "mean_tau": 1.0,
            "Pok_theory": 1.0,
            "Nf": 0,
            "Ntx": 0,
            "airtime_ms": 0.0,
            "Tblk_ms": round(float(TP_MS[0]), 2),
            "direct_tok_s": round(THETA0_STREAM, 2),
            "spec_tok_s": round(THETA0_STREAM, 2),
            "speedup": 1.0,
            "direct_ms_per_tok": round(float(TP_MS[0]), 2),
            "spec_ms_per_tok": round(float(TP_MS[0]), 2),
            "wall_s": round(wall_s, 2),
        }


def run_server(port: int) -> None:
    print(f"[live_compare] Loading SmolLM2-1.7B (CUDA bf16) + SmolLM2-135M (CPU fp32)...", flush=True)
    eng = SpeculativeEngine()
    print(f"[live_compare] Ready in {eng.load_s:.1f} s ({eng.device_label}). Listening on http://127.0.0.1:{port}", flush=True)

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):
            pass

        def _send_json(self, code: int, payload: dict):
            body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path == "/health":
                self._send_json(200, {"status": "ok", "device": eng.device_label})
            else:
                self._send_json(404, {"error": "not found"})

        def do_POST(self):
            if self.path != "/compare":
                self._send_json(404, {"error": "not found"})
                return
            try:
                length = int(self.headers.get("Content-Length", "0"))
                req = json.loads(self.rfile.read(length).decode("utf-8"))
                req_mode = str(req.get("mode", "speculative")).lower()
                if req_mode == "direct":
                    res = eng.run_direct(
                        prompt=str(req.get("prompt", "")),
                        max_tokens=int(req.get("max_tokens", 48)),
                        seed=int(req.get("seed", 42)),
                        temperature=float(req.get("temperature", 1.0)),
                        profile=str(req.get("profile", "wan")),
                    )
                else:
                    res = eng.compare(
                        prompt=str(req.get("prompt", "")),
                        gamma=int(req.get("gamma", 5)),
                        mod=str(req.get("mod", "QPSK")),
                        code=str(req.get("code", "none")),
                        ebn0=float(req.get("ebn0", 10.0)),
                        nb=int(req.get("nb", 8)),
                        law=str(req.get("law", "uniform")),
                        profile=str(req.get("profile", "wan")),
                        max_tokens=int(req.get("max_tokens", 48)),
                        seed=int(req.get("seed", 42)),
                        temperature=float(req.get("temperature", 1.0)),
                    )
                self._send_json(200, res)
            except Exception as exc:
                self._send_json(500, {"error": str(exc)})

    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--serve", action="store_true", help="Run persistent warm HTTP server")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--prompt", type=str, default="")
    ap.add_argument("--prompt-file", type=str, default="")
    ap.add_argument("--mode", type=str, default="speculative", choices=["speculative", "direct"])
    ap.add_argument("--gamma", type=int, default=5)
    ap.add_argument("--mod", type=str, default="QPSK")
    ap.add_argument("--code", type=str, default="none")
    ap.add_argument("--ebn0", type=float, default=10.0)
    ap.add_argument("--nb", type=int, default=8)
    ap.add_argument("--law", type=str, default="uniform")
    ap.add_argument("--profile", type=str, default="wan")
    ap.add_argument("--max_tokens", type=int, default=48)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--out", type=str, default="")
    args = ap.parse_args()

    if args.serve:
        run_server(args.port)
        return

    prompt_txt = Path(args.prompt_file).read_text(encoding="utf-8") if args.prompt_file else args.prompt
    eng = SpeculativeEngine()
    if args.mode == "direct":
        res = eng.run_direct(
            prompt=prompt_txt,
            max_tokens=args.max_tokens,
            seed=args.seed,
            profile=args.profile,
        )
    else:
        res = eng.compare(
            prompt=prompt_txt,
            gamma=args.gamma,
            mod=args.mod,
            code=args.code,
            ebn0=args.ebn0,
            nb=args.nb,
            law=args.law,
            profile=args.profile,
            max_tokens=args.max_tokens,
            seed=args.seed,
        )
    txt = json.dumps(res, ensure_ascii=False, indent=2)
    if args.out:
        Path(args.out).write_text(txt, encoding="utf-8")
    else:
        print(txt)


if __name__ == "__main__":
    main()
