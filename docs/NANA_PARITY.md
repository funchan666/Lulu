# Lulu 与 Nana 页面、功能对照

## 当前五个主页面（2026-12-10）

| Lulu | 对照 Nana 的布局 | Lulu 的实现 |
| --- | --- | --- |
| Feed | WaterlineWelcomeView 的主推荐和内容分区 | 顶部铺满视频封面，搜索和发布叠放在封面上，下方按双列浏览动态。 |
| Rooms | HarborGatheringView 的搜索、分类和房间目录 | 搜索和筛选紧接标题，房间封面上标出麦位数。 |
| AI Topics | Nana 的四栏导航没有独立 AI Tab | Lulu 保留独立入口，主推字幕创作，并列出短视频分镜和聊天提问两个工具。 |
| Chat | WarmThreadsView 的快捷入口、联系人和会话 | 搜索和快捷入口下直接显示最近会话，联系人排在会话之后。 |
| Me | YourShoreView 的身份、统计、钱包和活动入口 | 资料与统计集中在一张卡片，钱包与签到位于操作列表上方。 |

本轮调整了首页轮播与错落视频卡、语音房拼图卡、AI 专题原创插图、消息和个人中心，并取消原生页面标题及底栏文字。下图记录的是本轮改版前的五个页面。[查看上一版五页合图](../Screenshots/Redesign-iPhone-18-Pro/Overview.jpg)

## 早期功能对照记录

以下表格记录同级 Nana 工程本地提交 `bfb4a0c` 的源码对照结果，保留当时的入口名称。「已有」表示核对时 Lulu 已有该流程，「补齐」表示随后补上了实现。

## 启动与账号

| Nana 页面或操作 | Lulu 入口 | 对照结果 |
| --- | --- | --- |
| 启动加载、恢复会话、登出后返回入口 | 启动、Me → Settings | 已有。恢复 Keychain 身份后打开该账号的资料、草稿和钱包。切号重新创建导航栈。 |
| 欢迎页、邮箱登录、邮箱注册 | 欢迎页 → Sign in with email / Create an account | 补齐。两种操作分别处理。登录输错邮箱不会建立新账号，注册校验两次密码，支持显示密码、清空和返回。 |
| Apple 登录、协议同意和文档 | 欢迎页 → Terms / Privacy | 按当前要求移除 Apple 登录，保留协议同意、在线加载、失败重试和随包说明。 |
| 首次资料补全 | 首次进入 Live → Set up your profile | 补齐。可选择头像、昵称、地区、兴趣和个人详情，也可跳过。以后从 Me 继续；已有账号不会被要求重新填写。 |
| 首次钱包赠礼 | Me → Wallet → Welcome credit | 补齐。每个账号可主动领一次 12 枚 Lulu 体验币。领取后写入账本和活动消息。 |

Nana 参照：[入口协调](../../Nana/NanaHarbor/Features/AccountAccess/NanaEntryCoordinator.swift)、[注册与登录](../../Nana/NanaHarbor/Features/AccountAccess/NanaCredentialAccessView.swift)、[首次资料](../../Nana/NanaHarbor/Features/AccountAccess/NanaProfileCompletionView.swift)。Lulu 实现见 [认证入口](../App/Sources/Access/AccessCover.swift)、[身份存储](../App/Sources/Access/IdentityKeyring.swift) 和 [资料编辑](../App/Sources/Studio/Profiles.swift)。

## 首页、发现与内容详情

| Nana 页面或操作 | Lulu 入口 | 对照结果 |
| --- | --- | --- |
| 四个主入口、推荐流与关注流 | Live / Rooms / Messages / Me | 已有。每个标签保有自己的导航路径。补齐 Live 题材筛选及随内容更新的作者入口。 |
| 焦点房间轮播 | Live 顶部封面 | 补齐。最多三个房间，一次展示一张封面。可以滑动、前后翻页、关闭自动轮换。读屏、减弱动态效果及后台状态会暂停轮换。 |
| 创作者推荐、主页与聊天 | Live 作者行 → 头像或 Chat | 补齐直达作者和会话。作者来自当前可见节目；关注、屏蔽和筛选会改变列表。 |
| 综合搜索、人物、房间、帖子 | Live / Rooms 的搜索，Messages → Find people or rooms | 补齐帖子和短片分类，搜索标题、简介、标签和作者。房间结果覆盖语音房和视频舞台。 |
| 筛选编辑、重置、应用和取消 | Search → Filters | 补齐地区、语言、性别、年龄上下限和年龄段。应用后影响该账号的搜索及房间发现。取消保留原选择。帖子按文字匹配。本机用户须主动同意才能用年龄或性别被筛到。 |
| 人气、直播房、语音房榜单和规则 | Live / Rooms / Messages → Rankings | 补齐三类榜单、个人名次、规则和作者跳转。本机榜按赠礼回执计数。目录提供正式榜单时可另选 Published。个人排练排行仍在 My listening chart。 |
| 短片详情及全屏播放 | 短片或录像舞台 → Full screen | 补齐全屏入口、播放暂停、拖动进度、时间、静音、完整画面/填充、系统分享、作者和讨论入口。没有片源时显示封面，只分享节目介绍。 |
| 图文帖子详情、图片原图 | Search → Posts 或 Live → 照片节目 | 已有图片与正文、喜欢、收藏和查看大图。补齐讨论详情、作者屏蔽。 |
| 评论列表、输入、点赞、举报及拉黑 | 节目或全屏短片 → Discussion | 补齐独立讨论、输入草稿、逐条点赞、作者主页和屏蔽。自己写的评论可以修改或删除。举报别人的评论会隐藏该条并保存原因。 |

Nana 参照：[首页](../../Nana/NanaHarbor/Features/Home/WaterlineWelcomeView.swift)、[发现与图文](../../Nana/NanaHarbor/Features/Home/NanaDiscoveryViews.swift)、[视频](../../Nana/NanaHarbor/Features/Home/NanaVideoDetailView.swift)、[评论](../../Nana/NanaHarbor/Features/Home/NanaPostDiscussionViews.swift)、[榜单](../../Nana/NanaHarbor/Shared/Components/NanaLiveComponents.swift)。Lulu 实现见 [首页](../App/Sources/Directory/DiscoveryPages.swift)、[筛选与榜单](../App/Sources/Directory/BrowseTools.swift)、[短片播放器](../App/Sources/Media/ScreeningRoom.swift) 和 [讨论](../App/Sources/Booths/ProgramDiscussion.swift)。

## 房间、舞台与创建

| Nana 页面或操作 | Lulu 入口 | 对照结果 |
| --- | --- | --- |
| 语音房列表、分类、关注、更多房间 | Rooms → 题材 / Following / All rooms | 补齐关注房间和可搜索的房间目录。房内切换时排除当前房间，返回键回到进入房间前的位置。 |
| 创建语音房 | Rooms → 加号 | 补齐目标访问数、多标签、3/6/9/12 麦位，兼容 Lulu 原有的座位数。房间标题、介绍、封面和可见性一起保存。 |
| 创建视频舞台、保存待用设置 | Live → 加号 → Video stage | 补齐完整草稿，重进可取回封面或本机录像、席位、目标、标签及可见性。创建后媒体归入新舞台。 |
| 房主资料、关注、观众、麦位 | 房间 → 房主 / Room options → Room audience | 补齐观众详情。本机访问记录列出可见资料；可打开已署名座位的资料，空位可以试坐。目标访问数单独显示。 |
| 房间聊天、快捷发言和分享 | Room chat / Room options → Share room | 补齐独立于节目评论的房内消息、快捷短语与系统分享。发送写入该房间记录，分享内容是房名和简介。 |
| 录像活动与回放 | 有记录的节目 → Replay notes | 补齐时间码、署名、随播放器时间出现的回放文字和完整记录。正式目录可提供回放和座位数据；本目录不生成观众发言或礼物。 |
| 房内赠礼排行、房间热度 | Room options → Room activity | 补齐礼物流水、送礼人排序、访问人数和房间访问排行。赠礼回执、访问和消息均取自本机实际操作。 |
| 连麦排队、准备、计时、取消和退出 | Room options → Mic rehearsal | 补齐本机排队、轮到自己后的计时、麦克风及镜头排练提示。可主动结束，离开房间或进入后台会结束排练。没有远端接通。 |
| 点歌、播放/暂停、音量、静音、停止 | 房间 → Booth music | 补齐六个可试听的原创短伴奏，按需生成至可清理缓存；也可导入自己的音频。播放跟随共享播放器，中断或离房会暂停或停止。 |
| 选择礼物、数量、扣费、回执 | Room options → Give a stamp | 补齐背包/钱包来源、数量、费用预览、缺额提示和确认。送给可见本机房主会一起更新双方库存及记录；给目录作者的赠礼只计入本机房间。 |
| 房间举报、拉黑、换房、确认离开 | 节目页与 Room options | 补齐房内屏蔽、换房、离房确认。举报和屏蔽会更新当前账号可见内容。 |
| 节目排练与投稿 | Make a running order / Live → 加号 → Studio post | Lulu 已有的独立流程。可排练和保存完成历史，或将照片、影片和文案保存至私人投稿箱。 |

Nana 参照：[语音房目录及创建](../../Nana/NanaHarbor/Features/Gather/HarborGatheringView.swift)、[舞台创建](../../Nana/NanaHarbor/Features/Home/NanaLiveCreationView.swift)、[房内面板](../../Nana/NanaHarbor/Features/Home/NanaLiveRoomView.swift)、[连麦](../../Nana/NanaHarbor/Features/Home/NanaVoiceConnectionView.swift)、[伴奏](../../Nana/NanaHarbor/Features/Home/NanaRoomMusicView.swift)、[回放活动](../../Nana/NanaHarbor/Features/Home/NanaRoomReplayActivityView.swift)。Lulu 实现见 [创建与伴奏](../App/Sources/Booths/BoothStudio.swift)、[房间详情](../App/Sources/Booths/ProgramPage.swift)、[房内操作](../App/Sources/Booths/RoomDesk.swift) 和 [回放文字](../App/Sources/Booths/ReplayNotes.swift)。

## 消息、通话与相册

| Nana 页面或操作 | Lulu 入口 | 对照结果 |
| --- | --- | --- |
| 消息首页、搜索和快捷入口 | Messages | 补齐按人名或正文搜索会话，直达发现、榜单、活动、通讯录和相册。Friends’ rooms 可进入互关者公开的房间。 |
| 清理聊天列表、单个会话管理 | Messages → Manage | 补齐单选、多选、选择全部可见会话、标为已读和确认清理。仅隐藏本账号列表项，原消息和草稿保留；从资料重开可读历史，新消息使列表项再次出现。 |
| 通知列表、正文、已读与清理 | Messages → Activity / Studio news | 补齐活动详情、单条或全部已读、确认清理，以及两篇可阅读的产品指南。活动记录有真实来源。 |
| 好友与新关注者 | Connections → Friends / New | 补齐新关注者分类和本机通话准备次数。互关、已关注、关注者按本机关系读取。 |
| 一对一聊天、附件、快捷回复 | 资料页或 Messages → 会话 | 补齐常用短语、表情文本、发送前附件预览、会话统计、举报和屏蔽。账号草稿、文字和媒体消息、互关校验已有。 |
| 通话等待、摄像头与结束 | 会话 → Voice call / Video call | 补齐切换前后摄像头、开关预览和本机准备记录。保留权限提示、可拖动小窗、重试、取消、超时和后台清理。不会生成接通时长或未接来电。 |
| 私人相册、管理与照片预览 | Messages → Photo album 或 Me → Photo album | 补齐按日期分组、多选/全选、确认批量移除和单张前后翻阅。旧照片归入 Earlier photos，仅移除当前账号选中的相册副本。 |

Nana 参照：[消息、好友与相册](../../Nana/NanaHarbor/Features/Inbox/WarmThreadsView.swift)、[等待与摄像头](../../Nana/NanaHarbor/Features/Inbox/NanaVideoCallView.swift)。Lulu 实现见 [消息与会话](../App/Sources/Correspondence/Letters.swift)、[消息详情](../App/Sources/Correspondence/BulletinPage.swift)、[通话等待](../App/Sources/Correspondence/WaitingCall.swift) 和 [私人相册](../App/Sources/Studio/PrivateMediaPages.swift)。

## 个人页、钱包与设置

| Nana 页面或操作 | Lulu 入口 | 对照结果 |
| --- | --- | --- |
| 作者主页、作品与公开相册 | 作者头像 → Profile / Public photos | 补齐作品分类、公开相册缩略图、翻页、逐张喜欢、关注和屏蔽。公开素材来自人物资料和已列出节目封面。私人相册不进入此页。 |
| 个人资料、关系和编辑 | Me → Edit profile / Connections | 补齐日期选择、兴趣快捷项、语言、性别选择、资料筛选授权。昵称、简介、头像、地区和关系管理已有。 |
| 钱包、商品包、说明和交易记录 | Me → Wallet / Open ledger | 补齐钱包指南和可选赠币明细字段。Lulu 的八档金币按本项目印章价格独立配置，购买按钮显示 StoreKit 返回的本地价格。 |
| 商店与背包 | Me → Stamp shop / Stamp bag | 补齐独立背包、免费及付费印章、数量和购买确认。商店和房间使用同一账户库存与账本。 |
| 签到日历和规则 | Me → Check-in journal | 补齐按月翻阅、回到本月、签到日期和规则说明。每天一次，沿用 Lulu 每次 5 枚币的奖励。 |
| 成长等级详情 | Me → Listening level | 补齐进度、距离下一级的次数及签到/排练入口。沿用每五次签到或完成排练升一级的规则。 |
| 意见反馈 | Settings → Feedback drafts | 补齐反馈分类、草稿恢复和按主题保存。反馈保存在当前账号。 |
| 隐私、黑名单和社区规则 | Settings → Privacy controls / Blocked people / Community rules | 补齐余额遮蔽、邮箱遮蔽、轮播偏好、设备权限入口、举报资料恢复。既有拉黑和解除拉黑保留。 |
| 通知权限和每日提醒 | Settings → Notifications | 补齐系统授权、状态、设置入口、开关和每日当地时间 20:00 的提醒。退出或切号时按账号撤销、恢复计划。 |
| 关于、协议、安全与账号切换 | Settings → About Lulu / Account security / Accounts on this device | 补齐版本号、邮箱显隐、已有账号选择和重新认证。退出与删除账号仍需确认。 |
| 存储用量、缓存清理 | Settings → Storage | 补齐当前账号媒体用量、可重建音频缓存用量和确认清理。清理只删除可重新生成的伴奏，保留作品、消息、钱包和草稿。 |

Nana 参照：[作者、钱包、签到和设置](../../Nana/NanaHarbor/Features/Profile/YourShoreView.swift)、[金币与赠礼](../../Nana/NanaHarbor/Shared/Commerce/NanaCoinStore.swift)。Lulu 实现见 [公开相册](../App/Sources/Studio/PublicPictures.swift)、[商店与背包](../App/Sources/Wallet/WalletPages.swift)、[签到日历](../App/Sources/Studio/JournalMonth.swift)、[设置](../App/Sources/Studio/SettingsDetails.swift) 和 [通知](../App/Sources/Studio/StudioReminder.swift)。

## 实际交付条件

- 60 张图片进入四个栏目相册、头像和封面，24 段视频进入舞台或短片。目录由 Lulu 独立项目在线提供。[素材交接](../MediaHandoff/README.md)
- Nana 的自动欢迎粉丝、循环模拟发言和样例礼物不作为 Lulu 的真实活动。Lulu 已有实际关注、排练、聊天和赠礼这四种本机数据来源。跨设备消息、线上举报投递、实时音视频及商店支付仍需各自的正式服务或配置。[本机数据模型](../App/Sources/Studio/StudioRecords.swift)
- UI 采用自适应青色色板，首页以视频动态为主。新操作集中在二级页、可展开的选项或系统授权页。马甲包、Duo、UI Taste 和 Impeccable 用于约束功能范围、容器自适应、信息层级与交互密度。
- 静态核对覆盖四个根页面、38 个导航目的地，另有独立的全屏播放器和交互面板。38 个 Swift 文件全部归入 Lulu target，19 组图片与图标、一个颜色资源、共享 Scheme、权限配置和八个金币包的商品 ID 已核对。按照项目约定，本轮未执行编译、静态分析器、测试、模拟器或真机验证。
