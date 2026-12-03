#!/usr/bin/env python3
"""LoRA fine-tuning starter for a Chinese GPT-2 model (Nova IME "Mode A" model plugin).

Fine-tunes ``uer/gpt2-chinese-cluecorpussmall`` (character-level vocabulary, which
matches Nova's fast char-aligned beam mode) on your own plain-text corpus with
LoRA, then merges the adapter back into the base weights and saves a regular
Hugging Face model directory. That directory can be converted to GGUF with
llama.cpp (see docs/model-training.md).

Corpus format: a UTF-8 text file, one sentence/paragraph per line. Blank lines
are ignored. Lines longer than ``--max-length`` tokens are truncated.

Install dependencies:

    pip install torch transformers peft datasets accelerate

Example:

    python3 scripts/train_gpt2_lora.py \\
        --corpus my_corpus.txt \\
        --output-dir out/gpt2-chinese-ime \\
        --epochs 3 --lr 2e-4 --rank 16

Result layout (``--output-dir``):

    out/gpt2-chinese-ime/
        merged/        merged HF model + tokenizer (convert this to GGUF)
        adapter/       the LoRA adapter alone (small, for later re-merging)
"""

from __future__ import annotations

import argparse
import os
import sys

DEFAULT_BASE_MODEL = "uer/gpt2-chinese-cluecorpussmall"


def _missing(package: str, exc: ImportError) -> "None":
    sys.exit(
        f"error: cannot import '{package}' ({exc}).\n"
        "Install the training dependencies first:\n"
        "    pip install torch transformers peft datasets accelerate"
    )


try:
    import torch  # noqa: F401
except ImportError as e:  # pragma: no cover
    _missing("torch", e)

try:
    from transformers import (
        AutoModelForCausalLM,
        AutoTokenizer,
        DataCollatorForLanguageModeling,
        Trainer,
        TrainingArguments,
    )
except ImportError as e:  # pragma: no cover
    _missing("transformers", e)

try:
    from peft import LoraConfig, PeftModel, get_peft_model
except ImportError as e:  # pragma: no cover
    _missing("peft", e)

try:
    from datasets import load_dataset
except ImportError as e:  # pragma: no cover
    _missing("datasets", e)


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(
        description="LoRA fine-tune uer/gpt2-chinese-cluecorpussmall on a text corpus "
        "and save a merged HF model directory ready for GGUF conversion."
    )
    p.add_argument("--corpus", required=True, help="UTF-8 text file, one sample per line")
    p.add_argument("--output-dir", required=True, help="where to write adapter/ and merged/")
    p.add_argument("--base-model", default=DEFAULT_BASE_MODEL,
                   help=f"HF model id or local path (default: {DEFAULT_BASE_MODEL})")
    p.add_argument("--epochs", type=float, default=3.0, help="training epochs (default 3)")
    p.add_argument("--lr", type=float, default=2e-4, help="learning rate (default 2e-4)")
    p.add_argument("--rank", type=int, default=16, help="LoRA rank r (default 16)")
    p.add_argument("--alpha", type=int, default=None, help="LoRA alpha (default: 2 * rank)")
    p.add_argument("--dropout", type=float, default=0.05, help="LoRA dropout (default 0.05)")
    p.add_argument("--batch-size", type=int, default=16, help="per-device batch size (default 16)")
    p.add_argument("--grad-accum", type=int, default=1, help="gradient accumulation steps")
    p.add_argument("--max-length", type=int, default=128, help="max tokens per sample (default 128)")
    p.add_argument("--val-ratio", type=float, default=0.02,
                   help="fraction of lines held out for validation loss (default 0.02, 0 to disable)")
    p.add_argument("--seed", type=int, default=42)
    return p.parse_args()


def main() -> None:
    args = parse_args()
    if not os.path.isfile(args.corpus):
        sys.exit(f"error: corpus file not found: {args.corpus}")
    if args.rank <= 0:
        sys.exit("error: --rank must be a positive integer")

    adapter_dir = os.path.join(args.output_dir, "adapter")
    merged_dir = os.path.join(args.output_dir, "merged")
    os.makedirs(args.output_dir, exist_ok=True)

    print(f"[1/5] loading tokenizer and base model: {args.base_model}")
    # The uer GPT-2 checkpoints ship a BERT-style char tokenizer, so AutoTokenizer is required.
    tokenizer = AutoTokenizer.from_pretrained(args.base_model)
    if tokenizer.pad_token is None:
        tokenizer.pad_token = tokenizer.eos_token or tokenizer.sep_token
    model = AutoModelForCausalLM.from_pretrained(args.base_model)

    print("[2/5] attaching LoRA adapter")
    lora = LoraConfig(
        r=args.rank,
        lora_alpha=args.alpha if args.alpha is not None else 2 * args.rank,
        lora_dropout=args.dropout,
        bias="none",
        task_type="CAUSAL_LM",
        # GPT-2 packs q/k/v into one Conv1D called c_attn; also adapt the MLP.
        target_modules=["c_attn", "c_proj", "c_fc"],
        fan_in_fan_out=True,  # required for GPT-2's Conv1D layers
    )
    model = get_peft_model(model, lora)
    model.print_trainable_parameters()

    print(f"[3/5] tokenizing corpus: {args.corpus}")
    raw = load_dataset("text", data_files={"train": args.corpus})["train"]
    raw = raw.filter(lambda ex: len(ex["text"].strip()) > 0)
    if len(raw) == 0:
        sys.exit("error: corpus has no non-empty lines")

    def tok(batch):
        return tokenizer(batch["text"], truncation=True, max_length=args.max_length)

    data = raw.map(tok, batched=True, remove_columns=["text"])
    eval_ds = None
    if args.val_ratio > 0 and len(data) >= 50:
        split = data.train_test_split(test_size=args.val_ratio, seed=args.seed)
        data, eval_ds = split["train"], split["test"]
    print(f"      train samples: {len(data)}, validation samples: {len(eval_ds) if eval_ds else 0}")

    print("[4/5] training")
    train_args = TrainingArguments(
        output_dir=os.path.join(args.output_dir, "checkpoints"),
        num_train_epochs=args.epochs,
        learning_rate=args.lr,
        per_device_train_batch_size=args.batch_size,
        gradient_accumulation_steps=args.grad_accum,
        warmup_ratio=0.03,
        lr_scheduler_type="cosine",
        logging_steps=20,
        save_strategy="no",
        report_to="none",
        seed=args.seed,
    )
    trainer = Trainer(
        model=model,
        args=train_args,
        train_dataset=data,
        eval_dataset=eval_ds,
        data_collator=DataCollatorForLanguageModeling(tokenizer, mlm=False),
    )
    trainer.train()
    if eval_ds is not None:
        metrics = trainer.evaluate()
        print(f"      validation loss: {metrics.get('eval_loss'):.4f}")

    print("[5/5] saving adapter and merged model")
    model.save_pretrained(adapter_dir)
    # Reload the base weights in full precision and merge, so the saved model is a
    # plain GPT2LMHeadModel with no peft wrappers (what convert_hf_to_gguf.py expects).
    base = AutoModelForCausalLM.from_pretrained(args.base_model)
    merged = PeftModel.from_pretrained(base, adapter_dir).merge_and_unload()
    merged.save_pretrained(merged_dir)
    tokenizer.save_pretrained(merged_dir)

    print(f"\ndone. merged HF model: {merged_dir}")
    print("next: convert to GGUF, e.g.")
    print(f"  python3 convert_hf_to_gguf.py {merged_dir} --outfile model-f16.gguf --outtype f16")
    print("  llama-quantize model-f16.gguf model.gguf Q8_0")
    print("then package it as a .novaplugin (see docs/model-training.md).")


if __name__ == "__main__":
    main()
