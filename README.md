# nova-plugins

Nova 星语输入法（`v1.0.5.5+`）官方与社区插件仓库，包含插件示例、开发指南与面向 AI Agent 的插件开发 Skill。

## 快速安装

### 方式一：图形界面导入（`.novaplugin`）

1. 下载或打包生成 `.novaplugin` 文件（本质为 zip 压缩包，`manifest.yaml` 位于根目录）。
2. 双击 `.novaplugin` 文件，或在 Nova 设置的「插件」页点击「导入插件…」，校验通过后自动启用并热加载。

### 方式二：CLI 安装与热加载（开发者 / Agent）

使用 `nova-macos/scripts/nova_plugin_cli.py` 完成校验、安装与启用：

```bash
# 校验插件并自动回填 files: 的 SHA-256
python3 /path/to/nova-macos/scripts/nova_plugin_cli.py validate --fix-hashes ./examples/demo-phrase

# 安装到 ~/Library/NovaSquirrel/plugins/<id>/ 并写入启用开关
python3 /path/to/nova-macos/scripts/nova_plugin_cli.py install --enable ./examples/demo-phrase

# 如需回滚或禁用
python3 /path/to/nova-macos/scripts/nova_plugin_cli.py rollback demo-phrase
```

## 目录结构

```text
nova-plugins/
├── README.md
├── docs/
│   └── plugin-guide.md          # 深入浅出插件开发指南（8 种插件类型、沙盒与本地开发闭环）
├── skills/
│   └── nova-plugin-dev/
│       └── SKILL.md             # 面向 AI Agent 的插件开发 Skill
├── examples/
│   ├── demo-phrase/             # 短语插件示例（type: phrase）
│   ├── demo-dict/               # 词库插件示例（type: dict）
│   ├── demo-theme/              # 主题插件示例（type: theme）
│   ├── demo-keymap/             # 键位映射插件示例（type: keymap）
│   ├── demo-hook/               # Lua 钩子最小示例（type: hook）
│   ├── game-banter/             # 游戏快捷对线 / 一键直发与语录记忆（Plugin API v2）
│   └── shuangpin-pro/           # 双拼简拼·邻键/顺序纠错·缩写记忆·停顿刷新（Plugin API v2）
└── .github/
    └── workflows/
        └── validate.yml         # CI 自动校验示例与插件目录
```

## 支持的插件类型（`v1.0.5.5+`）

| 类型 | 必须文件 | 用途 |
|---|---|---|
| `shuangpin` | `keys.tsv` | 双拼方案（两键 → 音节） |
| `aux` | `aux.tsv` | 辅助码表（字 → 双字母辅助码） |
| `table` | `table.tsv` | 形码方案（编码 → 字词） |
| `dict` | `words.tsv` | 自定义词库（词 + 拼音 + 可选权重） |
| `phrase` | `phrases.tsv` | 快捷短语（短语 + 小写 ASCII 编码） |
| `theme` | `theme.yaml` | 外观与配色主题 |
| `keymap` | `keys.yaml` | 快捷键与键位映射 |
| `hook` | `hook.lua` | 受沙盒隔离与指令数限制的 Lua 钩子 |

详细格式、沙盒规则与开发流程请阅读 [docs/plugin-guide.md](docs/plugin-guide.md)。
