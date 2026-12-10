# Lulu

Lulu 是原生 iPhone 夜间房间应用。首页浏览节目和短片，Rooms 进入语音房，Messages 接续对话，Me 保存串场单、个人作品与收藏。界面沿用 Nana 的英文入口，采用单张主封面、平面列表和杏色操作提示。

双击 [Lulu.xcodeproj](Lulu.xcodeproj) 即可打开工程。共享 Scheme 为 Lulu，最低系统为 iOS 17。工程配置来源是 [project.yml](project.yml)。当前 Bundle ID 暂定为 `com.funchan666.lulu`。

- [与 Nana 的逐页对照](docs/NANA_PARITY.md) 列出各入口、补齐的操作及仍需正式服务的部分。
- [素材交接和替换表](MediaHandoff/README.md) 标明每张头像、人物图、节目封面和视频对应的位置。
- [商业与媒体配置](App/Resources/StudioConfiguration.json) 集中保存正式商品 ID、公开媒体目录地址和协议链接。钱包包含用户提供的七个商品和一个新增的消耗型金币包。
- [功能与交付边界](docs/DEVELOPMENT_REQUIREMENTS.md) 记录本机账号、云端节目目录、房间排练及上线依赖。
