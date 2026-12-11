# Submission review, 11 December 2026

The review covered 41 Swift source files, project and permission settings, bundled resources, the website, store copy and a read-only sample of the public catalog. The findings describe the workspace at the time of review. Apple publishes no framework or Assets.car similarity threshold. A dedicated developer account alone does not establish originality.

| Guideline | Finding | Evidence and limits |
| --- | --- | --- |
| 4.3 Spam | Moderate risk | The feed, rooms, messages and profile overlap with other social products. Frame press gives creators a distinct workflow from selecting and timing three frames to arranging and exporting a sheet. Show the tool and its output in the listing. Renaming features, changing colors, AI copy or using a separate account offers little evidence of differentiation. |
| 1.1.4 Objectionable content | No overtly explicit content found in the sample | The review covered 34 captions and topics, four editorial profiles, 60 album photos, 24 posters and three points in each of 24 recordings. It did not examine every frame or soundtrack or establish rights to the people depicted. Review the original media, audio, caption and publisher name before approving submissions. Discovery removed combined gender and age filters. Text moderation covers explicit solicitation. |
| 1.2 User-generated content | Controls exist and require an active moderation team | Public submissions require approval. Users can report posts, comments and rooms, block accounts, and view receipts in Settings. The operations guide covers enforcement and appeals. Phrase filters have limited coverage and replies change over time. This review did not submit content or reports as production users or verify actual response times. |
| 2.5.19 Hidden or undocumented features | No remote code execution or review-only switches found in the scan | Native views load profiles and media from the server. The app defines coin packs and obtains prices from Apple. Policy navigation is restricted. New installations use the ordinary registration flow. Users initiate follows and private messages. Disclose the AI provider, coin costs and same-device messaging scope in review notes. |

See the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) and [moderation guide](MODERATION.md). Confirm catalog rights, age rating, privacy disclosures, production products and support coverage before submission. A source review cannot determine Apple's decision.

## Media permissions

| User action | First refusal | Subsequent deliberate attempt with access denied |
| --- | --- | --- |
| Take a photo or profile picture | Request the camera and end the action on refusal. | Explain that the camera is unavailable and offer Open Settings. |
| Record video with sound | Request the camera and microphone as needed. Stop if either request is declined. | Identify the unavailable input. Open Settings only if the user chooses it. |
| Check video call setup with a mutual follower | Request camera and microphone access. Close setup on refusal. | Explain which input is unavailable and offer Open Settings. |
| Use Take mic in an approved seat or Check my mic in a catalog room | Request the microphone only and return to the room on refusal. | Explain the limitation and offer Open Settings. |
| Select a photo, video or source for a print | The system picker supplies only the chosen file. Cancel returns to the app. | Continue to use the system picker without requesting access to the entire library. |

For a system restriction, show the status. The photo library remains available if the camera is unavailable. Users can also choose permission management from Settings. See [Apple's privacy guidance](https://developer.apple.com/design/human-interface-guidelines/privacy) and [AVFoundation capture authorization](https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media).

## Review walkthrough

1. Open Frame press from Behind the clips in Feed or My posts in Me. Choose a video, select a frame, adjust it with Earlier or Later, enter a title and select Preview print. Frames are extracted on the device and previewing is free.
2. Confirm the 3-coin charge for the first saved print from a file. An insufficient balance leads to Wallet. With the same account and file, you can change the frames or title and save another print for free. View the JPEG in the album or share it using the system sheet. Saving does not publish it.
3. Check coin uses in Me, Wallet. AI Topics identifies the external provider and the 5-coin cost of a saved suggestion. Private prints, reviewed public posts, written room replies and same-device messages between mutual followers have different audiences.
4. Use current screens and output for the store listing. Historical product illustrations do not verify the current build.

## Engineering and resources

- Models distinguish creator input, generated suggestions, Apple product IDs and credited coins. The library and private media use Lulu's application support directory.
- Native Swift files are in App/Sources and bundled artwork is in App/Resources/Artwork.xcassets. The project configuration identifies the public media service and Apple products.
- Barlow Regular is used for body text, Barlow Semi Condensed Semibold for actions and sections, and DM Serif Text Italic for display headings. The fonts, licenses and original Frame press workbench illustration ship with the app.
- At the time of the preflight, static checks covered Swift syntax, asset references, property lists, font PostScript names, the screenshot archive and the diff. The preflight reported two regional metadata notices and no blockers. That check did not build the app, run it on a simulator or device, or make a purchase. Website and store changes were unpublished at that point.

## App Review notes

Lulu streams prerecorded films from our Supabase-hosted catalog and moderated user submissions through AVPlayer. Catalog updates supply media and text. The app has no third-party video URL importer, website downloader, remote feature selector, live audio/video broadcaster or live video-call service. Topic rooms accept written replies. Mutual followers sharing one iPhone can exchange prerecorded attachments in Chat. Video call setup, available from a mutual contact’s profile or Chat, previews your own picture and microphone level before connection. The catalog shows featured guest lineups. In a listed member-created room, a second account on the same installation can request a seat. Switch to the room owner to approve or decline, then return to the requester and choose Take mic. Catalog rooms offer a private mic check. Neither check records media or transmits it.

Wallet offers eight optional consumable Studio coin packs. Tap View price on a pack to see the price from Apple before confirming a purchase. To try stamp gifting, use two accounts on one iPhone. With the first account, list your profile and a video stage with a recording. With the second account, open that stage and choose Room options, then Give a stamp. Choose Wallet to spend the displayed coin amount or Bag to send a stamp you already own. The host receives the stamp in their collection. It has no cash value and cannot be redeemed for coins. Topic rooms do not accept gifts.

To review messaging, create two ordinary accounts on one iPhone and enable profile discovery for both. Switch accounts in Settings → Saved accounts, follow each profile from the other account, then open Chat and send a message. The same commerce path runs in review and distribution. Apple verifies signed transaction records before the purchasing account is credited. Check unfinished purchases retries delivery. AI Topics asks permission before sending the entered prompt to Groq and charges 5 coins for a saved result. Frame press costs 3 coins on the first saved print of a video file.

Before submitting the first purchase, confirm the Paid Apps Agreement is active, configure the product IDs and storefronts in App Store Connect, attach the first IAPs to this app version and supply working review credentials in App Review Information. Apple controls the review sandbox. [Apple’s review sandbox instructions](https://developer.apple.com/help/app-review/before-submitting-for-review/configure-in-app-purchases)
