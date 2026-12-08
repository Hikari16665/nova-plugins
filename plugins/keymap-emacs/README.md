# Emacs 编辑键位（`keymap-emacs`）

手不离主键盘区完成光标移动、删改字母和词块跳转，适合习惯 Emacs 或 macOS 文本框键位的用户。所有键只在输入中生效，没在打字时原样交给应用。

## Ctrl：按字母操作

| 快捷键 | 动作 | 说明 |
|---|---|---|
| `Ctrl + B` / `Ctrl + F` | `letter:-1` / `letter:1` | 光标左移 / 右移一个字母 |
| `Ctrl + A` / `Ctrl + E` | `home` / `end` | 光标到输入开头 / 末尾 |
| `Ctrl + P` / `Ctrl + N` | `cycle_alt:-1` / `cycle_alt:1` | 焦点词块换成上一个 / 下一个备选 |
| `Ctrl + H` / `Ctrl + D` | `backspace` / `delete_char` | 删光标前 / 后一个字母 |
| `Ctrl + K` | `kill_line` | 删掉光标到末尾的字母 |
| `Ctrl + T` | `transpose` | 交换光标两侧的字母，专治两个键打反；光标在末尾时交换最后两个 |
| `Ctrl + G` | `cancel` | 清空输入 |

## Alt（macOS 为 Option）：按词块操作

| 快捷键 | 动作 | 说明 |
|---|---|---|
| `Alt + F` / `Alt + B` | `focus:1` / `focus:-1` | 跳到下一个 / 上一个词块 |
| `Alt + D` | `kill_block:1` | 删掉光标后那个词块的字母 |
| `Alt + Backspace` | `kill_block:-1` | 删掉光标前那个词块的字母 |

## 说明

- 形码方案（五笔等）没有拼音光标和词块，`Ctrl + K`、`Ctrl + T`、`Alt + D`、`Alt + Backspace` 在形码下不做事。
- Windows 上部分应用会把 `Alt + 字母` 当成菜单快捷键；在这类应用里如果 Alt 组不生效，可以用默认的 `Tab` / `Shift + Tab` 跳词块。

## 启用方式

在 Nova「插件」窗口安装并开启「Emacs 编辑键位」即可热加载生效；关闭或卸载后恢复默认键位。
