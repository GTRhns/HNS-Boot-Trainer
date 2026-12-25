# HNS 人机训练 / HNS Boot Trainer

<p align="center">
  <img src="https://img.shields.io/badge/Version-0.2%20Beta-blue?style=for-the-badge" alt="Version 0.2 Beta">
  <img src="https://img.shields.io/badge/Author-LINNA-purple?style=for-the-badge" alt="Author LINNA">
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

**版本 / Version：0.2 Beta**  
**作者 / Author：LINNA**

CS 1.6 / AMX Mod X 的 HNS（Hide & Seek）Boost 训练陪练插件。通过菜单或命令放置 AI 陪练，支持双人至多人叠人接力、头顶助跑、自定义叠层、普通跳、顶墙跳、DuckBug 和顶头跳训练。

> **训练模式限制**：本版本只允许在训练模式下打开 `/boot` 菜单、生成/操作/触发陪练。非训练模式（公共、死斗、比赛等）会拒绝操作并清理已有陪练。
>
> HNS Boot Trainer for Counter-Strike 1.6 / AMX Mod X. **Training mode only.** Works with HnsMatchSystem on main servers and with HNSM (`hnsm_in_training()`) on Minis via the `BOOT_HNSM` compile switch.

## 功能 / Features

- 最多 31 个真实陪练（受服务器槽位、地图高度、天花板、同队碰撞和性能限制）。
- 双人、三人、四人及更多人的叠人接力与头顶助跑训练。
- 6 种队形：垂直接力、横排独立、前后独立、单个放置、头顶助跑、自定义叠层。
- 每层独立角色：自动、接力跳、固定支撑、助跑跳。
- 支持普通跳、顶墙跳、DuckBug（实验）、顶头跳（薄板辅助，实验）；V2.7.1 取消必须有边缘强制，支持自动适应/固定助跑距离（0.0~512.0）/头顶助跑。
- 支持叠人接力、二次起跳、跟随玩家跳跃、HUD 详细/精简显示。
- 可调起跳距离、助跑速度、启动延迟、复位等待、层间等待、头顶偏移等。
- 模型修复：修复空模型索引、异常 `EF_NODRAW`/透明度/渲染模式，使用已预缓存默认模型兜底；不强制透墙发送。
- **训练模式门禁**：主服用 `hns_get_mode() == MODE_TRAINING`，HNSM Minis 用 `hnsm_in_training()`；非训练模式拦截 `/boot`、菜单、命令、生成、放置、输入和 frame 移动，并自动清理已有陪练。

## 依赖 / Requirements

- Counter-Strike 1.6 服务器（HLDS / ReHLDS）。
- **AMX Mod X 1.10**。
- AMXX 模块：`cstrike`、`fakemeta`、`hamsandwich`。
- 主服（HnsMatchSystem）：需要 `hns_matchsystem.inc` 与 `HnsMatchSystem` 的 `hns_get_mode()` native。
- HNSM Minis：使用 `hnsm_in_training()` native（由 `hnsm_match.amxx` 提供），编译时需启用 `BOOT_HNSM`。
- 客户端需支持中文字体才能正常显示中文菜单。

## 训练模式限制 / Training Mode Gate

- 主服版本：`isTrainingMode()` 调用 `hns_get_mode() == MODE_TRAINING`。
- HNSM Minis 版本：在 `boot.sma` 顶部加 `#define BOOT_HNSM 1`，`isTrainingMode()` 调用 `hnsm_in_training()`（`hnsm_train_mode` 对应训练/公共状态）。
- 非训练模式：
  - `boot` / `/boot` 菜单不显示，只提示 `[BOOT] 只有训练模式才能使用训练人机。`；
  - 菜单操作、`boot_jump`、`boot_group`、`boot_reset`、`boot_del`、`boot_count`、`boot_more`、`boot_layer` 被拦截；
  - `createBot` / `placeBot` / `placeGroup` 阻止创建与放置；
  - 双击 E/跳跃触发被忽略；
  - `frame` 不再驱动已有陪练，并在模式从训练切换走时自动移除已有 Boot 陪练。

## 安装步骤 / Installation

### 方式 A：使用 `plugins-boot.ini`（推荐，包内已配置）

1. 备份服务器现有 `addons/amxmodx/` 相关文件。
2. 将本包 `addons` 目录合并到服务器 `cstrike` 目录，覆盖同名 `boot.sma` / `boot.amxx`。
3. 包内 `addons/amxmodx/configs/plugins-boot.ini` 内容为 `boot.amxx`；不要同时在 `plugins.ini` 重复写 `boot.amxx`。
4. 换图或重启服务器后，在服务器控制台执行 `amxx plugins`，确认 `HNS Boot Trainer 0.2 Beta` 状态为 `running`。
5. 建议同时放置 `服务器设置示例.cfg` 中的 cvar 配置（见下）。

### 方式 B：使用 `plugins.ini`

1. 将 `boot.amxx` 放到 `addons/amxmodx/plugins/`，`boot.sma` 放到 `addons/amxmodx/scripting/`。
2. 在 `addons/amxmodx/configs/plugins.ini`（或旧版 `addons/amxmodx/plugins/plugins.ini`）添加 `boot.amxx`。
3. 只保留 `plugins-boot.ini` 或 `plugins.ini` 一处加载配置。

### HNSM Minis 编译方式

仓库中的 `boot.sma` 默认是主服（HnsMatchSystem）版本；编译 Minis 版本时，在文件顶部（所有 `#include` 之前）添加：

```pawn
#define BOOT_HNSM 1
```

然后用 AMXX 编译器编译，它不再需要 `hns_matchsystem.inc`，而是调用 HNSM 的 `hnsm_in_training()` native。

## 使用流程 / Usage

1. 控制台输入 `boot` 或聊天 `/boot` 打开菜单；可选 `bind "v" "boot"`。
2. 主菜单：`1` 放置陪练、`2` 开始训练、`3` 全员复位、`4` 训练设置、`5` 陪练管理。
3. 训练设置中选择人数（双人、三人、四人、五人、六人、七人，或自定义人数；人数包含你自己）。
4. 放置陪练：
   - `1` 记录脚下，走开后按 `3` 从记录点生成；
   - `4` 瞄准近处平地一键生成；
   - `7` 选择队形：垂直接力、横排独立、前后独立、单个放置、头顶助跑、自定义叠层；
   - `6` 登上顶层（训练辅助，不是 Boost 物理过程）。
5. 等 HUD 显示所有陪练 `Ready`。
6. **0.4 秒内双击 E**（按 E、松开、再按 E）开始训练，或控制台 `boot_jump`。
7. 按住/跟随模式下按提示操作；训练结束自动复位，也可输入 `boot_reset` 手动复位。

### 跳跃类型 / Jump Types

- **正常跳**：陪练助跑并在距边缘约 20 u（默认）起跳，需要直跑道。
- **顶墙跳**：陪练在墙边原地跳一次。
- **DuckBug（实验）**：配合斜坡和下降轨迹练习松蹲；需要真实斜坡路径。
- **顶头跳（薄板辅助，实验）**：玩家站在陪练头上，面向薄板下方时辅助上板；仅建议训练服使用。
- **叠人接力 / 头顶助跑**：支持 3 人以上接力、二次起跳、固定支撑、助跑顶层、自定义每层角色/偏移/朝向；详见 `安装与训练指南.txt`。

## 命令 / Commands

| 命令 | 说明 |
| --- | --- |
| `boot` / `/boot`（聊天） | 打开 BOOT 训练菜单（仅训练模式） |
| `boot_group` | 按当前队形一键生成整组陪练 |
| `boot_count <2~32>` | 设置训练人数（包含自己，例如 `boot_count 10` 表示 9 名陪练） |
| `boot_more` | 在已放置的单个或完整人梯上追加一层 |
| `boot_layer <1~N>` | 选择当前层/陪练 |
| `boot_jump` | 启动当前配置的跳跃训练（等同双击 E） |
| `boot_reset` | 陪练复位到记录起点 |
| `boot_del` | 删除当前玩家的全部陪练 |

## CVar 配置 / CVars

| CVar | 默认值 | 说明 |
| --- | --- | --- |
| `boot_limit` | `0` | 全服 Boot 陪练上限；`0` = 不额外限制（仍受 maxplayers 槽位限制） |
| `boot_aim_range` | `768` | 准星生成最大距离（64~4096） |
| `boot_admin` | `0` | `1` = 仅拥有 `ADMIN_KICK` 权限的管理员可用 |

距离、速度、延迟、复位等待、层间等待、头顶偏移、朝向等参数在游戏内菜单调整。旧服务器若曾设置 `boot_limit 4`，请改为 `boot_limit 0` 或改成实际需要的上限。

## 编译 / Build

主服（HnsMatchSystem）版本：

```bash
amxxpc boot.sma -i addons/amxmodx/scripting/include -o boot.amxx
```

HNSM Minis 版本：复制 `boot.sma`，在顶部加 `#define BOOT_HNSM 1`，再执行相同编译命令。

- 编译结果应为 **0 error**。
- 将生成的 `boot.amxx` 放到 `addons/amxmodx/plugins/`，`boot.sma` 放到 `addons/amxmodx/scripting/`。
- 确保 AMXX 1.10 标准头文件与对应服务器的 `hns_matchsystem.inc`（仅主服版）可用。

## 文件结构 / Files

```text
addons/amxmodx/
├── configs/plugins-boot.ini       # 加载配置，内容：boot.amxx
├── plugins/boot.amxx              # 编译好的插件（默认主服版）
└── scripting/boot.sma             # 源码（含 BOOT_HNSM 条件编译）
README.md                          # 使用说明
安装与训练指南.txt                  # 详细训练/参数/排障指南
服务器设置示例.cfg                  # 示例 cvar
assets/preview.jpg                 # 预览图
LICENSE                            # GPL-3.0
```

## 助跑方式 / Run Mode（V2.7.1 新逻辑）

主菜单 `4 → 2 → 7` 可切换双人/独立模式的助跑方式：

- **自动适应（默认）**：发现边缘时按设定起跳边距起跳；没有发现边缘时按固定助跑距离起跳（默认 64.0 单位）。已经位于设定边距内时，等待结束后立即起跳。
- **固定距离**：不查找边缘，从记录点按设定助跑距离起跳；距离支持 **0.0~512.0 单位**，可 0.1 微调；设为 0.0 时等待结束直接跳。
- **头顶助跑**：保留真实头部接触要求，取消边距过大或剩余跑道过短导致的启动拒绝；已在边距内直接跳。

本版本不再强制“必须有边缘”才能启动；但不会取消碰撞、传送触发器和有效站立检查。固定距离模式如果在完成距离前跑下悬崖，不能在空中强制跳。建议先在测试服验证自动/固定距离/短跑道等场景。

## 已知限制 / Known Limitations

- 本版本 **只允许训练模式**使用；非训练模式菜单/生成/触发/已有陪练都会拦截或清理。
- 最多 31 名陪练是 32 槽服务器的理论上限，不代表所有地图都能叠到；高度、天花板、同队实体碰撞和性能可能限制层数。
- 叠人需要同队实体碰撞；semiclip、全员隐身、强制队伍平衡、地图传送、移动平台等可能影响训练。
- 第三方强制皮肤/仅客户端替换/附件模型/半透明插件可能影响模型显示；模型路径无效时会回退到已预缓存默认 T/CT 模型。
- 叠人接力、DuckBug、顶头跳为实验/辅助功能，建议先在测试服验证。
- 中文菜单依赖客户端中文字体；HUD 默认中文，菜单中可切换 English 以兼容旧客户端字体。
- 不要把多个版本同时启用，也不要同时通过 `plugins-boot.ini` 和 `plugins.ini` 重复加载。

## 许可 / License

本项目以 **GNU General Public License v3.0 (GPL-3.0)** 开源，详见 `LICENSE`。

**作者 / Author：LINNA** · **版本 / Version：0.2 Beta**
