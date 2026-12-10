# Lulu 素材交接

动态内容使用 Thingtill Org 的独立项目 [lulu-radio-studio](https://supabase.com/dashboard/project/gzgkpzsyyydwcyndxlyf)。App 从[在线节目目录](https://gzgkpzsyyydwcyndxlyf.supabase.co/storage/v1/object/public/lulu-media/lineup.json)读取四个栏目和 30 个节目。

| 素材 | App 入口 | 数量 |
| --- | --- | ---: |
| 展示图片 | 栏目头像、资料页、公开相册、照片节目及语音房封面 | 60 |
| 视频及对应首帧 | Live → 视频舞台或短片 → 播放器 | 24 对 |

原文件按 SHA-256 在私有 lulu-originals 桶逐项核验。同桶的 lineup.json 记录原始文件名和对象键。公开 lulu-media 桶提供显示版本、视频首帧与节目目录。固定 UI 和美术源文件另存于私有 lulu-native-assets 桶。App 通过 studio-ui-v1 在线获取 26 张界面图片和金币包配置。原生 App Icon 留在工程供 iOS 编译。文件来源、对象键、大小和哈希值见[部署记录](../docs/media-deployment.json)。
