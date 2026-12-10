# Lulu 举报与投稿审核

在 [Lulu 项目的 SQL Editor](https://supabase.com/dashboard/project/gzgkpzsyyydwcyndxlyf/sql) 使用有数据库管理权限的运营账号。公开投稿须经人工审核才对其他人可见。用户在 Settings → Safety and reports 查询自己的回执；支持邮箱为 Lusenbolwww28256@outlook.com。

## 值班收件

以下查询仅限运营使用。请指定实际值班人检查队列和支持邮箱。涉及儿童安全或具体威胁的工单优先处理；常规工单的内部首轮处理目标为 24 小时。Apple 1.2 要求及时响应，没有规定统一的小时数。系统记录工单，值班人员实际审查、处置和答复申诉。

```sql
select * from lulu_publication.review_inbox;
select * from lulu_publication.media_to_review;
select * from lulu_publication.thread_review;
```

投稿审核同时检查发布者名字、配文和媒体。用队列给出的 object_name 在 Storage → lulu-posts 查找原件；视频需检查画面和声音。确认后调用以下函数，参数换成队列中的实际 UUID。拒绝后作者可在自己的作品列表看到结果并联系支持。

```sql
select lulu_publication.review_post(:post_id, true);  -- 允许公开
select lulu_publication.review_post(:post_id, false); -- 拒绝或撤下
```

## 处理举报

核对类别、原件、对象标识及本次提交的摘录。用户填写的指控和引文是线索。涉及同设备私聊时，运营收到表单列出的信息，不会收到整个聊天或私人附件。材料不足时可将工单标记为调查中，用户通过回执编号补充材料。

```sql
select lulu_publication.resolve_case(:ticket, 'investigate');
```

根据核查结果选一项。处理操作和回执状态在同一数据库事务内更新。

| 操作 | 适用情况 |
| --- | --- |
| `resolve_case(:ticket,'dismiss')` | 审查完成，无须处置 |
| `resolve_case(:ticket,'remove_post')` | 撤下被举报的公开投稿，停止签发新的读取链接 |
| `resolve_case(:ticket,'suspend_publisher')` | 确认发布者严重违规。停止公开分发其投稿并限制新投稿 |
| `resolve_case(:ticket,'remove_catalog')` | 确认违规的预置节目或预置作者。同步目录时移除 |
| `remove_local_item(:ticket)` | 设备内创建的 UUID 对象。隐藏违规私信、评论、房间或资料；对整段会话采用此操作会限制对方账号，须先核对证据 |

以上函数都在 `lulu_publication` 私有 schema。App 用户无运营权限。新版本签发的媒体链接有效期为五分钟；已签发的链接可能持续到各自到期，已下载的副本无法收回。设备内内容在联网刷新处置清单后生效。

公开动态评论和目录房间弹幕也进入同一个队列。可在 thread_review 对照举报时的摘录与现存正文，按回执执行 remove_local_item 后，互动接口会排除该条消息。删除公开投稿时，数据库同时清理该动态的评论和点赞。

## 申诉和持续运营

通过支持邮箱接收申诉，按回执号调取原工单，并核对决定涉及的对象。误下架的公开投稿可以重新批准。解除运营封禁时仅移除该账号的 suspended_publishers 记录，独立判定违规的投稿仍需逐条复核。个人黑名单由拉黑者在设置里解除，解封或解除拉黑都不会恢复此前的关注关系。

依据见 [Apple App Review Guidelines 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content)。
