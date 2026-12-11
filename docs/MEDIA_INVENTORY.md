# Media inventory

The supplied collection contained 60 images and 24 videos totaling 117,236,804 bytes. All 84 originals were retrieved through signed private URLs and checked against their byte lengths and SHA-256 digests. The 108 public media objects and program catalog were read with app permissions. All 24 videos supported HTTP 206 range responses. Sample objects from both private buckets rejected public access.

Benji, Nina Park, lou and Sam R. each have 15 public album pictures. Their profile images and headers come from those albums. The 24 recordings supply three video stages and 21 short films with matching poster frames. The main catalog also includes two topic rooms and four photo programs. The separate voice-rooms-v1.json catalog adds four rooms. The six rooms feature six distinct hosts and ten guests. Four existing profiles host one room each. The remaining two hosts and ten guests are editorial characters with original Lulu portraits.

Lulu's Cloudflare media site serves the room lineups, editorial follow relationships, 12 additional portraits, six backing tracks and two studio guides. The Supabase workshop endpoint supplies AI writing examples. Saved items and navigation depend on the original stable program and creator IDs.

The [deployment manifest](media-deployment.json) records source filenames and deployed keys under `assets`, objects verified after upload under `objects`, and artwork from the deployment under `nativeSources`. Historical paths describe the release they came from. The Xcode project defines the resources in the current app.

App/Resources/Artwork.xcassets contains the app icon, navigation and control artwork, welcome illustrations, AI artwork and fallback covers. Coin pack definitions ship with the app. The manifest's `runtimeUIAndOffers` section documents an earlier remote deployment.
