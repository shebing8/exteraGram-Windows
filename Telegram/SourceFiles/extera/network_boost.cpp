/*
This file is part of Telegram Desktop,
the official desktop application for the Telegram messaging service.

For license and copyright information please follow this link:
https://github.com/telegramdesktop/tdesktop/blob/master/LEGAL
*/
#include "extera/network_boost.h"

#include "core/application.h"
#include "core/core_settings.h"

#include <atomic>
#include <string_view>

namespace Extera {
namespace {

constexpr auto kDownloadSpeedBoostKey = "extera_download_speed_boost";
constexpr auto kUltraDownloadSpeedBoostKey
	= "extera_ultra_download_speed_boost";
constexpr auto kUploadSpeedBoostKey = "extera_upload_speed_boost";
constexpr auto kVideoSeekCacheKey = "extera_video_seek_cache";
constexpr auto kVisibleContentExportKey = "extera_visible_content_export";

std::atomic<bool> DownloadSpeedBoost = true;
std::atomic<bool> UltraDownloadSpeedBoost = true;
std::atomic<bool> UploadSpeedBoost = true;
std::atomic<bool> VideoSeekCache = true;
std::atomic<bool> VisibleContentExport = true;

void Save(std::string_view key, bool value, std::atomic<bool> &target) {
	target.store(value, std::memory_order_release);
	Core::App().settings().writePref<bool>(key, value);
	Core::App().saveSettingsDelayed();
}

} // namespace

void RefreshNetworkBoostSettings() {
	auto &settings = Core::App().settings();
	DownloadSpeedBoost.store(
		settings.readPref<bool>(kDownloadSpeedBoostKey, true),
		std::memory_order_release);
	UltraDownloadSpeedBoost.store(
		settings.readPref<bool>(kUltraDownloadSpeedBoostKey, true),
		std::memory_order_release);
	UploadSpeedBoost.store(
		settings.readPref<bool>(kUploadSpeedBoostKey, true),
		std::memory_order_release);
	VideoSeekCache.store(
		settings.readPref<bool>(kVideoSeekCacheKey, true),
		std::memory_order_release);
	VisibleContentExport.store(
		settings.readPref<bool>(kVisibleContentExportKey, true),
		std::memory_order_release);
}

DownloadBoost DownloadBoostMode() {
	if (!DownloadSpeedBoost.load(std::memory_order_acquire)) {
		return DownloadBoost::Disabled;
	}
	return UltraDownloadSpeedBoost.load(std::memory_order_acquire)
		? DownloadBoost::Ultra
		: DownloadBoost::Fast;
}

DownloadProfile CurrentDownloadProfile() {
	return ProfileFor(DownloadBoostMode(), VideoSeekCacheEnabled());
}

bool UploadSpeedBoostEnabled() {
	return UploadSpeedBoost.load(std::memory_order_acquire);
}

bool VideoSeekCacheEnabled() {
	return VideoSeekCache.load(std::memory_order_acquire);
}

bool VisibleContentExportEnabled() {
	return VisibleContentExport.load(std::memory_order_acquire);
}

void SetDownloadSpeedBoostEnabled(bool enabled) {
	Save(kDownloadSpeedBoostKey, enabled, DownloadSpeedBoost);
}

void SetUltraDownloadSpeedBoostEnabled(bool enabled) {
	Save(kUltraDownloadSpeedBoostKey, enabled, UltraDownloadSpeedBoost);
}

void SetUploadSpeedBoostEnabled(bool enabled) {
	Save(kUploadSpeedBoostKey, enabled, UploadSpeedBoost);
}

void SetVideoSeekCacheEnabled(bool enabled) {
	Save(kVideoSeekCacheKey, enabled, VideoSeekCache);
}

void SetVisibleContentExportEnabled(bool enabled) {
	Save(kVisibleContentExportKey, enabled, VisibleContentExport);
}

} // namespace Extera
