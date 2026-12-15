# HACKER // World Terminal

**HACK THE WORLD. REWRITE THE RULES.**

面向 Garry's Mod 单机 Sandbox 和明确授权私服的 P0–P3 版本。按 F8 打开终端，输入中文或英文指令。云端模型负责选择工具，实际操作和结果核验都在游戏服务端完成。Workshop 支持检索、安装纯资源、核验、使用统计和闲置清理。

## 安装

在运行游戏服务端的机器上安装 Python 3.10 或更新版本。单机就在游戏电脑上操作。以下命令在解压后的项目根目录运行，Linux 可将 `python` 换为 `python3`。

1. 从 [GWSockets 1.3.0 发布页](https://github.com/FredyH/GWSockets/releases/tag/1.3.0) 下载适配**游戏服务端进程**系统和位数的模块，放进 `garrysmod/lua/bin/`。例如 Windows 64 位进程用 `gmsv_gwsockets_win64.dll`。Linux 版本也使用 .dll 扩展名。安装包未捆绑二进制模块。
2. 指定包含 `addons` 和 `lua` 的目录运行安装脚本。第一次执行会生成随机桥接令牌并复制 Addon。再次执行会更新本项目同名文件，保留已有权限配置。

   ```powershell
   python install.py "D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod"
   ```

   ```bash
   python3 install.py "$HOME/.local/share/Steam/steamapps/common/GarrysMod/garrysmod"
   ```

3. Windows 双击 `run.bat`，Linux 运行 `bash run.sh`。首次启动会创建虚拟环境并安装 aiohttp。保持桥接运行，监听地址为 `127.0.0.1:18765`。尚未配置模型也能启动并管理资源。
4. 重启 GMod，进入单机 Sandbox，按 F8 或使用控制台命令 `hacker_terminal`。点右上角 **API**，填写 OpenAI 兼容服务根地址、默认模型和密钥，按「保存到本机」。例如使用 OpenAI 时根地址为 `https://api.openai.com/v1`。使用其他服务时更换为对应服务商地址。桥接自动追加 `/chat/completions`。
5. 输入 `/status` 查看连接情况，再试「把重力降到现在的十分之一」和「恢复刚才的重力」。选择「资源」查看管理清单。

**升级旧版** 请重新运行安装脚本，绑定游戏目录。保留原来的 `bridge/config.json`，否则生成的新令牌可能与游戏端不匹配。管理器依赖桥接和 GWSockets，普通本地命令和 `/find` 不依赖模型或桥接。

### API 表单和密钥

表单仅限单机。密钥通过单机游戏服务端转交给本机桥接，明文写入本机 `bridge/config.json`，不会回填、进入对话或提交到仓库。保存后后续请求立即使用新配置。留空保留已有密钥，切换服务地址时必须重新填写。只在信任其他已安装 Addon 时使用游戏内表单。私服应直接在桥接机器上编辑配置文件后重启，勿向远程玩家发送密钥。

还可以直接设置 `base_url`、`model`、`api_key` 和可选的 `strong_model`。模型必须支持函数调用和嵌套对象数组。复杂请求和一次格式纠错可使用第二个模型。环境变量优先时表单只读。

### 云端自检

启动脚本已安装依赖后，可另开终端执行其一。自检向配置的模型发送一条合成请求，校验计划是否能让重力从 800 变成 80。不会修改游戏，云端可能计费。计划格式无效时最多重试一次。

```powershell
.venv\Scripts\python.exe -m bridge.server --check
```

```bash
.venv/bin/python -m bridge.server --check
```

配置支持环境变量 `HACKER_BASE_URL`、`HACKER_MODEL`、`HACKER_STRONG_MODEL`、`HACKER_API_KEY`、`HACKER_TOKEN`。远程服务必须使用 HTTPS。兼容本机回环地址的 HTTP 模型接口。令牌只用于游戏与桥接认证，更新时须两端一致。不要把云端密钥放进 Lua、玩家客户端或安装包。

### 私服

默认只允许单机。私服管理员可编辑 `garrysmod/data/hacker/config.json`，保留 `token`，将 `private` 改为 `true`，并将授权操作者的 SteamID64 字符串放入 `allow` 数组。空名单拒绝所有多人请求。更改后重启服务器。授权者能够修改全局规则、影响其他玩家并产生云端费用，只应授权可信参与者。

如需使用已安装的第三方 NPC，可在同一文件中将 `npcs` 设成如 `{"visitor":"npc_example"}` 的别名映射。请换成已审核且已注册在 NPC 列表的实际类别。仅适合可直接生成的标准 NPC，依赖专用生成器的插件需要另写适配。未经配置的注册类只能查询。

## Workshop 管理

| 命令 | 行为 |
|---|---|
| `/find dragon` | 仅推荐，显示匹配理由、大小、评分、候选 ID 与依赖 |
| `/install 1647984426` | 核对指定条目，解析完整声明依赖，自动下载、检查、安装并尝试挂载 |
| `/install 关键词` | 选择检索排名第一且依赖可核实的候选。结果不合适时可改用数字 ID |
| `/addons` | 挂载状态、大小、使用次数、最近使用、固定及依赖情况 |
| `/pin ID`、`/unpin ID` | 固定或取消固定。依赖项随其受保护 |
| `/updates`、`/update ID` | 查看更新、核对后更新。当前已挂载、固定、作者变化或存在其他引用时拒绝替换 |
| `/remove ID`、`/cleanup` | 移除未受保护的管理副本、按闲置策略回收。均不会取消订阅 |
| `/spawn ws1647984426` | 若管理器已为可用物理模型报告此别名，即可直接生成。首次生成会记录本次使用和依赖使用 |

### 从搜索到安装

自然语言以「安装」「帮我安装」「下载并安装」或 `install ` 开头时，如果模型选择了 Workshop 检索，会自动尝试首个候选。其他请求默认仅推荐。可在游戏端 `garrysmod/data/hacker/config.json` 设 `auto_install` 为 `true`，允许其他自然语言请求也自动安装检索结果。明确的 `/find` 始终只读。用数字 ID 可跳过模型和排名。

单机默认调用 [DownloadUGC](https://wiki.facepunch.com/gmod/steamworks.DownloadUGC)，不会主动订阅。桥接只从指定游戏的缓存或相应 Steam Workshop 条目读取，在 `garrysmod/data/hacker/packages/` 管理自有副本与清单。若回调路径无法识别，可配置下面的 SteamCMD 并在游戏端设置 `use_steamcmd` 为 `true`。下载和校验都在后台完成。安装中的取消阻止后续步骤，已提交的副本不会自动回滚，Steam 自身下载可能还会继续。

依赖按先后顺序处理，去重，最多 32 个节点。已挂载的外部内容仅作为外部引用，未启用的订阅需手动启用。图中缺项、循环、禁用、大小异常、相同资源路径冲突或数据校验失败会停止。零体积且有成员的节点仅作集合处理。清单记录版本、作者、SHA-256、文件索引及依赖。未声明的前置游戏或插件无法自动推断。

只允许 GMAD v3 模型、材质和音频白名单，兼容 SteamCMD 的旧 LZMA 包装。**包含 Lua、二进制模块、地图或未认可文件的包会被拒绝，需另行人工审查。** 文件检查不能保证第三方资源安全。单机需服务器和客户端均能探测到目标资源才报告通过。检查以每包一个代表文件为限，优先检测模型。实际显示或行为仍受地图、缓存、其他插件影响。重开游戏后用 `/install ID` 重新核验和挂载现有副本，版本与摘要一致时免下载。固定只影响回收。

### 空间、审核和授权

可在本机 `bridge/config.json` 调整下列键，重启桥接后生效。

| 键 | 默认值 | 用途 |
|---|---|---|
| `idle_days`、`cleanup_days` | 30、60 | 标记闲置和自动回收的天数，前者必须小于后者 |
| `item_mb`、`budget_mb` | 512、2048 | 单项和管理目录的容量上限，超额停止新增 |
| `trusted_hashes` | `{}` | 以条目 ID 字符串为键，值为预审的解压后 GMA SHA-256 |
| `trusted_only` | `false` | 设为 true 时仅自动处理已提供预审摘要的资源包 |
| `steamcmd`、`steamcmd_library` | 未配置 | SteamCMD 可执行文件绝对路径、独立临时库目录绝对路径 |

桥接连接后和游戏运行期间每 24 小时执行一次清理与更新检查，日志在服务端控制台。按最近一次核验或生成的时间计算闲置，未使用的按安装时间算。依赖、固定项、已订阅、当前会话使用中、资源仍可见、未知文件及摘要异常项不自动清理。Steam 管理的原始下载可能仍占用空间。退出重开后，在重新挂载前可执行 `/remove ID`。

私服只允许同时位于游戏端 `allow` 和 `managers` 数组中的 SteamID64 管理资源。下载通过独立 SteamCMD 临时目录、匿名登录和 App ID 4000 完成。私服只核验服务器端，不会强迫客户端订阅，客户端需要相同内容。SteamCMD 失败、无匿名下载权限或包格式不支持会停止，管理器不会接管 Steam 账户。

## 操作

- F8 开关终端，关闭后任务继续。输入 `@` 或 `/` 后用方向键选择，Tab 补全。无补全时用上下键找历史指令。重名玩家使用 `@#编号`。多名目标可用 `@#2,@#3`。
- 自然语言示例包括“把 @Alice 的跑速翻倍”“来三波僵尸，每波四只，间隔五秒”“给我找一个飞龙插件”。当找不到精确能力时，模型可先给出标明近似的效果，再查询 Workshop。
- 进度条只在步骤或实体数量已知时显示比例。等待模型和检索时显示活动指示。取消仅停止未执行部分，已发生的改动可另行撤销。原生 Z 撤销也可触发 Hacker 的撤销记录。
- 每名玩家同时一个任务，最多六步。执行失败会停止后续步骤并报告已有改动。属性撤销前会检查当前值是否仍匹配。实体撤销限于该任务生成的对象。换图后记录失效，无法恢复实体引起的间接影响。

| 本地命令 | 效果 |
|---|---|
| `/status`、`/players`、`/nearby` | 地图、全局规则与自身属性，玩家编号，附近最多 16 个实体 |
| `/gravity 80`、`/time 0.5` | 全局重力 0–3000，游戏时间倍率 0.1–3 |
| `/speed 500 @me`、`/jump 300 @all` | 跑速 50–1500，跳跃力 10–1000 |
| `/health 150 @#2`、`/armor 80 @me` | 生命 1–500，护甲 0–500 |
| `/spawn zombie 3 2` | 每波 3 只，共 2 波。每波 1–8 个，最多 5 波，单任务最多 24 个 |
| `/local dragon`、`/find dragon`、`/find 123456789` | 查本地、检索 Workshop 或按已知 ID 读详情 |
| `/cancel`、`/undo`、`/undo gravity` | 取消、撤销上个有改动的任务、仅恢复最近一次重力修改 |
| `/clear` | 清除终端历史和本次对话上下文，保留撤销记录 |

内置生成别名为 `zombie`、`fast_zombie`、`headcrab`、`citizen`、`crow`、`antlion`、`crate`、`barrel`、`chair`。NPC 可通过自然语言指定对玩家友好或敌对。地图导航、其他插件和游戏模式会影响实际行为。

## 数据与边界

- 自然语言向所选模型发送当前请求、最近六次任务的摘要、地图、在线昵称与游戏内编号、请求者属性、准星类别及生成别名。斜杠命令本身不会调用模型，但可能出现在后续上下文。游戏端授权名单和云端 API 密钥均不进入模型提示。私服应事先告知参与者。
- Workshop 搜索关键词会发往 Steam。服务端查询本地注册表、挂载信息和审核别名。推荐阶段最多检查 6 个直接候选，依赖深度 3、总条目 20，显示排名前 3 的匹配项。评分票数与订阅量不同。无法读取的依赖、循环和限制截断会提示核实。体积为已知未挂载内容的估算。兼容性仍需人复核。
- 文本搜索建议使用已支持[关键词参数](https://gmod.facepunch.com/news/september-2026-update)的版本。旧版或结果不准时用 ID 精确查询。合集成员与依赖均取自 [FileInfo 的 children](https://wiki.facepunch.com/gmod/Structures/UGCFileInfo)，不保证覆盖未声明依赖、所有合集或依赖其他游戏的资源。
- 不运行模型提供的代码。自由脚本、街机、等级和直播均留待后续版本。
- 若 `/status` 正常而自然语言报离线，请检查模块位数、令牌、桥接进程及服务器控制台。修改云端配置后重启桥接。若终端没有中文字符，检查系统字体（Windows 微软雅黑，Linux Noto Sans CJK SC）。

## 开发验证

```bash
python -m pip install -r tests/requirements.txt
python -m pytest -q tests
```

自动化测试使用 Lua 5.1 模拟 GMod API、回环 WebSocket 和模拟云端响应。另在隔离临时目录中用 SteamCMD 下载和验证了真实模型包，并对自有副本做了模拟时间回收测试。真实游戏仍需核验中文输入法、F8 焦点、GWSockets 连接、物理生成、Steam 检索、多人同步及原生撤销。详见[前期调研与验收计划](docs/RESEARCH.md)。
