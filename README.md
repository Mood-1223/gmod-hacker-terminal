<img align="right" src="docs/workshop.jpg" width="112" alt="Hacker Terminal 像素手套">

# Hacker Terminal for Garry’s Mod

**简体中文** · [English](README.en.md)

**HACK THE WORLD. REWRITE THE RULES.**

在单机 Sandbox 或已授权的私人服务器里按 **F8**，输入「把重力降到现在的十分之一」，再说「恢复刚才的重力」。模型把请求转换为操作计划，游戏服务端校验目标、参数和权限后执行。模型不能直接运行 Lua。

## 选择版本

| 版本 | 适合谁 | 运行条件 |
| --- | --- | --- |
| [Workshop 独立版](https://github.com/Mood-1223/gmod-hacker-terminal/tree/codex/workshop-standalone) | 想快速开玩、直接在游戏里设置云端模型，或只需搜索创意工坊 | 仅 Garry’s Mod |
| [增强版](https://github.com/Mood-1223/gmod-hacker-terminal/tree/main) | 需要自动下载、检查依赖、挂载纯资源包和清理闲置副本 | Python 3.10+、服务端 GWSockets 和本机桥接程序 |

两个版本共用插件路径和网络消息。**一次只启用一个版本**，换版时先移走旧的 `addons/hacker_terminal` 文件夹。界面目前以中文为主，斜杠命令使用英文。

## 安装增强版

**当前分支为 `main`。** [下载增强版源码 ZIP](https://github.com/Mood-1223/gmod-hacker-terminal/archive/refs/heads/main.zip)。如果只想用 F8 和云端模型，可直接[下载独立版](https://github.com/Mood-1223/gmod-hacker-terminal/archive/refs/heads/codex/workshop-standalone.zip)并按[独立版说明](https://github.com/Mood-1223/gmod-hacker-terminal/tree/codex/workshop-standalone)安装。

### 1. 安装依赖并启动桥接

在运行游戏服务端的机器上安装 Python 3.10 或更高版本。单机就在游戏电脑上操作。下载 [GWSockets 1.3.0](https://github.com/FredyH/GWSockets/releases/tag/1.3.0) 中匹配**服务端进程系统和位数**的模块，放到 `garrysmod/lua/bin/`。例如 Windows 64 位进程使用 `gmsv_gwsockets_win64.dll`。

解压源码，在项目根目录运行对应命令。将示例路径改成实际包含 `addons` 和 `lua` 的 `garrysmod` 目录。

**Windows · PowerShell**

```powershell
python install.py "D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod"
.\run.bat
```

**Linux · Bash**

```bash
python3 install.py "$HOME/.local/share/Steam/steamapps/common/GarrysMod/garrysmod"
bash run.sh
```

安装器复制插件并生成配对令牌。启动脚本会创建虚拟环境、安装 aiohttp，并在 `127.0.0.1:18765` 启动桥接。游戏期间保持该窗口运行。升级时保留 `bridge/config.json` 并重新运行安装器，以免令牌不匹配。

### 2. 不用密钥，先验证游戏操作

重启 GMod，进入单机 Sandbox，按 **F8** 或在游戏控制台运行 `hacker_terminal`。输入 `/status` 查看桥接状态。对准空地输入 `/spawn zombie 3`，再输入 `/undo`。即使桥接离线，本地游戏命令和 `/find` 仍可用。管理资源需要桥接，无需模型。

### 3. 连接模型

单机打开 **F8 → API**，填写服务根地址、模型 ID 和密钥，点击「保存到本机」。例如填写 `https://api.openai.com/v1`，桥接会追加 `/chat/completions`。模型需支持 OpenAI 兼容的工具调用和嵌套对象数组。可填写 `strong_model` 处理复杂任务和一次格式纠错。远程服务使用 HTTPS，本机回环地址也支持 HTTP。

试试「把 @Alice 的跑速翻倍」或「来三波僵尸，每波四只，间隔五秒」。模型可以组合工具、给出近似效果，或查询缺失的资源。终端显示每一步的执行和核验结果。

<details>
<summary>密钥、环境变量和云端自检</summary>

单机表单将密钥明文保存在 `bridge/config.json`。留空沿用原密钥，更换服务地址需重填。服务端可直接修改配置后重启桥接，字段见[配置示例](bridge/config.example.json)。保留现有 `token` 和 `game_dir`。

`HACKER_BASE_URL`、`HACKER_MODEL`、`HACKER_STRONG_MODEL`、`HACKER_API_KEY` 优先于文件，设置任一项会禁止表单保存。`HACKER_TOKEN` 用于桥接认证，必须与游戏端配置一致。请勿将令牌或密钥写入客户端 Lua、聊天框、发布包或 Issue。

运行启动脚本安装依赖后，另开终端按系统选择一条命令。它会调用模型验证模拟重力 800 → 80，不连接游戏，可能计费。

```powershell
.venv\Scripts\python.exe -m bridge.server --check
```

```bash
.venv/bin/python -m bridge.server --check
```

</details>

**数据与费用**　模型服务会收到你的指令、最近至多六条任务记录、地图、玩家名和编号、角色属性等信息。请求和重试可能计费。请告知同局玩家，使用限额密钥，并仅在可信插件环境输入凭据。

## 终端速查

按 **F8** 开关窗口。输入 `@` 或 `/`，用方向键选择、Tab 补全。没有补全项时，上下键浏览历史。用 `/players` 查编号，重名时用 `@#2`，多人可写 `@#2,@#3`。

| 命令 | 效果 |
| --- | --- |
| `/status`、`/players`、`/nearby` | 查看地图和自身状态、玩家编号、附近实体 |
| `/gravity 80`、`/time 0.5` | 设置全局重力（0–3000）或时间倍率（0.1–3） |
| `/speed 500 @me`、`/jump 300 @all` | 设置自己的跑速（50–1500）或全员跳跃力（10–1000） |
| `/health 150 @#2`、`/armor 80 @me` | 设置生命值（1–500）或护甲（0–500） |
| `/spawn zombie 3 2` | 每波 3 只，共 2 波。每波最多 8 个，最多 5 波，单任务上限 24 个 |
| `/local dragon`、`/find dragon` | 搜索本地内容或只读查询创意工坊，后者也接受数字 ID |
| `/cancel`、`/undo`、`/undo gravity` | 停止后续步骤、撤销最近的变更、仅恢复最近的重力修改 |
| `/clear` | 清空对话上下文，保留撤销记录 |

可生成的内置类别有 `zombie`、`fast_zombie`、`headcrab`、`citizen`、`crow`、`antlion`、`crate`、`barrel` 和 `chair`。

每人同时运行一个任务，每个计划最多六步。关窗后任务继续。取消不会自动回滚，也无法撤回已发出的云端请求。撤销只针对自己的操作，遇到属性冲突、玩家离线或实体消失时可能无法恢复。换图后记录失效。

## 创意工坊资源管理

建议先用 `/find dragon` 看候选、大小和已声明依赖，再用 `/install ID` 指定条目。下表中的 `ID` 需替换为数字 Workshop ID。

| 命令 | 用途 |
| --- | --- |
| `/install ID`、`/install dragon` | 按 ID 安装，或在排名第一的候选依赖信息完整时尝试安装 |
| `/addons` | 查看受管副本的挂载状态、大小、使用次数、最近使用时间和依赖 |
| `/pin ID`、`/unpin ID` | 固定或取消固定，避免自动清理重要内容 |
| `/updates`、`/update ID` | 检查更新，或更新指定条目。已挂载、固定、作者变化或被其他包依赖时可能拒绝替换 |
| `/remove ID`、`/cleanup` | 移除未受保护的副本，或按闲置策略执行清理 |
| `/spawn wsID` | 仅在管理器报告了相应模型别名时使用，按终端显示的完整命令生成道具 |

资源管理员的自然语言请求以「安装」「帮我安装」「下载并安装」或英文 `install` 加空格开头时，如果模型选择创意工坊检索，可能自动安装首个候选。默认 `auto_install` 为 `false`。在游戏端配置中启用后，其他检索请求也可能触发安装。显式 `/find` 始终只读。

### 安装边界

- 单机默认通过 [Steam DownloadUGC](https://wiki.facepunch.com/gmod/steamworks.DownloadUGC) 下载。管理器仅接收白名单内的模型、材质和音频，拒绝含 Lua、二进制模块、地图或未知文件的包。支持 GMAD v3 和旧式 LZMA 包装。文件检查不能保证第三方内容安全。
- 依赖去重后最多 32 个节点。缺项、循环、路径冲突或校验失败会停止安装。已挂载的外部资源只作为引用。未声明的前置资源需要人工核对。
- 单机在服务端和客户端各探测每包一个代表文件。真实显示和行为还受地图、缓存及插件影响。重启后用 `/install ID` 重新核验和挂载，已有版本及摘要一致时可复用。取消不会自动删除已提交的副本，也可能无法停止 Steam 下载。

### 空间与清理

受管副本和清单位于 `garrysmod/data/hacker/packages/`。在 `bridge/config.json` 修改下列配置后重启桥接。

| 配置 | 默认值 | 作用 |
| --- | --- | --- |
| `idle_days` / `cleanup_days` | 30 / 60 天 | 标记闲置 / 允许自动清理，前者须小于后者 |
| `item_mb` / `budget_mb` | 512 / 2048 MB | 单包上限 / 管理目录预算 |
| `trusted_hashes` / `trusted_only` | `{}` / `false` | 将条目 ID 映射到预审的解包后 GMA SHA-256，可要求仅处理预审包 |
| `steamcmd` / `steamcmd_library` | 未配置 | [SteamCMD](https://developer.valvesoftware.com/wiki/SteamCMD) 可执行文件与独立临时库的绝对路径 |

桥接连接后及持续运行期间每 24 小时检查更新和清理资格。闲置从最近核验或生成时计算，未使用时从安装算起。固定、仍被依赖、已订阅、当前会话在用、资源仍可见或摘要异常的副本会跳过。**只清理管理器自己的副本，不取消 Steam 订阅。** Steam 缓存可能仍占空间。

## 私人服务器

增强版默认仅允许单机，房主联机时也要配置权限。编辑服务端的 `garrysmod/data/hacker/config.json`，保留原令牌，修改以下字段后重启。SteamID64 请写成字符串。

| 字段 | 设置 |
| --- | --- |
| `private` | 仅在获授权的私服设为 `true` |
| `allow` | 操作者 SteamID64 数组，空数组拒绝所有多人请求 |
| `managers` | 资源管理员 SteamID64 数组，必须同时出现在 `allow` 中 |
| `npcs` | 可选的别名映射，如 `{"visitor":"npc_example"}`，请换成已审核并注册的 NPC 类 |

操作者能影响全局规则和同局玩家，也能消耗服务端模型额度。游戏内密钥表单仅限单机，私服请在桥接机器配置。普通玩家无需提供密钥。

私服下载需要配置 SteamCMD 和独立临时库，使用匿名登录和 App ID 4000。单机若需改用该方式，另在游戏端设置 `use_steamcmd` 为 `true`。私服只核验服务端，房主应确保客户端也有相同资源。管理器不会强制玩家订阅。

## 排查与开发

- **桥接离线**　检查 GWSockets 位数、桥接窗口和两端令牌。`/status` 显示连接并不代表模型可用，请运行上面的云端自检。
- **中文缺字**　检查 Windows 微软雅黑或 Linux Noto Sans CJK SC。检索结果不准时，尝试 `/find ID`。
- **报告问题**　请在 [Issues](https://github.com/Mood-1223/gmod-hacker-terminal/issues) 提供分支、系统、游戏模式、复现步骤与脱敏日志。

在独立的 Python 虚拟环境中运行测试。

```bash
python -m pip install -r tests/requirements.txt
python -m pytest -q tests
```

自动化测试涵盖 Lua 5.1 游戏接口模拟、回环 WebSocket、模型响应和受管资源生命周期。实际输入、联机同步、挂载效果和撤销仍需在游戏中验证。设计参考与取舍见[前期调研](docs/RESEARCH.md)。
