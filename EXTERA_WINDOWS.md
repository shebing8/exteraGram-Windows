# Extera Windows transfer and streaming port

This branch is based on Telegram Desktop v7.0.9. It reimplements the ExteraGram
download and upload acceleration behaviour in Telegram Desktop's native MTProto
transfer stack.

## Runtime settings

Open `Settings > Advanced > Network acceleration`.

- Download acceleration enables the fast profile.
- Extreme download acceleration selects the ultra profile.
- Upload acceleration forces 512 KB upload parts.
- Cache video around the playback position keeps a larger forward window in
  Telegram Desktop's persistent big-file cache.

The defaults enable all four options. Changes are stored in Telegram Desktop's
generic preferences and do not require recompilation.

## Transfer profiles

| Profile | Sessions | Per-session window | Total in flight | Video preload |
| --- | ---: | ---: | ---: | ---: |
| Disabled | 1 | 512 KB | 512 KB | 1 MB |
| Fast | 2 | 2 MB | 4 MB | 4 MB |
| Ultra | 8 | 2 MB | 16 MB | 8 MB |

Telegram Desktop uses 128 KB MTProto parts. The total request windows match the
effective ExteraGram fast and ultra windows while remaining compatible with the
desktop streaming cache.

When playback requests a new offset, the existing reader resets request
priorities so the new progress-bar position is scheduled first. Downloaded
slices are written to the existing persistent cache and can be reused when the
user seeks back.

## Verification without compiling

Run:

```powershell
python tools/extera_verify.py
python tools/extera_verify.py --json
```

The verifier checks that the production source is wired to runtime profiles,
that upload boost uses 512 KB parts, that video prefetch and persistent caching
remain connected, and that a repeated seek reuses the simulated cache.

## Full build

A native `Telegram.exe` still requires the official Telegram Desktop Windows
toolchain, third-party libraries, and personal Telegram `api_id` / `api_hash`.
Perform a Debug build first. Do not use Release builds during feature tuning.

On the prepared development machine, configure and build Debug with:

```powershell
powershell -ExecutionPolicy Bypass -File tools/extera_build_debug.ps1
```

After the first build, source changes can be checked incrementally without
reconfiguring or rebuilding unchanged libraries:

```powershell
powershell -ExecutionPolicy Bypass -File tools/extera_build_debug.ps1 -SkipConfigure
```

The helper validates credentials from the local saved Telegram configuration
HTML without printing their values. The generated build tree is under `out/`
and is ignored by Git.
