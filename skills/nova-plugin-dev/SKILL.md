---
name: nova-plugin-dev
description: Develop, validate, benchmark, install, and roll back Nova 星语输入法 (v1.0.6+) plugins using nova_plugin_cli.py and Nova's data-first + sandboxed-hook architecture.
---

# Nova Plugin Development Skill

Use this skill when creating, modifying, debugging, or installing plugins for Nova 星语输入法 (`v1.0.6+`).

## Core Workflow (Agent Harness)

Always follow these 5 steps in order:

### 1. Inspect the Schema First
Run `schema` to confirm the exact supported plugin types, required manifest fields, reserved IDs, and banned Lua APIs:
```bash
python3 /Users/chenyibin/Documents/prj/nova-ime/nova-macos/scripts/nova_plugin_cli.py schema
```

### 2. Pick the Narrowest Plugin Type
Prefer pure data plugins over `hook` whenever possible:
- Static text expansion by code → `phrase` (`phrases.tsv`)
- Custom words with pinyin & frequency → `dict` (`words.tsv`)
- UI colors / appearance → `theme` (`theme.yaml`)
- Keybinding / shortcut overrides → `keymap` (`keys.yaml`, supports `letter`, `syllable`, `focus`, `resize`, `toggle_ascii`, `toggle_punct`, `toggle_full_shape`, `page`, `select_char`)
- Double-pinyin two-key table → `shuangpin` (`keys.tsv`)
- Auxiliary shape-code table → `aux` (`aux.tsv`)
- Pure shape-based input table → `table` (`table.tsv`)
- Fuzzy pinyin / spelling algebra rules for quanpin → `algebra` (`rules.tsv`: `<kind>\t<from>\t<to>[\t<cost>]`, `kind` in `initial | final | syllable`)
- Third-party local GGUF language model (`v1.0.6+`, default OFF) → `model` (`model.gguf` starting with ASCII `GGUF`; optional `arch` in `gpt2 | llama | qwen2 | qwen3 | qwen35` (Nova auto-picks the mode: Mode A char-aligned beam for gpt2-chinese / char + ASCII BPE llama vocabularies; Mode B whole-sentence rerank for general-BPE models such as Qwen2.5/Qwen3/Qwen3.5/MiniCPM/Llama-3.2), `tokenizer` filename listed in `files:`, positive integer `context`, `tau` and `repick_tau` strictly between `0` and `1`, and `eval:` map with `dataset`/`exact`/`strict`)
- Dynamic key handling, candidate generation, word-tree alternative injection, typo correction, persistent memory, or pause-triggered refresh → `hook` (`hook.lua`, Plugin API v2: `nova.settings`, `nova.storage`, `nova.lookup`, `nova.layout`, `nova.sp_to_zrm`, `nova.sp_initial`, `nova.tree`, `nova.commit_text`, `nova.request_idle`, `on_idle`)

### 3. Author `manifest.yaml`, `README.md`, and Payload in a Clean Directory
- Directory name **must match** `id` (`^[a-z0-9_-]{1,64}$`, `quanpin` is reserved).
- **Always write a clear `description` and `README.md`** when authoring any plugin:
  - Put a concise one-line `description` in `manifest.yaml` so users can immediately see what the plugin does in the Plugins Manager list.
  - Include a `README.md` (UTF-8, max 256 KB, listed in `files:` with its SHA-256 hash) explaining what the plugin provides, usage/trigger examples, configuration or model details, and caveats.
- `manifest.yaml` uses Nova's strict YAML subset:
  - Top-level `key: value`, flow lists `[a, b]`, flow maps `{a: b}`, or 2-space indented child maps/lists.
  - **No tabs** for indentation.
  - Required keys: `id`, `type`, `name`, `version`, `author`, `license`, `files`.
  - Common optional keys: `description`, `homepage`, `source`, `min_nova`, `settings` (2-space indented map of `{type: bool|slider|select, label: "...", default: ...}` rendered natively in macOS & Windows Plugin Manager).
- Non-hook plugins **cannot** contain `.lua`, `.py`, `.sh`, or any executable/script extensions.
- `.gguf` and `.json` files are **only** allowed in `type: model` plugins.
- No subdirectories or symlinks inside a plugin directory (only regular files).

### 4. Validate, Fix Hashes, and Benchmark
Run `validate --fix-hashes` to compute SHA-256 digests into `manifest.yaml` and check all rules:
```bash
python3 /Users/chenyibin/Documents/prj/nova-ime/nova-macos/scripts/nova_plugin_cli.py validate --fix-hashes <plugin_dir>
```
For `hook` plugins, also run `bench` and ensure `avg_ms < 5.0` (`BENCH_BUDGET_MS = 5.0`):
```bash
python3 /Users/chenyibin/Documents/prj/nova-ime/nova-macos/scripts/nova_plugin_cli.py bench <plugin_dir>
```

### 5. Install, Enable, and Roll Back Safely
Install to `~/Library/NovaSquirrel/plugins/<id>/` and enable in macOS `defaults`:
```bash
python3 /Users/chenyibin/Documents/prj/nova-ime/nova-macos/scripts/nova_plugin_cli.py install --enable <plugin_dir>
```
If anything misbehaves, roll back cleanly:
```bash
python3 /Users/chenyibin/Documents/prj/nova-ime/nova-macos/scripts/nova_plugin_cli.py rollback <id>
# Or disable without deleting files:
python3 /Users/chenyibin/Documents/prj/nova-ime/nova-macos/scripts/nova_plugin_cli.py rollback <id> --disable-only
```

## Hard Rules & Sandbox Gotchas (`hook.lua`)

1. **Banned Globals (Static Scan + Runtime Sandbox)**:
   - `os.`, `io.`, `package.`, `debug.`, `require(`, `dofile(`, `loadfile(` are statically rejected by `validate` and `novaplugin.py`.
   - `_G` is `nil` in the runtime sandbox (`nova_hooks.lua`).
2. **File Reading**:
   - Only read files bundled inside the plugin directory via `nova.read_file("relative_name")`.
   - Path traversal (`..`), absolute paths, and symlinks are blocked.
3. **Instruction Circuit Breaker & Plugin API v2**:
   - Each hook invocation is capped at **50,000 Lua instructions** (and 64 `nova.lookup` queries); exceeding it or throwing an error disables the hook.
   - Use `nova.storage` for per-plugin key-value persistence (up to 1,000 keys / 64 KB), `nova.settings` for user-configurable controls, `nova.tree.add_alts` to append word-block alternatives, `nova.commit_text` for one-key commits, and `nova.request_idle(ctx, ms)` + `on_idle(ctx)` to defer expensive candidate expansions until typing pauses.
4. **Fast-Path Non-Matching Inputs**:
   - In `on_key`, `on_translate`, `on_filter`, and `on_commit`, return `nil` immediately when the input/key does not match your trigger so typing latency stays well under 5 ms.
5. **No Extra Scripts**:
   - Only `hook.lua` is allowed as a `.lua` file; helper modules cannot be `require`d. Keep all hook logic self-contained in `hook.lua`.
