"""
build_prompts.py -- assemble the 50-prompt 5-tier complexity suite.

Five objectively ordered tiers (10 prompts each = 50 total) combining
Spec-Bench (Xia et al., ACL 2024 Findings) and HumanEval (Chen et al., 2021):
  Tier 1 (T1_rag)   : Spec-Bench RAG QA (Natural Questions + DPR articles)
                      -- highest predictability (article-grounded extraction)
  Tier 2 (T2_sum)   : Spec-Bench Summarization (CNN/DailyMail articles)
                      -- high predictability (abstractive condensation)
  Tier 3 (T3_code)  : HumanEval 0-9 (Python function completion)
                      -- medium-high predictability (structured code syntax)
  Tier 4 (T4_math)  : Spec-Bench Math Reasoning (GSM8K word problems)
                      -- medium-low predictability (multi-step reasoning)
  Tier 5 (T5_reason): Spec-Bench MT-Bench (Reasoning, STEM, Humanities)
                      -- lowest predictability (open-ended synthesis/reasoning)

Output: data/prompts.json, a list of {id, tier, category, tier_label, source, text}.
Run from the project root:  python python/build_prompts.py
"""
import json
from pathlib import Path
from transformers import AutoTokenizer

ROOT = Path(__file__).resolve().parents[1]
SPEC_PATH = ROOT / "data" / "spec_bench_question.jsonl"
HE_PATH = ROOT / "data" / "humaneval_0_24.json"
TOK_DIR = ROOT / "models" / "SmolLM2-135M-Instruct"

CODE_INSTRUCTION = (
    "Complete the following Python function. "
    "Reply with the complete function only.\n\n```python\n{body}```"
)

TIER_LABELS = {
    1: "T1: RAG QA",
    2: "T2: Summarization",
    3: "T3: Code",
    4: "T4: Math",
    5: "T5: Open Reasoning",
}


def tok_len(tok, text: str) -> int:
    return len(
        tok.apply_chat_template(
            [{"role": "user", "content": text}],
            add_generation_prompt=True,
            return_dict=True,
        )["input_ids"]
    )


def main():
    tok = AutoTokenizer.from_pretrained(TOK_DIR)
    spec_rows = [
        json.loads(line)
        for line in SPEC_PATH.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    he_rows = json.loads(HE_PATH.read_text(encoding="utf-8"))

    # T1: 10 shortest Spec-Bench RAG prompts (keeps full multi-paragraph DPR articles <= ~700 tokens)
    rag_rows = [r for r in spec_rows if r.get("category") == "rag"]
    rag_rows = sorted(rag_rows, key=lambda r: (tok_len(tok, r["turns"][0]), r["question_id"]))[:10]

    # T2: first 10 Spec-Bench summarization prompts fitting <= 512 tokens
    sum_rows = [
        r for r in spec_rows
        if r.get("category") == "summarization" and tok_len(tok, r["turns"][0]) <= 512
    ][:10]

    # T3: first 10 HumanEval problems
    code_rows = he_rows[:10]

    # T4: first 10 Spec-Bench GSM8K math reasoning prompts
    math_rows = [r for r in spec_rows if r.get("category") == "math_reasoning"][:10]

    # T5: 10 MT-Bench open-ended complex prompts (4 reasoning + 3 stem + 3 humanities)
    t5_reasoning = [r for r in spec_rows if r.get("category") == "reasoning"][:4]
    t5_stem = [r for r in spec_rows if r.get("category") == "stem"][:3]
    t5_hum = [r for r in spec_rows if r.get("category") == "humanities"][:3]
    reason_rows = t5_reasoning + t5_stem + t5_hum

    assert len(rag_rows) == 10 and len(sum_rows) == 10 and len(code_rows) == 10
    assert len(math_rows) == 10 and len(reason_rows) == 10

    prompts = []

    def add(tier: int, cat: str, source: str, text: str):
        prompts.append({
            "id": len(prompts),
            "tier": tier,
            "category": cat,
            "tier_label": TIER_LABELS[tier],
            "source": source,
            "text": text,
        })

    for r in rag_rows:
        add(1, "rag", f"SpecBench/rag/{r['question_id']}", r["turns"][0])
    for r in sum_rows:
        add(2, "summarization", f"SpecBench/sum/{r['question_id']}", r["turns"][0])
    for r in code_rows:
        add(3, "code", r["task_id"], CODE_INSTRUCTION.format(body=r["prompt"]))
    for r in math_rows:
        add(4, "math", f"SpecBench/math/{r['question_id']}", r["turns"][0])
    for r in reason_rows:
        add(5, "reasoning", f"SpecBench/{r['category']}/{r['question_id']}", r["turns"][0])

    out = ROOT / "data" / "prompts.json"
    out.write_text(json.dumps(prompts, indent=1, ensure_ascii=False), encoding="utf-8")

    # Print summary per tier
    for t in range(1, 6):
        sub = [p for p in prompts if p["tier"] == t]
        lens = [tok_len(tok, p["text"]) for p in sub]
        print(f"Tier {t} ({TIER_LABELS[t]:18s}): n={len(sub)}, token len min={min(lens)}, max={max(lens)}")
    print(f"Wrote {len(prompts)} prompts to {out}")


if __name__ == "__main__":
    main()
