# Lulu 素材交接

可以直接提供原文件和它们对应的人物或节目，保留原文件名即可。[lineup.json](lineup.json) 列出了正式接入时的对象键。需要增加人物或节目时，可按现有记录增加条目。

## 人物图与头像

| 人物槽位 | 方形头像 | 主页人物图 |
| --- | --- | --- |
| Ren Vale | `people/ren/avatar.jpg` | `people/ren/portrait.jpg` |
| Indi Moon | `people/indi/avatar.jpg` | `people/indi/portrait.jpg` |
| Sol Vega | `people/sol/avatar.jpg` | `people/sol/portrait.jpg` |
| Kit Lane | `people/kit/avatar.jpg` | `people/kit/portrait.jpg` |

头像用于节目作者行、聊天和关系页，按圆形裁切。主页人物图用于个人页顶部，可用带环境的半身图。两个位置目前显示陶瓷人像占位。姓名和简介可随素材一并替换。

## 视频、节目封面

| 节目 | 目录 | 所需内容 |
| --- | --- | --- |
| The velvet hour | `programs/velvet-hour/` | 视频舞台录像 `clip.mp4` 和对应首帧 `first.jpg` |
| Tape exchange | `programs/tape-exchange/` | 短片 `clip.mp4` 和对应首帧 `first.jpg` |
| Small hours | `programs/small-hours/` | 语音房封面 `cover.jpg` |
| The needle drop | `programs/needle-drop/` | 短片 `clip.mp4` 和对应首帧 `first.jpg` |
| The request line | `programs/request-line/` | 语音房封面 `cover.jpg` |
| Sleeve notes | `programs/last-sleeve/` | 可查看完整画面的照片 `cover.jpg` |

只提供视频原片即可，接入时从最终视频提取首帧。现有三个视频槽位都显示静态封面。用户自己在 App 中选取或拍摄的视频使用独立的本机文件和实际首帧。

## 接入位置

当前 [StudioConfiguration.json](../App/Resources/StudioConfiguration.json) 的 `mediaRoot` 留空，应用读取 [LineupPreview.json](../App/Resources/LineupPreview.json) 的版面样本。正式素材及存储目标确认后，按对象键上传到该项目的 Supabase 公开媒体目录，逐项回读后配置 `mediaRoot`。该地址对应包含 `lineup.json` 的目录，不带文件名、查询参数或凭证。目录中的媒体键均为相对路径。此模式下载失败时会显示缺失或重试状态。

目录还支持作者的可选 `gallery`、`age`、`gender`，以及房间的 `tags`、`goal`、`creditedSeats` 和 `replay`。公开相册使用相对图片键。署名席位记录使用 `number` 和 `hostID`，回放文字使用 `id`、`second`、`hostID` 和 `text`。人物 ID 必须来自同一目录。只在有真实授权记录时填写，原有清单可以继续使用。

需要展示已发布的榜单时，可在顶层 `standings` 提供 `group`、`hostID`、`stamps`。分类取 `all`、`stage` 或 `booth`，数量为非负整数。未提供时应用展示本机赠礼榜。

七档内购另在 StudioConfiguration 的 `offers[].productID` 中填写。它们与人物、视频素材相互独立。
