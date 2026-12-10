# 工程与数据

工程为 SwiftUI iPhone App，构建设置使用 Swift 5 语言模式。本机 SDK 模块接口标记 Apple Swift 6.4.2，Xcode 配置文件标记 27.2，iPhoneOS SDK 为 27.2。XcodeGen 2.44.1 生成共享工程。最低版本为 iOS 17，以支持双参数 onChange、NavigationStack、原生照片选择和 StoreKit 2。项目仅使用 Apple 系统框架。

目录、身份、业务记录、播放与支付分别由 LineupDesk、AccessDesk、StudioLibrary、PlaybackDesk、CoinCounter 管理。每个主入口维护自己的 NavigationStack 路径。账号切换重置该账号的导航树，容器尺寸变化只重排控件。照片和视频选择使用 PHPicker 与系统相机。受保护文件按账户归属保存，头像、作品或附件元数据写入失败时清理新复制的文件。

StoreKit 先取得系统验证结果，再用 appAccountToken 定位购买账户，以交易 ID 幂等写入账本，写入成功后 finish。启动时监听交易更新并读取未完成交易，已入账的重复投递不会重复增加余额，退款保留反向流水。消费品已消耗的余额保存在当前设备。[Apple 未完成交易](https://developer.apple.com/documentation/storekit/transaction/unfinished)

Duo 扩展按经核对的 27.2 SDK 选择编译标志，运行在 iOS 27.1 及以上时读取系统栏偏好、容器边距、活动折叠和遮挡区域。在其他工具链配置和较早系统使用常规安全区与容器尺寸。导航、输入、播放、购买及排练状态不依赖屏幕尺寸。已核对本机接口声明与 Apple 文档。开合、横竖、左右侧栏、键盘、摄像头和真实点按尚未进行设备验收。[Apple Duo 适配指南](https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo) · [局部保留区域](https://developer.apple.com/documentation/swiftui/geometryproxy/reservedregions%28kind%3Aoptions%3Alayoutdirectionbehavior%3A%29)

每日提醒使用 UserNotifications。用户同意后建立重复的日历触发器，切号只管理 Lulu 签到提醒的标识。系统权限状态及实际投递仍待设备验证。[Apple 本地通知](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)

当前项目没有云端编译配置。单应用清单里的 GitHub 可见性和 main 分支是将来建仓时的偏好，现有本地仓库在 master。本次没有远程仓库操作。
