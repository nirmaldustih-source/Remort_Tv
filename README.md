# Remort TV

Flutter Android app for controlling a Telegram Live RTMP stream through a GitHub Actions FFmpeg worker.

## What it does
- Loads an editable M3U playlist and supports search and favourites.
- The app sends stream-control commands to the GitHub Actions worker; FFmpeg sends the selected authorized source to Telegram Live.
- Telegram RTMP Server URL and Stream Key are entered in the app Settings and stored in Android secure storage.
- The app encrypts those credentials with GitHub's repository public key before saving them as GitHub Actions secrets. They are never sent as workflow inputs.
- Player Enable starts a Telegram standby slate; selecting a channel switches the Telegram stream; OFF cancels the running worker.
- Optional auto-stop: 30 minutes, 1, 2 or 3 hours. The hosted runner has a hard six-hour job limit.
- The app does not play the TV video locally. The GitHub Actions runner performs the relay.

## One-time setup
1. Create a Telegram channel and start a Live Stream using the external RTMP/streaming-software option. Copy its RTMP Server URL and Stream Key.
2. Create a fine-grained GitHub token restricted to this repository with **Actions: Read and write** and **Secrets: Read and write** permissions.
3. In Remort TV → Settings, enter the Telegram Server URL, Stream Key, and comma-separated authorized source hostnames. Enter the GitHub token and save.
4. The app securely stores the RTMP details on the phone and uses GitHub's sealed-box encryption to sync them to repository Actions secrets: `TELEGRAM_RTMP_URL`, `TELEGRAM_STREAM_KEY`, and `AUTHORIZED_SOURCE_HOSTS`.
5. Turn Player Enable ON. The Telegram Live should receive the Remort TV standby slate. Select a channel to switch to that source. Turn OFF to cancel the worker.

After this one-time token setup, Telegram credentials can be changed and saved from the app; there is no need to open GitHub Settings manually.

## Authorized source restrictions
Only add hostnames for streams you own or have explicit permission to retransmit. The worker refuses a selected source unless its exact hostname appears in the authorized-host list. A public M3U playlist does not grant rebroadcast rights to its listed channels. Do not assume a channel is authorized just because it is publicly accessible.

The source URL is sent as a workflow-dispatch input and may be visible to repository collaborators in Actions metadata. Avoid URLs containing passwords, access tokens, or other credentials. Use only source URLs that do not embed private credentials.

## Security
Never paste the GitHub token or Telegram Stream Key into chat, commit them to source code, or put them in workflow inputs. Telegram credentials are encrypted client-side using GitHub's repository public key before the app sends them to the GitHub Secrets API. The GitHub token itself is kept in Android secure storage. Use a fine-grained token limited to this repository.

## Reliability
This is a personal relay setup, not a production streaming service. GitHub-hosted runners may start slowly, disconnect, reach the six-hour limit, or fail to decode a source. Telegram playback quality and buffering depend on the Telegram ingest and viewer connection; this worker sends one 360/720p-style encoded stream profile rather than a YouTube-style adaptive bitrate ladder.

## Telegram RTMP test
Open Actions → **Telegram RTMP Connection Test** and run a 60/120/180-second synthetic test pattern. It sends a generated test pattern, not a TV channel.

## Build
Open Actions → **Build Remort TV APK**. After a successful run, download the `remort-tv-release-apk` artifact or the GitHub Release APK.
