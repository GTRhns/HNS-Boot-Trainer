# HNS 人机训练 / HNS Boot Trainer

**版本：0.1 Beta**

CS 1.6 / AMX Mod X 的 HNS 双人、三人、四人训练陪练插件。通过菜单或命令放置 AI 陪练，支持普通跳、顶墙跳、DuckBug、顶头跳和叠人接力训练。

> 本开源包基于用户提供的 BOOT HNS 2.6 源码整理，仅将插件版本标识改为 `0.1 Beta`；未包含后续服务器定制（训练模式门禁、存点恢复、乱生修复等）改动。

## 功能

- 一键生成双人 / 三人 / 四人叠人陪练队形。
- 放置页支持记录脚下点、记录点生成、准星生成、检测边缘、更新朝向。
- 支持普通跳、顶墙跳、DuckBug（实验）、顶头跳（薄板辅助，实验）。
- 支持叠人接力、二次起跳、跟随玩家跳跃、HUD 详细显示。
- 可调起跳距离、助跑速度、延迟、复位时间、队形间距、层间等待等。

## 安装

1. 服务器需要 AMX Mod X 1.10，并启用 `cstrike`、`fakemeta`、`hamsandwich` 模块。
2. 将包内 `addons` 目录合并到服务器的 `cstrike` 目录，覆盖同名文件。
3. 包内 `addons/amxmodx/configs/plugins-boot.ini` 已写入 `boot.amxx`，不要同时在 `plugins.ini` 重复启用。
4. 换图或重新开服后，在服务器控制台执行 `amxx plugins`，确认 `HNS Boot Trainer 0.1 Beta` 状态为 `running`。
5. 中文菜单需要客户端支持中文字体。可选绑定：`bind "v" "boot"`。

## 命令

| 命令 | 说明 |
| --- | --- |
| `boot` / `/boot` / `/boot`（聊天） | 打开 BOOT 训练菜单 |
| `boot_group` | 按当前队形一键放置整组陪练 |
| `boot_jump` | 启动当前配置的跳跃训练 |
| `boot_reset` | 复位陪练到记录点 |
| `boot_del` | 删除自己的陪练 |

菜单默认操作：主菜单 `1` 放置陪练、`2` 开始训练、`3` 全员复位、`4` 训练设置、`5` 陪练管理。放置页 `1` 记录脚下、`3` 记录点生成、`4` 准星生成；数字键选择，`0` 关闭。

## CVar

| CVar | 默认 | 说明 |
| --- | --- | --- |
| `boot_limit` | `4` | 全服 BOOT 陪练总数上限（其他玩家的陪练也占名额） |
| `boot_admin` | `0` | `1` 时仅管理员（ADMIN_KICK）可使用 |

距离、速度、延迟、复位等待、队形间距、叠人接力等待等参数在游戏内菜单中调整，调整后按页面提示返回/保存。

## 编译

使用 AMX Mod X 1.10 编译器（`amxxpc.exe` / `amxxpc`）：

```bash
amxxpc boot.sma -i addons/amxmodx/scripting/include -o boot.amxx
```

编译结果应为 0 error。将生成的 `boot.amxx` 放到 `addons/amxmodx/plugins/`，源码放到 `addons/amxmodx/scripting/`。

## 文件结构

```text
addons/amxmodx/
├── configs/plugins-boot.ini
├── plugins/boot.amxx
└── scripting/boot.sma
README.md
安装与训练指南.txt
LICENSE
```

## 许可

GPL-3.0（详见 `LICENSE`）。

## 致谢

原始插件：HNS Boot Trainer（作者 Boot Training）；本包为 0.1 Beta 开源整理版。
