/*
This file is part of Telegram Desktop,
the official desktop application for the Telegram messaging service.

For license and copyright information please follow this link:
https://github.com/telegramdesktop/tdesktop/blob/master/LEGAL
*/
#include "extera/media_viewer_settings.h"

#include "core/application.h"
#include "core/core_settings.h"
#include "rpl/event_stream.h"

#include <algorithm>
#include <atomic>

namespace Extera {
namespace {

constexpr auto kMediaViewerBackgroundOpacityKey
	= "extera_media_viewer_background_opacity";

std::atomic<int> BackgroundOpacity = kDefaultMediaViewerBackgroundOpacity;

rpl::event_stream<int> &BackgroundOpacityChanges() {
	static auto result = rpl::event_stream<int>();
	return result;
}

[[nodiscard]] int ClampOpacity(int opacity) {
	return std::clamp(opacity, 0, 100);
}

} // namespace

void RefreshMediaViewerSettings() {
	const auto saved = Core::App().settings().readPref<int>(
		kMediaViewerBackgroundOpacityKey,
		kDefaultMediaViewerBackgroundOpacity);
	BackgroundOpacity.store(ClampOpacity(saved), std::memory_order_release);
}

int MediaViewerBackgroundOpacity() {
	return BackgroundOpacity.load(std::memory_order_acquire);
}

rpl::producer<int> MediaViewerBackgroundOpacityChanges() {
	return BackgroundOpacityChanges().events();
}

void SetMediaViewerBackgroundOpacity(int opacity) {
	opacity = ClampOpacity(opacity);
	if (BackgroundOpacity.exchange(
			opacity,
			std::memory_order_acq_rel) == opacity) {
		return;
	}
	Core::App().settings().writePref<int>(
		kMediaViewerBackgroundOpacityKey,
		opacity);
	Core::App().saveSettingsDelayed();
	BackgroundOpacityChanges().fire_copy(opacity);
}

} // namespace Extera
