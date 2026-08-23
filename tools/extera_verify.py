#!/usr/bin/env python3
import argparse
import json
from pathlib import Path
import sys


PART_SIZE = 128 * 1024
SLICE_SIZE = 64 * PART_SIZE
EXPECTED_PROFILES = {
    "disabled": {
        "sessions": 1,
        "window_per_session": 4 * PART_SIZE,
        "total_in_flight": 4 * PART_SIZE,
        "stream_preload": 8 * PART_SIZE,
    },
    "fast": {
        "sessions": 2,
        "window_per_session": 16 * PART_SIZE,
        "total_in_flight": 32 * PART_SIZE,
        "stream_preload": 32 * PART_SIZE,
    },
    "ultra": {
        "sessions": 8,
        "window_per_session": 16 * PART_SIZE,
        "total_in_flight": 128 * PART_SIZE,
        "stream_preload": 64 * PART_SIZE,
    },
}
EXPECTED_UPLOAD_PROFILE = {
    "part_size": 512 * 1024,
    "sessions": 8,
    "window_per_session": 2 * 1024 * 1024,
    "total_in_flight": 16 * 1024 * 1024,
    "refill_interval_ms": 25,
    "startup": "confirmed_progressive",
}


def require_text(path: Path, needles: list[str], failures: list[str]) -> None:
    text = path.read_text(encoding="utf-8")
    for needle in needles:
        if needle not in text:
            failures.append(f"{path}: missing {needle!r}")


def verify_sources(root: Path) -> list[str]:
    failures: list[str] = []
    source = root / "Telegram" / "SourceFiles"
    reader_path = source / "media" / "streaming" / "media_streaming_reader.cpp"
    require_text(
        source / "extera" / "network_boost.h",
        [
            "startSessions = 8",
            "maxSessions = 8",
            "streamingPreloadParts = videoSeekCache ? 64 : 8",
            "downloaderRequests = videoSeekCache ? 32 : 4",
            "VisibleContentExportEnabled",
        ],
        failures,
    )
    require_text(
        source / "storage" / "download_manager_mtproto.cpp",
        [
            "Extera::RefreshNetworkBoostSettings();",
            "Extera::CurrentDownloadProfile()",
            "profile.maxWindowBytes",
            "profile.maxSessions",
        ],
        failures,
    )
    require_text(
        source / "storage" / "file_upload.cpp",
        [
            "Extera::UploadSpeedBoostEnabled()",
            "setPartSize(kDocumentUploadPartSize4)",
            "kBoostedMaxUploadPerSession = 2 * 1024 * 1024",
            "kBoostedUploadRequestInterval = crl::time(25)",
            "count == int(_dcIndicesWithFastRequests.size())",
            "Uploader: Boost session %1 of %2 is ready.",
            "if (Extera::UploadSpeedBoostEnabled())",
        ],
        failures,
    )
    upload_source = (source / "storage" / "file_upload.cpp").read_text(
        encoding="utf-8"
    )
    if "&& (Extera::UploadSpeedBoostEnabled()" in upload_source:
        failures.append("upload boost still opens all sessions before confirmation")
    require_text(
        source / "media" / "streaming" / "media_streaming_reader.h",
        ["kLoadFromRemoteMax = 64"],
        failures,
    )
    require_text(
        reader_path,
        [
            "streamingPreloadParts",
            "downloaderRequests",
            "checkLoadWillBeFirst(offset)",
            "putToCache(std::move(result.toCache))",
            "requestContinuousCacheParts()",
            "continuousProtectedSlices",
            "streamingOffsets",
            "_continuousCacheSlices",
            "_continuousCacheFull",
            "if (i->second == bytes)",
            "i->second = std::move(bytes)",
        ],
        failures,
    )
    reader = reader_path.read_text(encoding="utf-8")
    start_streaming = reader.split("void Reader::startStreaming()", 1)[-1].split(
        "void Reader::stopStreaming", 1
    )[0]
    header_done = reader.split("void Reader::headerDone()", 1)[-1].split(
        "int Reader::headerSize", 1
    )[0]
    if "startContinuousCache()" in start_streaming:
        failures.append("continuous cache starts before video header parsing finishes")
    if "startContinuousCache()" not in header_done:
        failures.append("continuous cache does not start after video header parsing finishes")
    require_text(
        source / "settings" / "sections" / "settings_advanced.cpp",
        [
            "BuildNetworkBoostSection",
            "BuildMediaViewerAppearanceSection",
            "SetUltraDownloadSpeedBoostEnabled",
            "SetUploadSpeedBoostEnabled",
            "SetVideoSeekCacheEnabled",
            "SetVisibleContentExportEnabled",
            "SetMediaViewerBackgroundOpacity",
            "setPseudoDiscrete(\n\t\t\t101",
        ],
        failures,
    )
    require_text(
        source / "extera" / "media_viewer_settings.h",
        [
            "kDefaultMediaViewerBackgroundOpacity = 92",
            "MediaViewerBackgroundOpacityChanges",
        ],
        failures,
    )
    require_text(
        source / "extera" / "media_viewer_settings.cpp",
        [
            '"extera_media_viewer_background_opacity"',
            "std::clamp(opacity, 0, 100)",
            "writePref<int>",
        ],
        failures,
    )
    require_text(
        source / "core" / "core_settings.cpp",
        [
            "Settings::readPrefImpl<int>",
            "Settings::writePrefImpl<int>",
            "QByteArray::number(value)",
        ],
        failures,
    )
    require_text(
        root / "Telegram" / "Resources" / "langs" / "lang.strings",
        [
            "Cache the full video while playing",
            "Opened videos download continuously to the media cache",
            "Save and copy visible content",
            "0% is fully transparent; fullscreen stays opaque",
        ],
        failures,
    )
    require_text(
        source / "history" / "view" / "history_view_context_menu.cpp",
        [
            "CanExportVisibleContent",
            "!item->isEphemeral() && !ItemHasTtl(item)",
            "Extera::VisibleContentExportEnabled()",
        ],
        failures,
    )
    require_text(
        source / "history" / "view" / "history_view_list_widget.cpp",
        [
            "CanExportVisibleContent(item)",
            "hasCopyRestriction(_selectedTextItem)",
        ],
        failures,
    )
    require_text(
        source / "history" / "history_inner_widget.cpp",
        [
            "!HistoryView::CanExportVisibleContent(item)",
            "hasCopyRestriction(_selectedTextItem)",
        ],
        failures,
    )
    require_text(
        source / "media" / "view" / "media_view_overlay_widget.cpp",
        [
            "if (Extera::VisibleContentExportEnabled())",
            "!HistoryView::CanExportVisibleContent(_message)",
            "Extera::MediaViewerBackgroundOpacityChanges(",
            "_fullscreen || _fullScreenVideo",
            "result.setAlpha",
        ],
        failures,
    )
    for renderer in (
        "media_view_overlay_raster.cpp",
        "media_view_overlay_opengl.cpp",
        "media_view_overlay_rhi.cpp",
    ):
        require_text(
            source / "media" / "view" / renderer,
            ["_owner->backgroundColor()"],
            failures,
        )
    require_text(
        source / "media" / "view" / "media_view_overlay_opengl.cpp",
        [
            "PremultiplyForTranslucentSurface",
            "(component * alpha + 127) / 255",
        ],
        failures,
    )
    require_text(
        source / "platform" / "win" / "overlay_widget_win.cpp",
        [
            "kDwmwaBorderColor = DWORD(34)",
            "kDwmColorNone = COLORREF(0xFFFFFFFE)",
            "DwmSetWindowAttribute",
        ],
        failures,
    )
    require_text(
        source / "media" / "view" / "media_view_overlay_widget.cpp",
        ["Platform::RemoveOverlayWindowBorder(_window)"],
        failures,
    )
    require_text(
        root / "tools" / "extera_build_debug.ps1",
        [
            "data_streaming.cpp.obj",
            "media_streaming_document.cpp.obj",
            "Reader layout changed",
            "lang_instance.cpp.obj",
            "Language keys changed",
            "Microsoft.VisualStudio.Component.VC.14.44.17.14.x86.x64",
            "EXTERA_PYTHON_EXE",
            "if not \"%errorlevel%\"==\"0\" exit /b 1",
        ],
        failures,
    )
    require_text(
        root / "build-windows.ps1",
        [
            "ExteraGram Windows one-stop Debug build",
            "Git.Git",
            "Python.Python.3.10",
            "Kitware.CMake",
            "Ninja-build.Ninja",
            "https://aka.ms/vs/18/stable/vs_buildtools.exe",
            "submodule update --init --recursive",
            "-AsSecureString",
            "-SkipConfigure",
        ],
        failures,
    )
    require_text(
        root / "README.md",
        [
            "# ExteraGram Windows",
            "## 一条龙本地编译",
            ".\\build-windows.ps1",
            "## 使用 GitHub Actions 编译",
            "## 能力边界",
        ],
        failures,
    )
    workflow_dir = root / ".github" / "workflows"
    workflows = sorted(path.name for path in workflow_dir.glob("*.yml"))
    if workflows != ["build-extera-windows.yml"]:
        failures.append(f"unexpected GitHub workflows: {workflows!r}")
    require_text(
        workflow_dir / "build-extera-windows.yml",
        [
            "workflow_dispatch:",
            "Windows x64 Debug",
            "TDESKTOP_API_ID",
            "TDESKTOP_API_HASH",
            ".\\build-windows.ps1 -SkipToolInstall",
            "ExteraGram-Windows-Debug",
        ],
        failures,
    )
    portable_build_text = "\n".join(
        (root / path).read_text(encoding="utf-8")
        for path in ["build-windows.ps1", "tools/extera_build_debug.ps1"]
    )
    for forbidden in [r"D:\VS2026BuildTools", r"C:\Users\33176"]:
        if forbidden in portable_build_text:
            failures.append(f"portable build scripts contain {forbidden!r}")
    return failures


def verify_seek_cache() -> dict[str, object]:
    cached_parts: set[int] = set()
    misses: list[int] = []
    hits: list[bool] = []
    seeks = [0, 64 * 1024 * 1024, 16 * 1024 * 1024, 64 * 1024 * 1024]
    preload_parts = EXPECTED_PROFILES["ultra"]["stream_preload"] // PART_SIZE
    for seek in seeks:
        first = seek // PART_SIZE
        hit = first in cached_parts
        hits.append(hit)
        if not hit:
            misses.append(seek)
        cached_parts.update(range(first, first + preload_parts))
    repeated_seek_hit = hits[-1]
    return {
        "seeks": seeks,
        "cache_hits": hits,
        "cache_misses": misses,
        "repeated_seek_hit": repeated_seek_hit,
        "cached_bytes": len(cached_parts) * PART_SIZE,
    }


def verify_continuous_cache() -> dict[str, object]:
    file_size = 768 * 1024 * 1024 + 3 * PART_SIZE
    total_parts = (file_size + PART_SIZE - 1) // PART_SIZE
    request_limit = 32
    cached_parts: set[int] = set()
    pending: list[int] = []
    open_slices: set[int] = set()
    slice_parts: dict[int, set[int]] = {}
    next_part = 0
    max_pending = 0
    max_open_slices = 0
    slices_written = 0

    while len(cached_parts) < total_parts:
        while len(pending) < request_limit and next_part < total_parts:
            slice_index = (next_part * PART_SIZE) // SLICE_SIZE
            if slice_index not in open_slices and len(open_slices) >= 2:
                break
            open_slices.add(slice_index)
            pending.append(next_part)
            next_part += 1
            max_pending = max(max_pending, len(pending))
            max_open_slices = max(max_open_slices, len(open_slices))

        if not pending:
            break
        part = pending.pop(0)
        cached_parts.add(part)
        slice_index = (part * PART_SIZE) // SLICE_SIZE
        parts = slice_parts.setdefault(slice_index, set())
        parts.add(part)
        slice_start = slice_index * (SLICE_SIZE // PART_SIZE)
        expected = min(SLICE_SIZE // PART_SIZE, total_parts - slice_start)
        if len(parts) == expected:
            slices_written += 1
            del slice_parts[slice_index]
            open_slices.remove(slice_index)

    final_seek_part = (file_size * 9 // 10) // PART_SIZE
    return {
        "file_bytes": file_size,
        "cached_bytes": min(len(cached_parts) * PART_SIZE, file_size),
        "slices_written": slices_written,
        "max_pending_requests": max_pending,
        "max_open_slices": max_open_slices,
        "final_seek_hit": final_seek_part in cached_parts,
        "complete": len(cached_parts) == total_parts,
    }


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Verify the Extera network and video-cache integration without building Telegram."
    )
    parser.add_argument("--json", action="store_true", help="emit machine-readable output")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[1]
    failures = verify_sources(root)
    seek = verify_seek_cache()
    continuous = verify_continuous_cache()
    if not seek["repeated_seek_hit"]:
        failures.append("video seek cache simulation did not reuse a cached target")
    if not continuous["complete"]:
        failures.append("continuous cache simulation did not cache the full video")
    if continuous["max_open_slices"] > 2:
        failures.append("continuous cache simulation exceeded the two-slice bound")
    if continuous["max_pending_requests"] > 32:
        failures.append("continuous cache simulation exceeded the request limit")
    if not continuous["final_seek_hit"]:
        failures.append("continuous cache simulation missed a late seek target")

    result = {
        "ok": not failures,
        "profiles": EXPECTED_PROFILES,
        "upload_profile": EXPECTED_UPLOAD_PROFILE,
        "seek_cache": seek,
        "continuous_cache": continuous,
        "failures": failures,
    }
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print("Extera Windows static verification:", "PASS" if result["ok"] else "FAIL")
        for name, profile in EXPECTED_PROFILES.items():
            in_flight = profile["total_in_flight"]
            in_flight_text = (
                f"{in_flight // (1024 * 1024)} MB"
                if in_flight >= 1024 * 1024
                else f"{in_flight // 1024} KB"
            )
            print(
                f"  {name:8} in-flight={in_flight_text} "
                f"stream-preload={profile['stream_preload'] // (1024 * 1024)} MB"
            )
        upload = EXPECTED_UPLOAD_PROFILE
        print(
            "  upload   in-flight="
            f"{upload['total_in_flight'] // (1024 * 1024)} MB "
            f"sessions={upload['sessions']} refill={upload['refill_interval_ms']} ms "
            "ramp=confirmed-progressive"
        )
        print("  repeated seek cache:", "HIT" if seek["repeated_seek_hit"] else "MISS")
        print(
            "  continuous cache:",
            "COMPLETE" if continuous["complete"] else "INCOMPLETE",
            f"({continuous['cached_bytes'] // (1024 * 1024)} MB, "
            f"open slices <= {continuous['max_open_slices']}, "
            f"requests <= {continuous['max_pending_requests']})",
        )
        for failure in failures:
            print("  ERROR:", failure)
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
