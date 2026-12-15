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

## 安装 Workshop 独立版

**当前分支为 `codex/workshop-standalone`。** [下载独立版源码 ZIP](https://github.com/Mood-1223/gmod-hacker-terminal/archive/refs/heads/codex/workshop-standalone.zip)。无需 Python、GWSockets 或后台服务。

1. 解压 ZIP，只把其中的 `addon` 文件夹复制到 `garrysmod/addons/`，改名为 `hacker_terminal`。确认文件路径为 `garrysmod/addons/hacker_terminal/lua/autorun/hacker.lua`。
2. 重启游戏，进入单机 Sandbox。按 **F8** 打开终端，快捷键冲突时在游戏控制台输入 `hacker_terminal`。
3. 先输入 `/status`，再试「重力变成十分之一」和「恢复重力」。对准空地输入「生成三只僵尸」，然后输入「撤销」。这些内置短语和斜杠游戏指令无需密钥。

## 飞行、角色和 ESC 入口

按 ESC 时，已获授权的玩家可以在暂停菜单右侧看到像素手套，点击打开终端。F8 仍然可用。打开终端后按 ESC 可收起。

| 指令 | 作用 |
| --- | --- |
| `/fly on`、`/fly off` | 开关飞行。WASD 移动，空格上升，Ctrl 下降，Shift 加速，松开悬停。支持 `@#2` 等目标和撤销 |
| `/characters`、`/characters 银狼` | 查询已注册的玩家模型和标准市民 NPC，最多显示 8 项 |
| `/character 编号` | 生成指定模型的市民 NPC，检查模型和基本动画。例如将编号替换为查询结果中的 `c123` |
| `/wear 编号` | 给自己换上已注册的玩家模型，使用 `/undo` 恢复 |

「让我获得飞行能力」「关闭飞行」无需密钥。角色按已注册名称、路径、分类和标签检索。可在服务端 `access.json` 添加 `"character_tags": {"models/example/hero.mdl": "美少女 星穹铁道 角色名"}`，换成真实的小写模型路径并重载地图。检索按文本匹配，无法从外观判断性别或角色。特殊 NPC 和 NextBot 尚需单独适配。

云端角色请求会额外发送匹配的名称、路径和类型。单个任务至多 3 次模型请求（含检索后的继续规划和格式重试）。见[工具调用与英文资料](docs/AGENT.md)。

## 连接云端模型

单机玩家或本地开房的房主可在 **F8 → API** 填写 HTTPS 根地址、默认模型 ID 和 API Key。服务需兼容 OpenAI Chat Completions 和 Bearer 认证。以 `https://api.openai.com/v1` 为例，插件会追加 `/chat/completions`。可选填复杂任务模型 ID。

点击「应用设置」，输入 `/check`。它只发送模拟重力测试，预期结果为 800 → 80，不改动当前地图。通过后试试「让 @me 跑速翻倍，然后生成两只僵尸」。工具调用格式不兼容时会尝试一次 JSON 请求。

- **密钥**默认仅在当前地图的服务端内存中。勾选「记住密钥」会明文写入 `garrysmod/data/hacker_workshop/cloud.json`。取消勾选并重新应用会删除该文件。同地址留空沿用旧密钥，更换地址需重填。其他插件可能读取配置，请只在可信环境输入限额密钥。
- **数据与费用**　模型会收到指令、最近至多六条任务记录以及地图、玩家名和编号、角色属性等游戏摘要。调用及重试可能计费。切勿把密钥粘贴到终端聊天框、日志或 Issue。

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

## 好友联机与创意工坊

房主安装插件后，服务端生成的 NPC、全局重力和指定玩家的属性变化都能在同一局生效。其他人无需配置模型。仅在自己的客户端安装无法控制别人的服务器。

默认仅单机玩家和本地房主有控制权。要授权好友，在服务端创建 `garrysmod/data/hacker_workshop/access.json`，将 `STEAMID64` 换成可信玩家的数字 ID 字符串，然后重载地图。

```json
{
  "private": true,
  "allow": ["STEAMID64"],
  "resources": []
}
```

授权玩家能修改全局规则、影响其他玩家并使用房主的 API 额度，不能通过面板修改密钥。独立服务器没有本地房主，默认无人有控制权。管理员可在同一目录手动创建 `cloud.json`，替换占位符后重载地图。

```json
{
  "base_url": "https://api.openai.com/v1",
  "model": "YOUR_MODEL_ID",
  "strong_model": "",
  "api_key": "YOUR_API_KEY"
}
```

服务端分发客户端 Lua 和手套图标。对于额外模型或材质，房主应先安装并验证，再把每项资源及依赖的 Workshop ID 字符串加入 `resources`。重载地图后，后续加入的客户端会收到[资源下载请求](https://wiki.facepunch.com/gmod/resource.AddWorkshop)。请逐项填写，合集 ID 无效。该设置不会替服务器安装内容或替玩家订阅。

`/find` 只展示 Steam 返回的候选和依赖线索，未声明的依赖可能缺失。独立版不自动安装搜索结果或清理磁盘。需要这些功能时使用增强版。

## 测试与发布

开发测试在仓库根目录运行，Python 仅用于测试。

```bash
python -m pip install -r tests/requirements.txt
python -m pytest -q tests
```

测试在 Lua 5.1 中模拟 GMod、HTTP 和 Steam。发布前请在真实游戏中检查 F8、中文输入、模型连通性、撤销和双人权限。中文显示异常时检查微软雅黑或 Noto Sans CJK SC 字体。

<details>
<summary>维护者指南 · 打包和上传至 Steam</summary>

只打包 `addon/`，不要包含服务器 `data/` 或密钥。使用 [512×512 JPG](docs/workshop.jpg) 或查看 [128×128 原图](docs/workshop.png)。在仓库根目录用 PowerShell 运行，先调整游戏路径。**最后一行会使用当前 Steam 账号创建条目**，确认发布时再执行。

```powershell
$bin = "C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\bin"
& "$bin\gmad.exe" create -folder "$PWD\addon" -out "$PWD\Hacker-Terminal-Workshop.gma"
& "$bin\gmpublish.exe" create -addon "$PWD\Hacker-Terminal-Workshop.gma" -icon "$PWD\docs\workshop.jpg"
```

已有条目请用原 ID 更新。参见 [Facepunch 发布指南](https://wiki.facepunch.com/gmod/Workshop_Addon_Creation)。

</details>

提交 [Issue](https://github.com/Mood-1223/gmod-hacker-terminal/issues) 时请附上分支、操作系统、游戏模式、复现步骤和脱敏日志。
