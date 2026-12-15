# Hacker Terminal · Workshop 版

<img src="docs/workshop.jpg" width="128" alt="Hacker Terminal 像素手套图标">

**HACK THE WORLD. REWRITE THE RULES.**

适合单机和好友私服。运行时只需要 Garry’s Mod，按 **F8** 即可使用。云端自然语言功能需要自备 API Key。无需安装 Python、GWSockets 或启动本地服务。

## 先玩一局

1. 发布后可订阅并启用创意工坊条目。本地测试时把仓库的 `addon` 文件夹复制到 `garrysmod/addons/` 并改名为 `hacker_terminal`。使用安装 ZIP 时直接解压到 `garrysmod/addons/`。检查路径为 `garrysmod/addons/hacker_terminal/lua/autorun/hacker.lua`。
2. 同时只启用一份 Hacker Terminal，尤其要停用同名旧版。重启游戏，进入单机 Sandbox，按 **F8**。按键冲突可在控制台输入 `hacker_terminal`。
3. 输入「重力变成十分之一」，再输入「恢复重力」。也可以对着空地输入「生成三只僵尸」，接着用「撤销」移除。以上操作无需 API Key。

## 开启云端自然语言

单机玩家或开房的房主在 **F8 → API** 填入可信的 HTTPS 根地址、默认模型 ID 和 API Key。服务需兼容 OpenAI Chat Completions 和 Bearer 认证。例如根地址为 `https://api.openai.com/v1`，代码会补上 `/chat/completions`。可另填复杂任务模型 ID。

点击「应用设置」，再输入 `/check`。它向模型发出模拟重力测试，只验证计划，不会修改当前地图。通过后可试「让 @me 跑速翻倍，然后生成两只僵尸」。模型提交结构化操作，服务端先校验再执行。工具调用格式不兼容时最多再试一次 JSON 请求。模型不能直接执行 Lua。

- 默认密钥只在当前地图的服务端内存中。勾选「记住密钥」会明文保存到 `garrysmod/data/hacker_workshop/cloud.json`。其他插件可能读取它，建议使用限额密钥并保持默认选项。取消勾选后重新应用可移除磁盘配置，重载地图后内存配置释放。
- 设置界面不会回显已有密钥。同一地址留空沿用密钥，更换地址需重填。只在可信环境输入密钥，勿粘贴到聊天框。
- 自然语言请求会向配置的服务发送指令、最近至多 6 条任务记录、地图、玩家名及编号、角色属性等游戏摘要。调用和重试可能计费。`/cancel` 可阻止后续操作，无法撤回已发出的请求。

## 常用操作

| 输入 | 效果 |
| --- | --- |
| `/status`、`/players`、`/nearby` | 查看状态、玩家和附近实体 |
| `/speed 500 @all`、`/health 150 @#2` | 修改全员跑速或指定玩家生命值 |
| `/gravity 80`、`/time 0.5` | 修改全局重力或时间倍率 |
| `/spawn zombie 3 2` | 分两波生成僵尸，每波三只 |
| `/local dragon`、`/find dragon` | 检索已安装内容或查询创意工坊候选及依赖线索 |
| `/cancel`、`/undo`、`/undo gravity` | 取消后续步骤、尝试撤销本人的变更或恢复指定属性 |
| `/clear` | 清空服务端对话上下文，保留撤销记录 |

输入 `@` 或 `/` 后用方向键和 Tab 补全。玩家重名时使用 `@#编号`。任务会在关闭窗口后继续执行。已被其他人改动的属性、消失的实体或离开的玩家可能无法恢复。

## 好友联机

由房主安装并开启游戏。默认房主有控制权，其他人能体验服务端生成的 NPC 和规则变化，无需自行配置密钥。仅在自己的客户端订阅无法控制别人的服务器。

在私人服务器上，如需授权其他操作者，在服务端创建 `garrysmod/data/hacker_workshop/access.json` 并重载地图。用实际的 SteamID64 字符串替换占位符。

```json
{
  "private": true,
  "allow": ["替换成受信任玩家的SteamID64"],
  "resources": []
}
```

获授权者可以修改全局规则、影响其他玩家并消耗房主的 API 额度，无法打开密钥设置。独立服务器没有本地房主，默认无人有权操作。管理员可在同一服务端目录手动配置 `cloud.json` 后重载地图。

```json
{
  "base_url": "https://api.openai.com/v1",
  "model": "替换成模型ID",
  "strong_model": "",
  "api_key": "替换成独立限额密钥"
}
```

本体只有 Lua，客户端脚本由服务端分发。额外模型、材质等需由房主先安装和验证，再把每个资源及其依赖的 Workshop ID 字符串放入 `resources`。重载地图后，后续加入的客户端会收到[资源下载请求](https://wiki.facepunch.com/gmod/resource.AddWorkshop)。该接口不接受合集 ID，也不会替服务端安装插件或替玩家订阅。

创意工坊检索依赖游戏和 Steam 返回的数据，可能缺少依赖信息。此分支不自动下载陌生插件、执行第三方 Lua 或清理磁盘。需要受管下载、审核、挂载和闲置清理时使用 [main 增强版](https://github.com/Mood-1223/gmod-hacker-terminal/tree/main)。

## 打包与发布

打包范围仅为 `addon/`。发布使用 [512×512 JPG 图标](docs/workshop.jpg)，由 [128×128 PNG 原图](docs/workshop.png) 按最近邻放大 4 倍导出。不要将服务器的 `data/`、密钥或其他插件放进发布包。

Windows 下在仓库根目录打开 PowerShell，按实际安装位置修改第一行。已有 GMA 时可跳过第二行。最后一行会以当前 Steam 账号创建条目，仅在确认发布时执行。

```powershell
$bin = "C:\Program Files (x86)\Steam\steamapps\common\GarrysMod\bin"
& "$bin\gmad.exe" create -folder "$PWD\addon" -out "$PWD\Hacker-Terminal-Workshop.gma"
& "$bin\gmpublish.exe" create -addon "$PWD\Hacker-Terminal-Workshop.gma" -icon "$PWD\docs\workshop.jpg"
```

建议先私下测试，检查 F8 中文显示、模型连通性、撤销和双人权限，再补充截图、云端数据说明和可见性。后续版本使用原条目 ID 更新，参见 [Facepunch 发布指南](https://wiki.facepunch.com/gmod/Workshop_Addon_Creation)。

开发测试可用 `python -m pip install -r tests/requirements.txt` 和 `python -m pytest -q`。这些依赖仅供测试。测试在 Lua 5.1 环境模拟 GMod、HTTP 和 Steam 接口，实际游戏、联网和创意工坊订阅仍需实机验证。
