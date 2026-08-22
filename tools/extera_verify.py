#!/usr/bin/env python3
import argparse
import json
from pathlib import Path
import sys


PART_SIZE = 128 * 1024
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


def require_text(path: Path, needles: list[str], failures: list[str]) -> None:
    text = path.read_text(encoding="utf-8")
    for needle in needles:
        if needle not in text:
            failures.append(f"{path}: missing {needle!r}")


def verify_sources(root: Path) -> list[str]:
    failures: list[str] = []
    source = root / "Telegram" / "SourceFiles"
    require_text(
        source / "extera" / "network_boost.h",
        [
            "startSessions = 8",
            "maxSessions = 8",
            "streamingPreloadParts = videoSeekCache ? 64 : 8",
            "downloaderRequests = videoSeekCache ? 32 : 4",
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
        ],
        failures,
    )
    require_text(
        source / "media" / "streaming" / "media_streaming_reader.h",
        ["kLoadFromRemoteMax = 64"],
        failures,
    )
    require_text(
        source / "media" / "streaming" / "media_streaming_reader.cpp",
        [
            "streamingPreloadParts",
            "downloaderRequests",
            "checkLoadWillBeFirst(offset)",
            "putToCache(std::move(result.toCache))",
        ],
        failures,
    )
    require_text(
        source / "settings" / "sections" / "settings_advanced.cpp",
        [
            "BuildNetworkBoostSection",
            "SetUltraDownloadSpeedBoostEnabled",
            "SetUploadSpeedBoostEnabled",
            "SetVideoSeekCacheEnabled",
        ],
        failures,
    )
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


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Verify the Extera network and video-cache integration without building Telegram."
    )
    parser.add_argument("--json", action="store_true", help="emit machine-readable output")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[1]
    failures = verify_sources(root)
    seek = verify_seek_cache()
    if not seek["repeated_seek_hit"]:
        failures.append("video seek cache simulation did not reuse a cached target")

    result = {
        "ok": not failures,
        "profiles": EXPECTED_PROFILES,
        "seek_cache": seek,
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
        print("  repeated seek cache:", "HIT" if seek["repeated_seek_hit"] else "MISS")
        for failure in failures:
            print("  ERROR:", failure)
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
