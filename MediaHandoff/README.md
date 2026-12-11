# Media deployment

Lulu uses the [lulu-radio-studio Supabase project](https://supabase.com/dashboard/project/gzgkpzsyyydwcyndxlyf) in Thingtill Org. The [program catalog](https://gzgkpzsyyydwcyndxlyf.supabase.co/storage/v1/object/public/lulu-media/lineup.json) supplies four creator profiles and 30 programs. The same bucket serves four additional topic rooms in voice-rooms-v1.json.

| Media | Where it appears | Quantity |
| --- | --- | ---: |
| Pictures | Profile pictures, headers, public albums, photo posts and room covers | 60 |
| Videos with matching poster frames | Recorded video stages and short-film playback | 24 pairs |

Each original in the private lulu-originals bucket was verified by SHA-256. Its lineup.json records original filenames and storage keys. The public lulu-media bucket serves display copies, posters and program data. Interface artwork and coin pack definitions ship with the app. Apple supplies purchase prices. See the [deployment manifest](../docs/media-deployment.json) for filenames, keys, sizes and hashes.

The separate lulu-studio-media Cloudflare Pages project serves room lineups and creator relationships, 12 portraits, six backing tracks, a track catalog and the studio guides. The manifest's editorialMedia section records all 21 paths, sizes and hashes. Before updating it, retrieve and verify the existing deployment, then replace the intended files. Deploy the full set along with the no-store _headers and a copy of media-worker.js named _worker.js for audio range requests. Deploy the public website separately.
