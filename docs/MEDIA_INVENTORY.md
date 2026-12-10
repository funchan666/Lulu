# Lulu 素材清单

用户提供 60 张图片与 24 段视频，共 117,236,804 字节。84 个原件均以私有签名地址回读，逐个比对长度与 SHA-256。108 个公开媒体对象和节目目录已按 App 权限读取，24 段视频均验证 HTTP 206 分段响应。两个私有桶的抽样对象通过公共地址访问均被拒绝。

四个栏目 Room Tone、Streetlight、After Hours 与 Outside Tracks 各有 15 张相册图片，头像与头图从各自相册选取。24 段视频分为 3 个舞台和 21 个短片，各自引用实际首帧。另有 2 个语音房与 4 个照片节目。原有节目和栏目的稳定 ID 继续用于收藏与跳转。

逐项记录见[部署清单](media-deployment.json)。assets 按来源列出原文件与发布键，objects 记录每个回读对象，nativeSources 对应固定界面资源和设计文件。原生资源体积见[资源体积](SIZE_BUDGET.md)。

当前版本从 Supabase 的 studio-ui-v1 在线读取 26 张固定界面图片和 1 份金币商品配置。上述 27 个对象已用公开读取权限逐项回读并按 SHA-256 校验，清单列于 media-deployment.json 的 runtimeUIAndOffers。App 仅在内存中复用下载的界面图片。
