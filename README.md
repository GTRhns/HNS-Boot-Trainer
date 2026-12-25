# HNS 人机训练 / HNS Boot Trainer

<p align="center">
  <img src="https://img.shields.io/badge/Version-0.1%20Beta-blue?style=for-the-badge" alt="Version 0.1 Beta">
  <img src="https://img.shields.io/badge/AMXX-1.10-blue?style=for-the-badge" alt="AMX Mod X 1.10">
  <img src="https://img.shields.io/badge/CS%201.6-ReHLDS-orange?style=for-the-badge" alt="CS 1.6 / ReHLDS">
  <img src="https://img.shields.io/badge/License-GPL--3.0-green?style=for-the-badge" alt="License GPL-3.0">
  <img src="https://img.shields.io/badge/Platform-Windows-lightgrey?style=for-the-badge" alt="Platform Windows">
</p>
<p align="center">
  <img src="https://img.shields.io/github/stars/GTRhns/HNS-Boot-Trainer?style=flat-square" alt="GitHub Stars">
  <img src="https://img.shields.io/github/forks/GTRhns/HNS-Boot-Trainer?style=flat-square" alt="GitHub Forks">
  <img src="https://img.shields.io/github/issues/GTRhns/HNS-Boot-Trainer?style=flat-square" alt="GitHub Issues">
</p>

<p align="center">
  <img src="assets/preview.jpg" alt="HNS Boot Trainer 预览图" width="100%">
</p>

**版本 / Version：0.1 Beta**

**作者 / Author：LINNA**

CS 1.6 / AMX Mod X 的 HNS（Hide & Seek）双人、三人、四人训练陪练插件。通过游戏内菜单或命令放置 AI 陪练，进行普通跳、顶墙跳、DuckBug、顶头跳和叠人接力训练。

本开源包基于用户提供的 **BOOT HNS 2.6 源码**整理，仅将插件版本标识改为 `0.1 Beta`；不包含后续服务器定制（训练模式门禁、存点恢复、乱生修复等）改动。使用前请先阅读下方“已知限制”。

> HNS Boot Trainer for Counter-Strike 1.6 / AMX Mod X — a training partner bot plugin for 2-player, 3-player and 4-player HNS boost training. This 0.1 Beta package is based on the original BOOT HNS 2.6 source with only the version string changed.

## 功能 / Features

- 一键生成双人、三人、四人叠人陪练队形。
- 放置页支持记录脚下点、记录点生成、准星生成、检测边缘、更新朝向。
- 支持普通跳、顶墙跳、DuckBug（实验）、顶头跳（薄板辅助，实验）。
- 支持叠人接力、二次起跳、跟随玩家跳跃、HUD 详细显示。
- 可调起跳距离、助跑速度、启动延迟、复位等待、队形间距、层间等待等。
- 中文菜单；HUD 与部分聊天提示使用英文。

## 依赖 / Requirements

- Counter-Strike 1.6 服务器（HLDS / ReHLDS）。
- **AMX Mod X 1.10**。
- 启用 AMXX 模块：`cstrike`、`fakemeta`、`hamsandwich`。
- 客户端需支持中文字体才能正常显示中文菜单。

## 安装步骤 / Installation

### 方式 A：使用 `plugins-boot.ini`（推荐，包内已配置）

1. 备份服务器现有 `addons/amxmodx/` 相关文件。
2. 将本包 `addons` 目录合并到服务器 `cstrike` 目录（覆盖同名 `boot.sma` / `boot.amxx`）。
3. 包内 `addons/amxmodx/configs/plugins-boot.ini` 内容为：

   ```ini
   boot.amxx
   ```

4. **不要**再在 `configs/plugins.ini` 或 `plugins/plugins.ini` 重复写 `boot.amxx`，避免重复加载。
5. 换图或重启服务器后，在服务器控制台执行：

   ```text
   amxx plugins
   ```

   确认列表中存在 `HNS Boot Trainer 0.1 Beta`，状态为 `running`。

### 方式 B：使用 `plugins.ini`

如果服务器 AMXX 不会自动加载 `plugins-boot.ini`，可改用传统方式：

1. 将 `boot.amxx` 放到 `addons/amxmodx/plugins/`，将 `boot.sma` 放到 `addons/amxmodx/scripting/`。
2. 在 `addons/amxmodx/configs/plugins.ini`（或旧版 `addons/amxmodx/plugins/plugins.ini`）中添加一行：

   ```ini
   boot.amxx
   ```

3. 只保留一处加载配置，不要和 `plugins-boot.ini` 同时启用。
4. 换图或重启后执行 `amxx plugins` 检查 `running`。

## 使用流程 / Usage

### 打开菜单

- 控制台输入 `boot`，或聊天输入 `/boot`（也支持 `say /boot`、`say_team /boot`、`say boot`）。
- 可选：控制台执行 `bind "v" "boot"`，按 V 打开菜单。

### 主菜单

- `1` 放置陪练：进入放置页。
  - `1` 记录脚下：站在平坦地面记录当前陪练的起点。
  - `3` 记录点生成：按刚才记录的点生成全部陪练（多人时为叠人或队形）。
  - `4` 准星生成：瞄准平坦地面生成陪练。
  - `5` 更新朝向：更新当前陪练朝向。
  - `6` 检测边缘：显示当前陪练到边缘的距离（`-1` 表示未找到）。
  - `7` 放置方式：切换垂直叠人、横排独立、前后独立、单独调整。
- `2` 开始训练：等同 `boot_jump` / Ready 后双击 E。
- `3` 全员复位：等同 `boot_reset`。
- `4` 训练设置：训练人数、跳跃动作、计时、HUD、DuckBug 提示等。
- `5` 陪练管理：跟随皮肤、刷新皮肤、清零统计、恢复默认参数、移除单个/全部陪练。

### 标准训练流程

1. 主菜单 `4 → 1` 选择训练人数（双人/三人/四人）。
2. 按 `1` 放置陪练，按 `1` 记录脚下，走开后按 `3` 从记录点生成（或按 `4` 准星生成）。
3. 等 HUD 显示所有陪练 `Ready`。
4. **双击 E**（0.4 秒内按 E、松开、再按 E）开始当前跳跃训练，或输入 `boot_jump`。
5. 普通跳/顶墙跳/DuckBug/顶头跳按其动作规则执行；叠人接力按设定顺序和层间等待执行。
6. 训练结束后按设定复位等待回到起点；也可输入 `boot_reset` 手动复位。

### 跳跃类型与参数说明

- **正常跳**：陪练助跑并在距边缘目标距离（默认 20 u）附近起跳；需要一段直跑道。
- **顶墙跳**：陪练放在墙边，原地只跳一次。
- **DuckBug（实验）**：陪练跑跳、空中蹲下、探测斜坡并尝试松蹲；需要前方有真实斜坡路径。
- **顶头跳（薄板辅助，实验）**：玩家站在陪练头上，面向薄板下方，陪练起跳时检查薄板并通过传送辅助上板；仅建议训练服使用。
- 距离、速度、启动延迟、复位等待、层间等待、二次起跳等待等可在菜单内的数值页用 `1` 减少、`2` 增加、`3` 恢复默认、`4` 切换微调/粗调。

## 命令 / Commands

| 命令 | 说明 |
| --- | --- |
| `boot` | 打开 BOOT 训练菜单 |
| `/boot`（聊天） | 打开 BOOT 训练菜单 |
| `boot_group` | 按当前队形一键放置/生成整组陪练，需要瞄准地面 |
| `boot_jump` | 启动当前配置的跳跃训练（等同双击 E） |
| `boot_reset` | 将所有陪练复位到记录起点 |
| `boot_del` | 删除当前玩家的全部 BOOT 陪练 |

## CVar 配置 / CVars

| CVar | 默认值 | 说明 |
| --- | --- | --- |
| `boot_limit` | `4` | 全服 BOOT 陪练总数上限；其他玩家的陪练也占名额 |
| `boot_admin` | `0` | `1` 时只有拥有 `ADMIN_KICK` 权限的管理员可以使用 BOOT 命令和菜单 |

距离、速度、延迟、复位等待、队形间距、叠人接力等待等参数在游戏内菜单中保存/调整；当前版本没有为每一项单独注册 cvar。

## 编译 / Build

使用 AMX Mod X 1.10 编译器（Windows 的 `amxxpc.exe` 或 Linux 的 `amxxpc`）：

```bash
amxxpc boot.sma -i addons/amxmodx/scripting/include -o boot.amxx
```

- 编译结果应为 **0 error**。
- 将生成的 `boot.amxx` 放到 `addons/amxmodx/plugins/`。
- 将 `boot.sma` 放到 `addons/amxmodx/scripting/`。
- 确保编译器的 `include` 目录包含 AMXX 1.10 标准头文件（`amxmodx`、`fakemeta`、`cstrike`、`hamsandwich`、`amxmisc` 等）。

## 文件结构 / Files

```text
addons/amxmodx/
├── configs/plugins-boot.ini       # 可选加载配置，内容：boot.amxx
├── plugins/boot.amxx              # 编译好的插件
└── scripting/boot.sma             # 插件源码
README.md                          # 本文件
安装与训练指南.txt                  # 原版安装与训练说明
LICENSE                            # GPL-3.0
```

## 已知限制 / Known Limitations

- 本包是 **0.1 Beta**，由 **BOOT HNS 2.6 原始源码**仅修改版本号得到；不包含任何 2.7/2.8 服务器定制改动。
- **没有训练模式限制**：本版本 `boot` / `/boot` 菜单和陪练生成不会检查服务器模式；请只在专门训练服或训练时段启用，避免公共/比赛模式误用。
- 叠人接力、DuckBug、顶头跳为实验/辅助功能，效果依赖地图、帧率、碰撞和服务端配置；建议先在测试服验证。
- 服务器需要足够的空闲玩家槽位；`boot_limit` 是**全服总数**，其他玩家陪练也会占用名额。
- 中文菜单依赖客户端中文字体；HUD 和部分提示为英文。
- 若玩家/墙体/天花板挡住生成点，插件可能拒绝生成或提示清理起点；请先确保起点区域净空。
- 不要把旧版和其他版本同时启用；不要同时通过 `plugins-boot.ini` 和 `plugins.ini` 重复加载。

## 许可 / License

本项目以 **GNU General Public License v3.0 (GPL-3.0)** 开源，详见 `LICENSE`。

## 致谢 / Credits

- 原始插件：HNS Boot Trainer（作者 LINNA）。
- 本包：0.1 Beta 开源整理版（作者 LINNA；原 2.6 源码仅更新版本标识与作者字段）。
