# Post moderation and reports

Use an operations account with database administration access in the [Lulu SQL Editor](https://supabase.com/dashboard/project/gzgkpzsyyydwcyndxlyf/sql). A public submission becomes visible to others after manual approval. Users can check their receipts under Settings, Safety and reports. The support address is Lusenbolwww28256@outlook.com.

## Review queue

Assign a moderator to the queue and the support inbox. Prioritize child safety and specific threats. Lulu's internal target for the first response to routine cases is 24 hours. Apple guideline 1.2 requires timely responses. A moderator must investigate, take action and respond to appeals.

```sql
select * from lulu_publication.review_inbox;
select * from lulu_publication.media_to_review;
select * from lulu_publication.thread_review;
```

Review the publisher name, caption and media together. Look up the original using the queue's object_name in the lulu-posts Storage bucket. Check both video and audio. Substitute the actual post UUID from the queue. Choose true to approve, or false to reject or withdraw. Authors can see a rejection in their post list and contact support.

```sql
select lulu_publication.review_post(:post_id, true);
select lulu_publication.review_post(:post_id, false);
```

## Investigate reports

Check the category, source, object ID and submitted excerpt. Verify allegations against available evidence. For private conversations on one installation, the operator receives only the material disclosed in the report form. If more information is needed, mark the case under investigation and ask the reporter to quote the receipt number.

```sql
select lulu_publication.resolve_case(:ticket, 'investigate');
```

Choose the action supported by the evidence. The action and receipt status update in one transaction.

| Action | Effect and circumstances |
| --- | --- |
| `resolve_case(:ticket,'dismiss')` | Close a reviewed report that requires no further action. |
| `resolve_case(:ticket,'remove_post')` | Withdraw the reported submission and stop issuing read links. |
| `resolve_case(:ticket,'suspend_publisher')` | For a confirmed serious violation, stop public distribution and restrict new submissions. |
| `resolve_case(:ticket,'remove_catalog')` | Remove a confirmed offending editorial program or creator at catalog sync. |
| `remove_local_item(:ticket)` | Hide an offending device-created message, comment, room or profile identified by UUID. Applying this to an entire conversation restricts the other account. Verify the evidence first. |

These functions belong to the private lulu_publication schema. App users have no administrative access. New signed media links last five minutes. Existing links can work until expiry, and a downloaded copy cannot be recalled. Device-created content reflects moderation decisions after the next online refresh.

Public post comments and catalog room replies use the same queue. Use thread_review to compare the reported excerpt with the current text. Once remove_local_item is applied to the ticket, the interaction endpoint excludes the message. Removing a public post also removes its comments and likes from the database.

## Appeals

Handle appeals through the support inbox. Locate the case by receipt number and verify the affected object. A wrongly withdrawn public post can be approved again. To lift a publisher suspension, remove only that account's suspended_publishers record. Review independently rejected posts individually. Users manage personal blocks in Settings. Lifting a suspension or a block does not restore past follows.

[Apple App Review Guidelines, section 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content)
