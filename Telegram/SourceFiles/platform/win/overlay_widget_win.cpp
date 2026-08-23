/*
This file is part of Telegram Desktop,
the official desktop application for the Telegram messaging service.

For license and copyright information please follow this link:
https://github.com/telegramdesktop/tdesktop/blob/master/LEGAL
*/
#include "platform/platform_overlay_widget.h"

#include "ui/widgets/rp_window.h"

#include <dwmapi.h>
#include <windows.h>

namespace Platform {

void RemoveOverlayWindowBorder(not_null<Ui::RpWindow*> window) {
	constexpr auto kDwmwaBorderColor = DWORD(34);
	constexpr auto kDwmColorNone = COLORREF(0xFFFFFFFE);
	const auto handle = reinterpret_cast<HWND>(window->winId());
	DwmSetWindowAttribute(
		handle,
		kDwmwaBorderColor,
		&kDwmColorNone,
		sizeof(kDwmColorNone));
}

} // namespace Platform
