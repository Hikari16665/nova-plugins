# 深入浅出 Nova 插件开发指南

本文面向插件作者与 AI Agent，介绍 Nova 星语输入法（`v1.0.5.5+`）的插件设计哲学、8 种插件类型的选型与最小示例、`hook.lua` 沙盒模型，以及本地开发与打包闭环。

---

## 一、核心设计哲学

Nova 的插件系统遵循三条核心原则：

1. **数据优先（Data-First）**：除 `hook` 外的 7 种插件都是**纯数据**（TSV 码表或 YAML 配置）。非 `hook` 插件目录中禁止出现 `.lua`、`.py`、`.sh` 或任何可执行文件，导入时直接拒绝。
2. **受限沙盒（Sandboxed Hooks）**：需要动态逻辑时才使用 `hook` 插件。`hook.lua` 运行在 `nova_hooks.lua` 提供的严格沙盒中，无 OS / IO 访问权限，且每次调用受 **25,000 条指令上限**保护。
3. **热加载与零重部署（`nova_plugins_gen` Hot Reload, Zero Redeploy）**：导入、删除或开关插件时，Nova 会递增会话属性 `nova_plugins_gen`。Lua 引擎检测到代次变化后自动重载，无需重启系统或重新部署方案。

此外，插件目录采用跨平台统一格式（macOS 与 Windows 通用），并通过 `manifest.yaml` 中的 `files:` SHA-256 摘要校验确保文件完整性。

---

## 二、选型速查：什么时候用哪种插件？

优先选择**语义最窄、纯数据**的插件类型，只有静态数据无法表达时才使用 `hook`：

| 插件类型 | 心智模型 | 必须文件 | 适用场景 |
|---|---|---|---|
| `phrase` | 编码 → 固定短语 | `phrases.tsv` | 邮箱、签名、常用代码块、快捷模板 |
| `dict` | 词 + 拼音 → 词库条目 | `words.tsv` | 专业术语、人名地名、网络流行词 |
| `theme` | 外观与配色声明 | `theme.yaml` | 浅色/深色主题、候选窗配色定制 |
| `keymap` | 快捷键覆盖 | `keys.yaml` | 选重键、翻页键、辅助修饰键行为 |
| `shuangpin` | 两键 → 音节映射表 | `keys.tsv` | 自定义双拼方案（如小鹤、微软、搜狗风格） |
| `aux` | 单字 → 双字母辅助码 | `aux.tsv` | 形码辅助筛字（全拼与双拼均可使用） |
| `table` | 编码 → 字词（形码） | `table.tsv` | 五笔、仓颉等纯形码输入方案 |
| `hook` | 沙盒化 Lua 回调 | `hook.lua` | 动态计算、实时时间/UUID、候选词改写、上屏联动 |

---

## 三、`manifest.yaml` 规范

每个插件目录下必须有 `manifest.yaml`，且**目录名必须与 `id` 一致**。

> 注意：`manifest.yaml` 使用 Nova 的轻量 YAML 子集（Swift / Python / Lua 共用同一手写解析器）：
> - 顶层 `key: value`，支持行内列表 `[a, b]` 与行内映射 `{a: b}`
> - 子层缩进**严格使用 2 个空格**（禁止使用 Tab）
> - `#` 开头或空格后的 `#` 为注释

**必填字段**：`id`、`type`、`name`、`version`、`author`、`license`、`files`。  
**常用可选字段**：`homepage`、`source`、`min_nova`（例如 `1.0.5.5`）。  
**约束**：`id` 须满足 `^[a-z0-9_-]{1,64}$`，且 `quanpin` 为 Nova 保留字，不可用作插件 `id`。

---

## 四、8 种插件类型详解与最小示例

### 1. `phrase`（快捷短语）

- **心智模型**：输入特定小写 ASCII 编码，直接展开为固定短语。
- **必须文件**：`phrases.tsv`（UTF-8，每行 `<短语>\t<小写 ASCII 编码>`，`#` 开头与空行忽略）。

```yaml
# manifest.yaml
id: demo-phrase
type: phrase
name: 示例快捷短语
version: 1.0.0
author: Nova Community
license: MIT
min_nova: 1.0.5.5
files:
  phrases.tsv: <sha256>
```

```tsv
# phrases.tsv
你好，欢迎使用 Nova 星语输入法！	nhnova
hello@example.com	myemail
```

### 2. `dict`（自定义词库）

- **心智模型**：向拼音词库补充词条，字数必须与空格分隔的音节数一致。
- **必须文件**：`words.tsv`（UTF-8，每行 `<词>\t<空格分隔小写拼音>[\t<非负整数权重>]`）。

```yaml
# manifest.yaml
id: demo-dict
type: dict
name: 示例词库
version: 1.0.0
author: Nova Community
license: MIT
min_nova: 1.0.5.5
files:
  words.tsv: <sha256>
```

```tsv
# words.tsv
星语输入法	xing yu shu ru fa	1000
热重载	re chong zai	800
```

### 3. `theme`（外观主题）

- **心智模型**：声明候选窗外观与配色，必须包含 `name:` 字段。
- **必须文件**：`theme.yaml`（非空 UTF-8 YAML，且含 `name:`）。
- **可选 manifest 字段**：`appearance`、`colors`。

```yaml
# manifest.yaml
id: demo-theme
type: theme
name: 示例主题
version: 1.0.0
author: Nova Community
license: MIT
min_nova: 1.0.5.5
files:
  theme.yaml: <sha256>
```

```yaml
# theme.yaml
name: 晴空蓝
appearance: light
colors:
  background: "#F8FAFC"
  text: "#0F172A"
  highlight: "#2563EB"
```

### 4. `keymap`（键位映射）

- **心智模型**：声明快捷键或修饰键映射，用于定制交互按键。
- **必须文件**：`keys.yaml`（非空 UTF-8 YAML）。
- **可选 manifest 字段**：`bindings`。
- **支持的 `bindings` 动作**（格式 `<按键>: <动作>[:<方向>]`）：
  - `letter`（`±1`，逐字母移动光标）、`syllable`（`±1`，按音节移动光标）、`focus`（`±1`，切换焦点词块）、`resize`（`±1`，伸缩焦点词块）
  - `toggle_ascii`（中/英文切换）、`toggle_punct`（中/英文标点切换）、`toggle_full_shape`（全/半角切换）
  - `page`（`-1` 上一页 / `1` 下一页）、`select_char`（以词定字：`-1` 首字 / `1` 末字）

```yaml
# manifest.yaml
id: demo-keymap
type: keymap
name: 示例键位映射
version: 1.0.0
author: Nova Community
license: MIT
min_nova: 1.0.5.5
files:
  keys.yaml: <sha256>
```

```yaml
# keys.yaml
focus: alt
bindings:
  ctrl+space: toggle_ascii
  ctrl+.: toggle_punct
  shift+space: toggle_full_shape
  minus: page:-1
  equal: page:1
  bracketleft: select_char:-1
  bracketright: select_char:1
```

### 5. `shuangpin`（双拼方案）

- **心智模型**：Nova 内部统一使用自然码编码；双拼插件就是一张「两个键 → 全拼单音节」的映射表。
- **必须文件**：`keys.tsv`（每行 `<两个键>\t<音节>`，键为 `a–z` 或 `;`，首键不能为 `;`；`ü` 写成 `v`；需覆盖全部音节）。
- **可选 manifest 字段**：`semicolon`（用到 `;` 键时须设为 `true`）、`keymap`、`unreachable`。

```yaml
# manifest.yaml
id: my-shuangpin
type: shuangpin
name: 自定义双拼
version: 1.0.0
author: Nova Community
license: MIT
min_nova: 1.0.5.5
semicolon: false
files:
  keys.tsv: <sha256>
```

```tsv
# keys.tsv（节选）
aa	a
ac	ao
uk	shuai
```

### 6. `aux`（辅助码表）

- **心智模型**：为每个汉字提供 1–2 位小写字母辅助码（Nova 中形码筛字为两个小写字母），用于重码筛选。
- **必须文件**：`aux.tsv`（每行 `<单字>\t<双字母辅助码>[,<双字母辅助码>…]`）。导入校验要求覆盖常用词库 99% 以上出现次数。

```yaml
# manifest.yaml
id: aux-custom
type: aux
name: 示例辅助码
version: 1.0.0
author: Nova Community
license: MIT
min_nova: 1.0.5.5
files:
  aux.tsv: <sha256>
```

```tsv
# aux.tsv（节选）
你	re
好	nz,nv
```

### 7. `table`（形码方案）

- **心智模型**：纯形码映射表（如五笔、仓颉等），直接将编码映射为字词。
- **必须文件**：`table.tsv`（每行 `<编码>\t<字词>`，正式方案需至少 100 条词条）。
- **可选 manifest 字段**：`max_code_len`（1–6）、`alphabet`（默认 `a–y`）、`delimiter`（默认 `;`）。

```yaml
# manifest.yaml
id: my-table
type: table
name: 示例形码
version: 1.0.0
author: Nova Community
license: MIT
min_nova: 1.0.5.5
max_code_len: 4
alphabet: abcdefghijklmnopqrstuvwxy
delimiter: ;
files:
  table.tsv: <sha256>
```

```tsv
# table.tsv（节选）
a	工
aa	式
```

### 8. `hook`（Lua 钩子）

- **心智模型**：当静态码表无法满足需求（如动态生成文本、按上下文过滤候选词、监听上屏）时，通过 `hook.lua` 接入沙盒化回调。
- **必须文件**：`hook.lua`（UTF-8 Lua 文件，返回一个包含可选回调的表）。
- **可选 manifest 字段**：`hook_point`、`priority`。

---

## 五、`hook.lua` 沙盒模型与安全边界

`hook.lua` 在 `nova_hooks.lua` 构建的独立沙盒环境中执行：

### 1. 支持的四个回调

`hook.lua` 应返回一个 table，按需实现以下任意回调：

- `on_key(key, ctx)`：按键事件到达时触发。返回 `true` 表示消费该按键（`kAccepted`），返回 `nil` 或 `false` 表示放行（`kNoop`）。
- `on_translate(input, seg, ctx)`：编码翻译阶段触发。可返回候选词列表（支持字符串或 `{ text = "...", comment = "..." }` 表），未匹配时请直接返回 `nil`。
- `on_filter(candidates, ctx)`：候选词过滤阶段触发。接收候选列表并返回处理后的列表。
- `on_commit(text, ctx)`：用户上屏文本时触发，用于记录状态或联动属性。

### 2. 沙盒提供的只读 `nova` API

- `nova.id`：当前插件的 `id` 字符串。
- `nova.dir`：当前插件所在目录路径。
- `nova.read_file(relpath)`：读取插件目录内的打包数据文件。路径穿越（如 `../`）、绝对路径与符号链接均会被拒绝。

### 3. 禁用全局符号与熔断机制

- **静态扫描拒绝**：导入与校验时若在注释与字符串之外检测到 `os.`、`io.`、`package.`、`debug.`、`require(`、`dofile(`、`loadfile(`，直接拒绝导入。
- **运行时隔离**：`_G` 以及上述危险全局符号在沙盒中均为 `nil`，仅保留安全标准库子集（如 `string`、`table`、`math`、`utf8`、`pairs`、`ipairs`、`tostring`、`tonumber`、`pcall` 等）。
- **25,000 指令熔断器**：每次回调执行均受 25,000 条 Lua 指令上限保护。死循环、超时或抛出未捕获错误会立即触发熔断并禁用该钩子，避免卡死输入法。
- **性能原则**：对不匹配的输入务必在函数入口第一时间 `return nil`（fast-path），确保单次调用远低于 `5 ms` 预算。

---

## 六、本地开发与打包闭环

日常开发推荐使用 `nova_plugin_cli.py` 完成「查规范 → 编写 → 校验与回填哈希 → 压测 → 安装热加载 → 回滚」闭环：

```bash
CLI=/path/to/nova-macos/scripts/nova_plugin_cli.py

# 1. 查看最新 schema 与约束
python3 "$CLI" schema

# 2. 编辑 manifest.yaml 与数据/钩子文件后，校验并自动更新 files: SHA-256
python3 "$CLI" validate --fix-hashes ./examples/demo-hook

# 3. 对 hook 插件进行沙盒基准测试（要求 avg_ms < 5.0）
python3 "$CLI" bench ./examples/demo-hook

# 4. 安装到 ~/Library/NovaSquirrel/plugins/<id>/ 并启用（触发热加载）
python3 "$CLI" install --enable ./examples/demo-hook

# 5. 如需回滚（删除目录并清理 defaults 开关，或加 --disable-only 仅禁用）
python3 "$CLI" rollback demo-hook
```

### 打包为 `.novaplugin`

`.novaplugin` 本质是一个标准 zip 文件，`manifest.yaml` 位于压缩包根目录。可使用 `novaplugin.py pack` 打包：

```bash
python3 /path/to/nova-macos/scripts/novaplugin.py pack ./examples/demo-phrase demo-phrase.novaplugin
```

或进入插件目录手动打包（注意排除 `.DS_Store` 等无关文件）：

```bash
cd examples/demo-phrase && zip -r ../../demo-phrase.novaplugin . -x "*.DS_Store"
```
