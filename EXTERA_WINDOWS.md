# Extera Windows transfer and streaming port

This branch is based on Telegram Desktop v7.0.9. It reimplements the ExteraGram
download and upload acceleration behaviour in Telegram Desktop's native MTProto
transfer stack.

## Runtime settings

Open `Settings > Advanced > Network acceleration`.

- Download acceleration enables the fast profile.
- Extreme download acceleration selects the ultra profile.
- Upload acceleration uses 512 KB parts, progressively opens up to eight upload
  sessions after confirmed data delivery, and keeps up to 16 MB in flight with
  a 25 ms refill cadence.
- Cache video around the playback position continuously downloads an opened
  video into Telegram Desktop's persistent big-file cache until it is complete.
- Save and copy visible content restores native save, download, image-copy, and
  text-copy actions for media and messages already delivered to this account.

Open `Settings > Advanced > Windowed media background` for the continuous
0-100% photo and video viewer background slider. Zero is fully transparent;
native-window fullscreen and video fullscreen retain their original opaque
backgrounds. The default 92% matches Telegram Desktop's existing `#EB` alpha.
The OpenGL clear color is alpha-premultiplied so 0% produces true transparent
black instead of leaking the `#22` background RGB as a light gray veil.
On Windows, the media viewer also disables the DWM border color so no one-pixel
frame remains around a fully transparent viewer background.

The defaults enable all five network/export options. The viewer opacity and
switch changes are stored in Telegram Desktop's generic preferences, apply at
runtime, and do not require recompilation.

Visible-content export covers photos, files, GIFs, videos, voice messages,
round videos, and stories currently available to the signed-in account. It
uses Telegram Desktop's native MTProto downloader and therefore also benefits
from the selected acceleration profile. Ephemeral and TTL media remain
protected. Content that the server no longer supplies cannot be reconstructed
by the client.

## Transfer profiles

| Profile | Sessions | Per-session window | Total in flight | Video preload |
| --- | ---: | ---: | ---: | ---: |
| Disabled | 1 | 512 KB | 512 KB | 1 MB |
| Fast | 2 | 2 MB | 4 MB | 4 MB |
| Ultra | 8 | 2 MB | 16 MB | 8 MB |

The accelerated upload profile likewise uses up to 8 sessions with a 2 MB
window per session (16 MB total). It starts with one session and adds another
only after every active session has delivered data, preventing new connection
authorisation from blocking the whole upload. Unlike the original adaptive
logic, high latency alone does not prevent acceleration. Disabling upload
acceleration restores Telegram Desktop's original 1 MB per-session window and
latency-based session ramp-up.

Telegram Desktop uses 128 KB MTProto parts. The total request windows match the
effective ExteraGram fast and ultra windows while remaining compatible with the
desktop streaming cache.

When playback requests a new offset, the reader resets request priorities so
the new progress-bar position is scheduled first. In parallel, the continuous
cacher keeps the selected profile's request window full until the whole video
is cached. It holds at most two 8 MB slices at a time, writes completed slices
to disk, and reads those slices first on later progress-bar seeks. Pausing keeps
the cache job active; closing the stream stops outstanding cache requests.

The complete-video cache is limited by Telegram Desktop's configured media
cache size. Set that limit above the size of videos that must remain fully
seekable offline.

## Verification without compiling

Run:

```powershell
python tools/extera_verify.py
python tools/extera_verify.py --json
```

The verifier checks that the production source is wired to runtime profiles,
that upload boost uses 512 KB parts plus the 8-session/16 MB request window,
that persistent continuous caching and the windowed-viewer opacity preference
remain connected, and that a simulated 768 MB long video is cached completely
while staying within the two-slice memory and 32-request bounds.

## Full build

A native `Telegram.exe` still requires the official Telegram Desktop Windows
toolchain, third-party libraries, and personal Telegram `api_id` / `api_hash`.
Those large dependencies are downloaded on demand and are not committed to this
repository.

From a recursive Git clone, run the one-stop Debug builder:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build-windows.ps1
```

It detects or installs the supported toolchain, initializes submodules, runs
Telegram Desktop's official Windows dependency preparation, prompts for API
credentials without storing them, configures the project, and builds the x64
Debug executable.

After the first build, source changes can be checked incrementally without
preparing dependencies or reconfiguring unchanged libraries:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build-windows.ps1 -Incremental
```

The lower-level `tools/extera_build_debug.ps1` remains available for prepared
machines and CI. It discovers Visual Studio and Python automatically and accepts
credentials through parameters, environment variables, or a saved Telegram
configuration HTML. The generated build tree is under `out/` and is ignored by
Git.
