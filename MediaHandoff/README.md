# Lulu 素材交接

动态内容使用 Thingtill Org 的独立项目 [lulu-radio-studio](https://supabase.com/dashboard/project/gzgkpzsyyydwcyndxlyf)。App 从[在线节目目录](https://gzgkpzsyyydwcyndxlyf.supabase.co/storage/v1/object/public/lulu-media/lineup.json)读取四个栏目和 30 个节目，另从同桶的 voice-rooms-v1.json 读取 4 间主题语音房。

| 素材 | App 入口 | 数量 |
| --- | --- | ---: |
| 展示图片 | 栏目头像、资料页、公开相册、照片节目及语音房封面 | 60 |
| 视频及对应首帧 | Live → 视频舞台或短片 → 播放器 | 24 对 |

原文件按 SHA-256 在私有 lulu-originals 桶逐项核验。同桶的 lineup.json 记录原始文件名和对象键。公开 lulu-media 桶提供显示版本、视频首帧与节目目录。固定界面素材由 Xcode 资源目录随包发布。金币包由原生应用定义，价格从 Apple 获取。文件来源、对象键、大小和哈希值见[部署记录](../docs/media-deployment.json)。

房间阵容和栏目关系、12 张栏目人物头像、六段伴奏、曲目目录和工作室指南由独立的 Cloudflare Pages 项目 lulu-studio-media 提供。部署清单的 editorialMedia 字段记录这 21 个文件的完整路径、大小和 SHA-256。更新时先获取并校验当前整套文件，再替换需要更新的项目。部署目录应包含全部内容、设为 no-store 的 _headers，以及由 media-worker.js 复制而来的 _worker.js（处理伴奏的 HTTP 分段请求）。官网另行部署。
