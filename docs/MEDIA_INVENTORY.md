# 素材清单

本次收到的正式视频、人物图和头像均为零。依照用户要求，四个作者和六个节目以占位状态交付。正式目录预留四张头像、四张人物图、三段视频及六张节目图片，三张节目图片将从对应视频首帧生成。逐项名称、对象键和使用入口见 [素材交接表](../MediaHandoff/README.md)。

两张项目原创母图分别用于唱片、耳机、卡带、话筒、通用人像、启动标志，以及平面导航图标。制作方式为 Garden / Image 2 宿主原生生成。源图保存在 assets/brand/Sleeve-plates.png 和 assets/navigation/Dial-marks.png。已查看母图与分切后的导航图标。原始文件未列入 App target。

运行时固定视觉使用 Asset Catalog 中的四张物件封面、一张通用人像、一个启动标志、一个 AppIcon 和十二个透明图标。AppIcon 是 1024 × 1024 RGB PNG。封面和人像为独立 JPEG。控件使用原创线稿的透明通道，色彩由选中状态提供。逐项文件与页面引用见 [原创资产计划](../assets/brand/original-asset-plan.json)。

DM Serif Text Italic 随包附带 SIL Open Font License。字体只用于标题。[字体项目](https://github.com/google/fonts/tree/main/ofl/dmseriftext)

当前没有 Storage 目标、上传对象或回读校验值。提供正式素材后可使用交接目录中的清单。用户自选的头像、相册、消息附件和投稿在该设备按账号分别保存。需要分发的预置内容通过明确的 HTTPS 存储根目录读取。[Supabase 公共媒体读取约定](https://supabase.com/docs/guides/storage/serving/downloads)
