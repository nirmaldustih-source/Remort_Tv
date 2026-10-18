# Remort TV

A personal Flutter IPTV playlist browser and local stream player.

## Current scope
- Editable M3U playlist URL (default: https://iptv-org.github.io/iptv/index.m3u)
- Searchable channel list and favourites
- Local HTTP(S) stream playback on the Android device
- Optional playback auto-stop: 30 minutes, 1, 2 or 3 hours
- Saved YouTube Live link shortcut
- Sensitive RTMP endpoint / stream-key fields should use Android secure storage
- GitHub Actions will test and build a release APK

## Important streaming limits
This app is a local playlist player. It does not rebroadcast IPTV to YouTube and does not act as a streaming relay. Private/unlisted visibility does not grant retransmission rights. Only play and transmit streams that you are authorized to use. Never commit stream keys or access tokens.

## Build
The GitHub Actions workflow should run on pushes to the main branch and allow manual dispatch. A successful build uploads a release APK artifact.
