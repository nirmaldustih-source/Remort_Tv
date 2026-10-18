# Remort TV

Flutter Android remote control for a YouTube Live stream worker, using a black-and-yellow UI.

## What it does
- Loads an editable M3U playlist (default: https://iptv-org.github.io/iptv/index.m3u)
- Searches channels and supports favourites
- Player Enable ON starts a YouTube standby slate; selecting a channel requests the worker to switch to that HTTP(S) source
- The video is sent from a GitHub Actions runner, not played inside the phone app
- Closing or uninstalling the app does not stop an already-running Actions job
- OFF cancels the active stream job
- Optional stream auto-stop: 30 minutes, 1, 2 or 3 hours
- The hosted runner has a hard six-hour job limit
- The app saves the GitHub token using Android secure storage; it is not committed to the repository
- The launcher icon no longer draws an extra outer square

## One-time setup
1. In YouTube Studio, create/open your live stream and copy its RTMPS server URL and stream key.
2. In this repository, open Settings → Secrets and variables → Actions. Add:
   - `YOUTUBE_RTMPS_URL`: the YouTube RTMPS server URL, e.g. the server URL shown by YouTube Studio, not the stream key.
   - `YOUTUBE_STREAM_KEY`: the separate stream key from YouTube Studio.
   - `AUTHORIZED_SOURCE_HOSTS`: comma-separated hostnames of streams you own or are explicitly authorized to retransmit (hostnames only, e.g. `media.example.com,cdn.example.com`). Stream mode refuses URLs whose host is not listed.
3. Create a fine-grained GitHub personal access token limited to this repository, with **Actions: Read and write** permission.
4. In Remort TV → Settings → GitHub Remote Control, enter owner `nirmaldustih-source`, repository `Remort_Tv`, and the token. Save settings.
5. Enter the viewer/watch URL in the YouTube Live link field if you want the app's shortcut button.
6. Turn Player Enable ON. The stream worker should show the Remort TV standby slate. Select a channel to ask the worker to connect to it. Turn OFF to cancel the worker.

## Safety and reliability
Only relay content that you own or have explicit permission to retransmit. Private/unlisted YouTube visibility does not grant retransmission rights. The default public IPTV playlist contains sources with different operators and rights; do not assume every listed channel is authorized for rebroadcast.

Do not put the GitHub token or stream key in source code, app assets, workflow inputs, or chat. Store the stream key and RTMPS URL only in GitHub Actions secrets. The source-host allowlist is an explicit guardrail, not proof of ownership or broadcast rights; list only domains you are entitled to retransmit. Avoid channel URLs that contain passwords or access tokens. The repository is public, so treat stream source URLs as potentially visible to repository readers.

This is a personal remote-control setup, not a production broadcasting service. GitHub-hosted runners can start slowly, disconnect, reach the six-hour cap, or have sources that FFmpeg cannot decode. YouTube can show reconnect/loading behavior while a channel switch starts a new runner job. CI can verify that the APK compiles, but an actual YouTube Live test still requires configuring the two repository secrets and using a permitted source.

## Build
Open Actions and select **Build Remort TV APK**. After a successful run, download the `remort-tv-release-apk` artifact.
