# Hacker Mod 首版技术决策

2026-12-14 · 源码静态检查与官方接口核对 · 未做 GMod 实机、游戏模型联调或 Workshop 安装测试

**先让玩家一句话改动世界，再用一句话改回来。** 建议首版只做一个 GMod Addon 和一个本机 Python 桥接程序。游戏内以服务端工具执行，首版就能查 Workshop、解释缺少什么、给出可玩的替代效果。自动下载安装从一个审核过的纯资源包开始单独验证。

## 1. 两个仓库能复用什么

### [GMod AI Assistant · 6e84ecd](https://github.com/politas180/gmod-ai-assistant/tree/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae)

- **实际链路**　聊天入口 → 服务端采集地图、位置、生命值与准星目标 → GWSockets → Python 按玩家保留对话，组装模型工具调用 → GLua 执行 → 按 `tool_call_id` 回传结果，可继续调用。[上下文与分发](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/autorun/server/ai_assistant_ws.lua#L143-L208) · [模型客户端](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/bridge/lm_client.py#L146-L170) · [多次调用](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/bridge/bridge_server.py#L148-L258)
- **可裁剪复用**　[MIT 许可证](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/LICENSE)要求在副本或实质性复用部分保留版权和许可声明。按名称对照 [Python 工具定义](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/bridge/tools.py) 与 [Lua 注册表](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/autorun/server/ai_assistant_tools.lua)，前者 68 项，后者 69 项，只有 `set_time` 未暴露给模型。优先取状态查询、位置解析、NPC 生成、参数定义和对话匹配逻辑。首版只向模型发送本次可用工具，测试两端名称和参数是否一致。
- **依赖**　[Python 依赖](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/bridge/requirements.txt) 为 `websockets>=12.0`、`openai>=1.0.0`。[配置](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/bridge/config.py#L235-L266)支持 Ollama、LM Studio、Cerebras 和自定义 OpenAI 兼容端点。服务端另装与系统和位数匹配的 [GWSockets](https://github.com/FredyH/GWSockets/releases/tag/1.3.0)。68 项中有 35 项是伙伴动作，[实体依赖 DrGBase](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/entities/npc_ai_live/shared.lua#L4-L12)，[巡逻还需要导航网格](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/entities/npc_ai_live/init.lua#L649-L656)，可整组后置。
- **必须改的地方**　[默认空名单允许所有人](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/autorun/server/ai_assistant_config.lua#L29-L38)。[执行器](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/autorun/server/ai_assistant_tools.lua#L23-L38)在处理函数正常返回时给出外层成功，即使[生成 NPC 返回失败](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/autorun/server/ai_assistant_tools.lua#L211-L218)。[重力和时间倍率](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/lua/autorun/server/ai_assistant_tools.lua#L692-L728)发出命令后直接报成功。重写权限与结果判断，时间倍率用 [game.SetTimeScale](https://wiki.facepunch.com/gmod/game.SetTimeScale) 并回读。桥接端的[同步请求与休眠](https://github.com/politas180/gmod-ai-assistant/blob/6e84ecd1d1ad62021d53545c9c81ba8e082ddaae/bridge/lm_client.py#L246-L285)改为异步，防止等待模型时卡住取消消息。

### [AIChaos · 9a20b30](https://github.com/Xenthio/AIChaos/tree/9a20b3071351c44435b17837a55db0a80245b2c7)

- **只借鉴流程**　[README](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/README.md#L463-L465)指向 LICENSE，但该提交完整文件树未见许可文件，子项目也只指回根目录。取得明确授权前不复制代码、提示词或界面素材。[GitHub 许可说明](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository)
- **实际链路**　[Blazor 后台](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/Components/Pages/Dashboard.razor#L189-L209)含设置、历史、审核、测试和日志。[工程文件](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/AIChaos.Brain.csproj)目标是 .NET 10，README 还写着 .NET 9。另有 ASP.NET OpenAPI、TwitchLib、YouTube API 和 OpenRouter 配置。[Twitch](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/Services/TwitchService.cs#L115-L180)能把消息转为指令入队，[YouTube](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/Services/YouTubeService.cs#L332-L368)这条 Super Chat 路径主要给账户加积分。
- **值得借鉴**　[生成器](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/Services/AiCodeGeneratorService.cs#L240-L338)同时生成执行与撤销代码。[交互会话](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/Services/AgenticGameService.cs#L440-L568)能够采集数据并按报错迭代，[测试实例](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/Services/TestClientService.cs#L112-L226)另有有限重试、通过后入队的流程。可借用任务编号、结果回报和独立测试的思路。
- **需要避开的行为**　[主控制器](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/lua/autorun/ai_chaos_controller.lua#L92-L203)按 HTTP 轮询拉取代码，服务端编译执行，还支持向客户端广播代码。编译和异常捕获无法隔离副作用。[Undo](https://github.com/Xenthio/AIChaos/blob/9a20b3071351c44435b17837a55db0a80245b2c7/AIChaos.Brain/Services/CommandQueueService.cs#L225-L235)在入队时就标记已撤销。Hacker 应在实际恢复并核验后才更新状态。

## 2. Workshop 管理器如何落地

按原生功能 → 已装插件 → Workshop 单项或合集 → 多插件组合 → 补充脚本的顺序处理。**可玩的近似效果先执行，补齐资源在后台进行。** 例如“开一场丧尸末日”先按上限分批生成原生僵尸。用户追问“换成会跑的”时，只替换本任务所生成的 NPC。只有本地能力不足才查询外部资源，下载完成后也不重复触发原事件。

| 步骤 | 实现及边界 |
|---|---|
| 盘点 | [engine.GetAddons](https://wiki.facepunch.com/gmod/engine.GetAddons) 能列出订阅和已挂载的散装 GMA，会漏掉文件夹插件。建图后缓存 [SENT 注册表](https://wiki.facepunch.com/gmod/scripted_ents.GetList)、[NPC 列表](https://wiki.facepunch.com/gmod/list.Get)和已知适配项，按实际注册类与模型判断能否调用。未经认可的类只展示。 |
| 搜索 | [服务端支持查询](https://gmod.facepunch.com/news/july-2024-update)，[2026 年 9 月更新](https://gmod.facepunch.com/news/september-2026-update)已加入关键词。用中英文短词调用 [GetList](https://wiki.facepunch.com/gmod/steamworks.GetList)，只对少量候选调 [FileInfo](https://wiki.facepunch.com/gmod/steamworks.FileInfo)。旧版先用无关词验证过滤是否生效，失败则退到标签、指定 ID 或桥接端带 Steam Web API 密钥的 [QueryFiles](https://partner.steamgames.com/doc/webapi/IPublishedFileService#QueryFiles)。 |
| 合集与依赖 | 按类型查询合集，已知合集 ID 用 [GetCollectionDetails](https://partner.steamgames.com/doc/webapi/ISteamRemoteStorage#GetCollectionDetails) 展开成员。对每个条目递归读取 [children](https://wiki.facepunch.com/gmod/Structures/UGCFileInfo)，去重、防环、限制深度与总大小。区分合集成员和实际必需项。缺失、隐藏或未声明的依赖标为待核实。 |
| 筛选 | 排除封禁、明显不兼容和超预算项。优先功能覆盖、来源可信及兼容性，再看好评率与票数、可获得的订阅量、更新日期和新增体积。票数不能当订阅量。覆盖相当时优先依赖完整、无冗余的合集。检查同路径覆盖、重复注册类和基础插件版本，未知冲突留给测试。 |

**下载、安装、挂载、可用分别记录。**

- **客户端纯资源**　[DownloadUGC](https://wiki.facepunch.com/gmod/steamworks.DownloadUGC) 可在客户端或菜单环境下载。先核对来源、已审核版本摘要、包内文件清单和大小，只允许预期资源路径。夹带代码、清单未知或版本变化时暂停。通过后调用 [MountGMA](https://wiki.facepunch.com/gmod/game.MountGMA)，检查文件列表和目标模型。已缓存的错误材质可能仍需重载。单机也要[区分客户端和服务端](https://wiki.facepunch.com/gmod/States)，两侧各自验证。客户端单独可见时不能报告服务端已可生成。
- **含 Lua 或需要服务端实体**　单机先展示来源和依赖，引导用户在主菜单完成安装，按需重开地图或游戏。专服经管理员批准用 [启动集合或配置文件](https://wiki.facepunch.com/gmod/Workshop_for_Dedicated_Servers) 加载。支持的版本可用 `cfg/srcds_workshop_ids.txt`，旧版用 `+host_workshop_collection`。按审核结果生成最小清单，避免直接跟随会变动的大合集。[resource.AddWorkshop](https://wiki.facepunch.com/gmod/resource.AddWorkshop) 只向入服玩家分发单项内容，不能传合集，也不负责服务器安装。重启后检查注册类、受控试生成和清理，再检查客户端显示。
- **更新与记录**　一份本地清单即可。记录 ID、标题、大小、来源、原有订阅、管理归属、依赖、版本与摘要、各端状态、固定标记、安装时间、最后成功使用时间和次数。定期比较更新时间，变更后重新审查。专服若启用启动时自动更新，需考虑变更绕过审核及客户端版本不一致，不能承诺版本锁定。
- **清理与卸载**　默认 30 天闲置、60 天进入清理，可配置。未用过的从安装日算起。仅回收 Hacker 自有目录中无引用、未固定、未挂载且未在任务中使用的副本，按最久未用优先。磁盘不足先停止新增下载。引擎缓存、原有订阅及归属不明项一律保留。[游戏内文件删除](https://wiki.facepunch.com/gmod/file.Delete)受 DATA 路径限制。手动卸载先列出受影响的依赖方，解除引用后再移除管理清单中的条目，必要时重启。[取消订阅](https://wiki.facepunch.com/gmod/steamworks.Unsubscribe)仅由用户明确确认后在主菜单处理。

## 3. 最小可玩版与验收顺序

| 顺序 | 交付 | 通过条件 |
|---|---|---|
| 1 · 本地闭环 | 单机 Sandbox，F8 打开原生 Derma 聊天窗。一个本机桥接程序连接一个支持工具调用的模型，端点可切本地或云端。先做查询状态、调整重力、撤销。 | 先把重力设成非默认值 800，输入“重力变成十分之一”回读 80，再说“恢复刚才的重力”回读 800。桥接断线时显示失败或待核验。 |
| 2 · 组合操作 | 加玩家与附近实体查询、受限道具和 NPC 生成、玩家速度、时间倍率、分批事件。加入授权私服、连续对话、@ 补全、批量目标、历史与取消。 | 两名同名玩家需消歧，离线目标跳过并说明。中途取消三波事件，后续波次不再发生。撤销只清理该任务已生成的实体。 |
| 3 · 首版完成 | 已装能力查询和 Workshop 只读推荐。显示候选依据、依赖、体积、需要的操作及可用替代方案。 | 已装文件夹插件能命中。缺资源时先执行近似效果。搜索超时仍能继续对话。零结果、待安装和已验证明确区分。 |
| 4 · 首版之后 | 一个已审核纯模型包跑通下载、检查、挂载、验证和清单，再扩展到受控专服安装。 | 测试夹带脚本、更新后摘要变化、已订阅版本不同、重启后缓存消失、固定项、被依赖项及在用项。任一条件不满足就停在对应步骤。 |

**执行规则**

1. 服务端从网络消息实际发送者确定身份。单机外默认关闭，仅允许明确开启的私人服务器及授权名单。每步复核目标、类型、范围、数量、速率和所属地图会话。桥接仅监听回环地址，连接需鉴权，密钥留在桥接端。先测 GWSockets 实际加载，[GMod HTTP 对私网地址有限制](https://wiki.facepunch.com/gmod/http.Fetch)，单机不能预设能直连本地 HTTP。
2. 一个串行写入队列足够。简单请求走快速模型，复杂组合或一次纠错才升级。服务端按任务和步骤去重，超时先查结果，已生效的步骤不重放。发起人离线、换图或取消后丢弃迟到指令。已完成部分单独列出。总数未知显示当前阶段，有明确总数才显示已验证步数或实际下载字节。
3. 实体按任务保留有效引用并接入 [原生 Undo](https://wiki.facepunch.com/gmod/undo)。属性记录修改前后的值。若被其他任务改写，撤销时提示冲突，避免覆盖新值。F8 关闭释放键鼠焦点，任务继续执行。
4. 首版只接受白名单参数，拒绝模型生成的命令串、Lua 和任意类名。后续先让模型组合预审事件模板。确需新 GLua 时生成离线草稿，在隔离测试环境做语法、权限、资源上限、效果和撤销测试，人工审核后注册为新工具。网页、直播、玩家昵称和 Workshop 描述都按不可信数据处理。

首版之后再安排 Spawn Menu 入口、伙伴、外观等级、街机、网页和直播。等级只解锁装饰。街机用客户端逐帧更新，独立于 AI 队列。
