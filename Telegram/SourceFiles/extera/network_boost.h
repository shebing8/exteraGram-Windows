/*
This file is part of Telegram Desktop,
the official desktop application for the Telegram messaging service.

For license and copyright information please follow this link:
https://github.com/telegramdesktop/tdesktop/blob/master/LEGAL
*/
#pragma once

namespace Extera {

enum class DownloadBoost {
	Disabled,
	Fast,
	Ultra,
};

struct DownloadProfile {
	int startSessions = 1;
	int maxSessions = 1;
	int startWindowBytes = 0;
	int maxWindowBytes = 0;
	int streamingPreloadParts = 8;
	int downloaderRequests = 4;
};

[[nodiscard]] constexpr DownloadProfile ProfileFor(
		DownloadBoost boost,
		bool videoSeekCache) {
	constexpr auto kPartSize = 128 * 1024;
	constexpr auto kNormalWindow = 4 * kPartSize;
	constexpr auto kBoostWindow = 16 * kPartSize;

	switch (boost) {
	case DownloadBoost::Disabled:
		return {
			.startSessions = 1,
			.maxSessions = 1,
			.startWindowBytes = kNormalWindow,
			.maxWindowBytes = kNormalWindow,
			.streamingPreloadParts = 8,
			.downloaderRequests = 4,
		};
	case DownloadBoost::Fast:
		return {
			.startSessions = 2,
			.maxSessions = 2,
			.startWindowBytes = kBoostWindow,
			.maxWindowBytes = kBoostWindow,
			.streamingPreloadParts = videoSeekCache ? 32 : 8,
			.downloaderRequests = videoSeekCache ? 16 : 4,
		};
	case DownloadBoost::Ultra:
		return {
			.startSessions = 8,
			.maxSessions = 8,
			.startWindowBytes = kBoostWindow,
			.maxWindowBytes = kBoostWindow,
			.streamingPreloadParts = videoSeekCache ? 64 : 8,
			.downloaderRequests = videoSeekCache ? 32 : 4,
		};
	}
	return {};
}

void RefreshNetworkBoostSettings();

[[nodiscard]] DownloadBoost DownloadBoostMode();
[[nodiscard]] DownloadProfile CurrentDownloadProfile();
[[nodiscard]] bool UploadSpeedBoostEnabled();
[[nodiscard]] bool VideoSeekCacheEnabled();
[[nodiscard]] bool VisibleContentExportEnabled();

void SetDownloadSpeedBoostEnabled(bool enabled);
void SetUltraDownloadSpeedBoostEnabled(bool enabled);
void SetUploadSpeedBoostEnabled(bool enabled);
void SetVideoSeekCacheEnabled(bool enabled);
void SetVisibleContentExportEnabled(bool enabled);

} // namespace Extera
