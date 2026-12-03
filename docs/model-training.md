# 训练并打包自己的 Nova 语言模型

本文说明如何准备一个能被 Nova（`v1.0.6+`）加载的本地语言模型，并打包成 `.novaplugin`。manifest 字段、校验规则和导入流程见 [plugin-guide.md](plugin-guide.md) 中的 `model` 类型一节。

## 支持的架构

manifest 里的 `arch` 可以是：

| `arch` | 典型模型 |
| --- | --- |
| `gpt2` | gpt2-chinese 系列（如 `uer/gpt2-chinese-cluecorpussmall`） |
| `llama` | 自训的 Llama 结构小模型；Llama-3.2 等通用 BPE 模型 |
| `qwen2` | Qwen2.5（如 Qwen2.5-0.5B） |
| `qwen3` | Qwen3（如 Qwen3-0.6B）、MiniCPM 等同结构模型 |
| `qwen35` | Qwen3.5（如 Qwen3.5-0.8B，混合结构） |

不写 `arch` 时默认 `gpt2`。填其他值，校验会报错：`arch 只能是 gpt2、llama、qwen2、qwen3 或 qwen35，现在是 <arch>`。

## 两种推理模式（自动选择）

Nova 根据 `arch` 和词表自动选择模式，你不需要在 manifest 里指定。

- **模式 A：字对齐束搜索（快）**。`gpt2` / `llama` 且词表按汉字对齐：每个汉字一个 token，再加一批 ASCII 的 BPE。gpt2-chinese 和「单字 + ASCII BPE」词表的 llama 小模型属于这一类。每按一个键需要的计算最少，速度和准确率最好。
- **模式 B：整句重排（通用）**。`qwen2` / `qwen3` / `qwen35`，以及 Llama-3.2、MiniCPM 这类通用 BPE 词表的模型。词表里的 token 不和汉字一一对应，Nova 用整句重排的方式打分。不必改词表，拿来就能用。

## 怎么选

- **想要最好的输入速度和准确率**：走模式 A。选一个字对齐词表的小模型（例如 `uer/gpt2-chinese-cluecorpussmall`），用你自己的语料微调。本仓库提供了起步脚本 [scripts/train_gpt2_lora.py](../scripts/train_gpt2_lora.py)。
- **想直接用现成的大模型，或不想动词表**：走模式 B。可以直接用原版，也可以用 LoRA 微调后的 Qwen3-0.6B、Qwen3.5-0.8B、Qwen2.5-0.5B、MiniCPM5-1B。

诚实的提醒：

- 模式 B 每按一个键都比模式 A 慢。
- `qwen35` 的混合结构是几种架构里最重的。
- 参数量越大越慢。小模型加量化通常更合适。
- 第三方模型插件**默认关闭**，用户导入后需要确认来源，再手动开启。

## 步骤一：微调（可选）

模式 A 的起步命令：

```bash
pip install torch transformers peft datasets accelerate
python3 scripts/train_gpt2_lora.py \
  --corpus my_corpus.txt \
  --output-dir out/gpt2-chinese-ime \
  --epochs 3 --lr 2e-4 --rank 16
```

语料是 UTF-8 纯文本，每行一句或一段。脚本会合并 LoRA 并在 `out/gpt2-chinese-ime/merged/` 保存完整的 Hugging Face 模型目录，可以直接转换。

模式 B 的模型可以用 `peft` 或你习惯的训练框架做 LoRA，最后同样合并成完整的 HF 目录。

请只用你有权使用的语料，并遵守基础模型的许可证。

## 步骤二：转成 GGUF 并量化

用 [llama.cpp](https://github.com/ggml-org/llama.cpp) 的转换脚本：

```bash
python3 convert_hf_to_gguf.py out/gpt2-chinese-ime/merged --outfile model-f16.gguf --outtype f16
llama-quantize model-f16.gguf model.gguf Q8_0      # 质量优先
llama-quantize model-f16.gguf model.gguf Q4_K_M    # 体积优先
```

Q8_0 更接近原始质量，Q4_K_M 体积更小、通常也更快。建议两种都试，用自己的语料比较效果。

## 步骤三：打包成 `.novaplugin`

文件夹名必须等于 `id`。结构：

```text
my-model/
  manifest.yaml
  README.md
  model.gguf          # 文件头前 4 字节必须是 ASCII GGUF，且非空
  tokenizer.json      # 架构需要时才有，并列入 files:
```

`manifest.yaml` 示例：

```yaml
id: my-model
type: model
name: 我的输入法语言模型
description: 用日常聊天语料微调的 gpt2-chinese 模型
version: 1.0.0
author: 你的名字
license: Apache-2.0
min_nova: 1.0.6
arch: gpt2            # gpt2 | llama | qwen2 | qwen3 | qwen35
tokenizer: tokenizer.json
context: 128
tau: 0.35
repick_tau: 0.8
files:
  README.md: <sha256>
  model.gguf: <sha256>
  tokenizer.json: <sha256>
```

完整字段、`eval:` 自报成绩的写法、校验命令和打包方式见 [plugin-guide.md](plugin-guide.md)。打包前先用本仓库自带的 `scripts/novaplugin.py` 回填哈希并校验打包：

```bash
python3 scripts/novaplugin.py seal my-model
python3 scripts/novaplugin.py pack my-model my-model.novaplugin
```

如需上架到 Nova 插件市场，推荐将 `my-model.novaplugin` 上传至 GitHub Release，并通过本仓库根目录 `external.json` 提交下载链接、文件字节数与 SHA-256，运行 `python3 scripts/build_registry.py` 刷新 `registry.json`。

## 常见问题

- **校验提示 `arch` 不对**：只能写 `gpt2`、`llama`、`qwen2`、`qwen3`、`qwen35` 之一。
- **转换失败**：先确认 llama.cpp 是最新版，并且支持该模型结构。
- **输入变卡**：换更小的模型，或换更低位的量化。模式 B 的模型尤其如此。
