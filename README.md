 # Remort TV

Personal Flutter IPTV playlist browser and local stream player with a black-and-yellow UI.

## Features
- Editable M3U URL (default: https://iptv-org.github.io/iptv/index.m3u)
- Search, favourites and channel categories
- Local playback of HTTP(S) streams on Android
- ON/OFF switch locks/unlocks in-app channel controls
- Optional playback auto-stop: 30 minutes, 1, 2 or 3 hours
- Shortcut to a saved YouTube Live URL
- RTMP endpoint and stream-key fields saved using Android secure storage
- GitHub Actions workflow to run tests and build a release APK

## Streaming/security note
The app plays a channel locally. It does not rebroadcast to YouTube and is not a streaming relay; RTMP fields are saved for reference only. Private or unlisted visibility does not grant retransmission rights. Only use streams you are authorized to access. Never commit stream keys or access tokens.

## Build
Open Actions and select Build Remort TV APK after pushing. Download the remort-tv-release-apk artifact after a successful run.
