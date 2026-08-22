#include "../Telegram/SourceFiles/extera/network_boost.h"

namespace {

constexpr auto Disabled = Extera::ProfileFor(
	Extera::DownloadBoost::Disabled,
	true);
constexpr auto Fast = Extera::ProfileFor(Extera::DownloadBoost::Fast, true);
constexpr auto Ultra = Extera::ProfileFor(Extera::DownloadBoost::Ultra, true);

static_assert(Disabled.startSessions == 1);
static_assert(Disabled.maxWindowBytes == 512 * 1024);
static_assert(Disabled.streamingPreloadParts == 8);
static_assert(Disabled.downloaderRequests == 4);

static_assert(Fast.startSessions == 2);
static_assert(Fast.maxWindowBytes * Fast.maxSessions == 4 * 1024 * 1024);
static_assert(Fast.streamingPreloadParts == 32);
static_assert(Fast.downloaderRequests == 16);

static_assert(Ultra.startSessions == 8);
static_assert(Ultra.maxWindowBytes * Ultra.maxSessions == 16 * 1024 * 1024);
static_assert(Ultra.streamingPreloadParts == 64);
static_assert(Ultra.downloaderRequests == 32);

} // namespace
