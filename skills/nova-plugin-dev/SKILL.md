---
name: nova-plugin-dev
description: Develop, validate, benchmark, install, and roll back Nova 星语输入法 (v1.0.5.5+) plugins using nova_plugin_cli.py and Nova's data-first + sandboxed-hook architecture.
---

# Nova Plugin Development Skill

Use this skill when creating, modifying, debugging, or installing plugins for Nova 星语输入法 (`v1.0.5.5+`).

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
- Dynamic key handling, candidate generation, filtering, or commit side-effects → `hook` (`hook.lua`)

### 3. Author `manifest.yaml` + Payload in a Clean Directory
- Directory name **must match** `id` (`^[a-z0-9_-]{1,64}$`, `quanpin` is reserved).
- `manifest.yaml` uses Nova's strict YAML subset:
  - Top-level `key: value`, flow lists `[a, b]`, flow maps `{a: b}`, or 2-space indented child maps/lists.
  - **No tabs** for indentation.
  - Required keys: `id`, `type`, `name`, `version`, `author`, `license`, `files`.
  - Optional keys: `homepage`, `source`, `min_nova`.
- Non-hook plugins **cannot** contain `.lua`, `.py`, `.sh`, or any executable/script extensions.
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
3. **Instruction Circuit Breaker**:
   - Each hook invocation is capped at **25,000 Lua instructions**; exceeding it or throwing an error disables the hook.
4. **Fast-Path Non-Matching Inputs**:
   - In `on_key`, `on_translate`, `on_filter`, and `on_commit`, return `nil` immediately when the input/key does not match your trigger so typing latency stays well under 5 ms.
5. **No Extra Scripts**:
   - Only `hook.lua` is allowed as a `.lua` file; helper modules cannot be `require`d. Keep all hook logic self-contained in `hook.lua`.
