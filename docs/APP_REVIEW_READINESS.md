# Lulu 提审前核查 · 2026-12-11

本次按项目现有功能，检查了 41 份 Swift 源码、工程与权限清单、打包资源、站点和商店文案，并只读抽查当前公开的编辑内容。风险判断适用于这份工作区。苹果未公开 Framework 或 Assets.car 相似度阈值，专用开发者账号也不能单独证明产品的独特性。

| 条款 | 本次判断 | 依据与剩余风险 |
| --- | --- | --- |
| 4.3 重复应用 | 中等 | 此前的对照评估显示，动态、房间、消息和个人页仍与同类产品有较高重合度。Lulu 独有的三帧印样从视频取帧、标时码、排版到导出都可实际操作。AI 文案、换配色、改名字或单独使用一个账号，均不足以证明产品差异。应以实际编辑工具和使用结果呈现产品。 |
| 1.1.4 色情、招揽 | 抽查未发现明显露骨内容，持续内容仍需审核 | 核对 34 条公开配文和话题、4 份编辑作者资料、60 张相册图片、24 张封面，以及 24 段短片各三个时点的画面。未逐帧逐段审听，人物授权也无法由外观判断。公开投稿应在批准前检查原视频、音轨、配文和作者名。发现页已移除年龄和性别组合筛选，加入对露骨招揽文案的过滤。 |
| 1.2 用户生成内容 | 源码有过滤、举报、拉黑与处置路径，仍有运营依赖 | 新投稿在审核通过后才进入公共流。帖子、评论、房间等对象能提交举报，设置可查看回执和黑名单；数据库处置、申诉和联系人见运营手册。普通词库覆盖有限，评论和弹幕持续变化。本轮未用生产用户发帖或提交举报，也未核实值班人员实际响应时长。 |
| 2.5.19 隐藏或未说明的功能 | 扫描中未发现远程执行代码或审核专属功能开关 | Swift 原生页面承载功能，资料和媒体从服务器读取，金币档位固定随包，货币价格由 Apple 返回。协议网页有导航限制。新安装使用普通注册流程，互关与第一条私信均由使用者操作。审核备注还应说明 AI 服务商、金币计价及同设备私信范围。 |

依据查看 [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 和项目的[举报与审核操作手册](MODERATION.md)。编辑内容的授权记录、年龄分级、商店隐私披露、正式商品和支持邮箱的值班情况需由提交方据实确认。单靠静态扫描无法判定最终审核结果。

## 媒体权限

| 用户主动操作 | 第一次选择拒绝 | 已拒绝后，再次主动点同一类功能 |
| --- | --- | --- |
| 拍头像或照片 | 只申请相机，拒绝即结束 | 说明相机不可用，显示可选的 Open Settings |
| 录制带声音的视频 | 顺次请求必要的相机和麦克风，任一拒绝即结束 | 按已被拒绝的具体输入给出说明。由用户点按后才打开设置 |
| 互关私聊内预览自己 | 请求前置相机和麦克风；首次拒绝后关闭预览 | 显示不可用原因和可选的 Open Settings |
| 自建房批准后的 Take mic 或目录房 Check my mic | 仅请求麦克风；首次拒绝后回到房间 | 显示不可用原因和可选的 Open Settings |
| 选取照片、视频、印样素材 | 系统选择器仅交付用户选中的文件，取消即返回 | 仍使用系统选择器，无整库授权追问 |

系统限制状态只提供状态说明。相机不可用时仍能从相册选择。设置页的权限管理入口来自用户主动点按。核查依据见 [Apple 隐私交互规范](https://developer.apple.com/design/human-interface-guidelines/privacy) 与 [AVFoundation 采集授权](https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media)。

## 审核员可复现的产品流程

1. 从 Feed → Behind the clips → Frame press 或 Me → My posts → Frame press 选择自己的视频。点任一帧，调整 Earlier 或 Later，填写印样标题并点 Preview print。创作工具在设备上提取画面，预览免费。
2. 同一账号首次保存该文件的印样需确认 3 枚金币。余额不足时可访问钱包；已付过的同一视频文件可重新选帧、改标题并免费保存。打开应用内相册或系统分享面板查看 JPEG。印样不会自动发布。
3. Me → Wallet 可查看各项金币用途。AI Topics 向用户说明外部服务商和计费，成功保存建议收取 5 枚。个人印样、公开投稿、话题文字回复和互相关注后的同设备私信具有不同的可见范围，商店文案已分别说明。
4. 上架素材应展示当前版本的以上入口和产出。项目中的历史产品说明图是过往界面的记录；本轮没有把它们当作新版本运行证明。

## 工程和资源

- 业务模型区分创作者输入、建议内容、Apple 商品标识和到账金币。作品库与私有媒体共用 Lulu 的应用支持目录。
- 项目使用 App/Sources 与原生资源目录，无 lib 目录。随包图片位于 App/Resources/Artwork.xcassets。公开媒体地址及 Apple 商品标识沿用当前项目配置。
- Barlow Regular 用于正文，Barlow Semi Condensed Semibold 用于操作和分区，DM Serif Text Italic 用于展示标题。三种字形与授权文件随应用分发。Image 2 原创印样工作台插画也在随包资源内。见[资源体积](SIZE_BUDGET.md)。
- 工程静态核验覆盖所有 Swift 文件的语法、资源引用、plist、字体的 PostScript 名称、截图压缩包完整性和代码差异。App Review Preflight 未报阻断项，另有两条 App Store Connect 地区元数据提示。本轮未编译、未在模拟器或真机验证、未进行真实扣款，网站及商店资料修改尚未发布。

## 商店审核备注（英文，可随版本提交）

Lulu streams prerecorded films from our Supabase-hosted catalog and moderated user submissions through AVPlayer. Catalog updates supply media and text. The app has no third-party video URL importer, website downloader, remote feature selector, live audio/video broadcaster or live video-call service. Topic rooms accept written replies. Mutual followers sharing one iPhone can exchange prerecorded attachments in Chat. Video call setup, available from a mutual contact’s profile or Chat, previews your own picture and microphone level before connection. The catalog shows featured guest lineups. In a listed member-created room, a second account on the same installation can request a seat. Switch to the room owner to approve or decline, then return to the requester and choose Take mic. Catalog rooms offer a private mic check. Neither check records media or transmits it.

For virtual gifts, use two accounts on one installation. From the host account, list the host profile and a video stage with a recording. Sign in as the other account on that phone, open the stage and choose Room options → Give a stamp. The Wallet option spends the displayed number of coins and transfers the selected stamps to the host’s bag. Bag uses existing stamps. Topic rooms do not accept gifts. No money or wallet balance transfers between accounts, cash-outs, referral rewards or commissions are available.

To review messaging, create two ordinary accounts on one iPhone and enable profile discovery for both. Switch accounts in Settings → Saved accounts, follow each profile from the other account, then open Chat and send a message. Me → Wallet lists eight consumable coin packs. Tap View price on a pack to request that product through the original StoreKit API. If Apple returns the product, its purchase sheet shows the storefront price for confirmation. The same commerce path runs in review and distribution. Apple verifies signed transaction records before the purchasing account is credited. Check unfinished purchases retries delivery. AI Topics asks permission before sending the entered prompt to Groq and charges 5 coins for a saved result. Frame press costs 3 coins on the first saved print of a video file.

Before submitting the first purchase, confirm the Paid Apps Agreement is active, configure the product IDs and storefronts in App Store Connect, attach the first IAPs to this app version and supply working review credentials in App Review Information. Apple controls the review sandbox. [Apple’s review sandbox instructions](https://developer.apple.com/help/app-review/before-submitting-for-review/configure-in-app-purchases)
