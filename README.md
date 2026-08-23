# ExteraGram Windows

基于 Telegram Desktop v7.0.9 的 Windows 原生客户端，重点增强大文件传输、长视频缓存和当前账号可见媒体的保存能力。

本项目不是网页下载器，也不是套壳程序。所有下载、上传、缓存和播放仍使用 Telegram Desktop 原生 MTProto、媒体缓存与播放器。

## 直接下载

- [下载最新版 Windows EXE](https://github.com/shebing8/exteraGram-Windows/releases/latest)
- 当前发布的是便于排错的 64 位 Debug 版本，无需安装，直接运行 `Telegram.exe`。

仓库是私人仓库时，下载者必须登录被授权的 GitHub 账号。

## 新增功能

打开 `设置 > 高级 > 网络加速`，可以分别控制以下功能：

- **下载加速**：使用 4 MB 并发请求窗口。
- **极大下载加速**：使用 8 个会话和 16 MB 并发请求窗口。
- **上传加速**：确认已有数据成功送达后，逐步扩展到 8 个上传会话和 16 MB 请求窗口，避免启动阶段卡死。
- **播放时完整缓存视频**：视频打开后持续下载到 Telegram 媒体缓存，暂停播放时也继续，直到视频完整缓存或窗口关闭。
- **拖动进度条优先下载**：新点击的位置优先请求；已经缓存的位置直接复用，减少反复拖动卡顿。
- **保存和复制可见内容**：恢复当前账号已经收到并仍能访问的图片、视频、GIF、文件、语音、圆形视频、故事、文字和图片复制入口。
- **无级媒体背景透明度**：在 `设置 > 高级 > 窗口媒体背景` 用 0–100% 滑块调节图片和视频窗口背景；0% 完全透明，全屏仍保持不透明。

五个功能开关默认开启，窗口媒体背景默认 92%。修改后立即生效并保存，不需要重新编译。

## 使用说明

1. 下载 Release 中的 EXE，或按下文自行编译。
2. 启动 `Telegram.exe` 并登录 Telegram。
3. 打开 `设置 > 高级 > 网络加速` 检查五个功能开关；需要透明媒体窗口时，在同页的 `窗口媒体背景` 调节滑块。
4. 播放长视频时保持媒体窗口打开，程序会持续把视频写入 Telegram 自带缓存。
5. 如果希望完整视频长期可拖动播放，请把 Telegram 的媒体缓存上限设置得大于视频文件本身。
6. 清理 Telegram 媒体缓存会删除这些缓存切片；主动“另存为”的文件不受媒体缓存清理影响。

## 一条龙本地编译

### 需要准备

- 64 位 Windows 10 或 Windows 11。
- 稳定网络和足够的磁盘空间。首次准备 Telegram Desktop 第三方库会下载并编译大量内容。
- 一个可以访问本私人仓库的 GitHub 账号。
- 自己的 Telegram `api_id` 和 `api_hash`，可从 [my.telegram.org](https://my.telegram.org) 获取。

仓库不包含 Visual Studio、Python、CMake、Ninja、Telegram 第三方库或私人 API 凭据。一条龙脚本会检测这些组件，在缺少时下载官方安装程序，并调用 Telegram Desktop 官方依赖准备脚本。

### 第一次编译

不要使用 GitHub 的 “Download ZIP”，因为 ZIP 不包含子模块所需的提交信息。打开 PowerShell，运行：

```powershell
git clone --recursive https://github.com/shebing8/exteraGram-Windows.git
cd exteraGram-Windows
powershell -NoProfile -ExecutionPolicy Bypass -File .\build-windows.ps1
```

脚本会依次完成：

1. 检查 Git、Python 3.10、CMake、Ninja 和 Visual Studio 2026 Build Tools。
2. 缺少普通工具时通过 `winget` 安装；缺少 Visual Studio 时使用微软官方 Build Tools 安装器。
3. 初始化所有 Git 子模块。
4. 在仓库同级目录创建 `Libraries` 和 `ThirdParty`，下载并准备官方依赖。
5. 安全提示输入个人 `api_id` 和 `api_hash`；输入值只在当前构建进程中使用，不写入仓库。
6. 配置并编译 64 位 Debug 版本。

完成后的软件位于：

```text
out\Debug\Telegram.exe
```

安装 Visual Studio 后如果脚本提示需要重启，只需重启 Windows，再执行同一条命令。依赖准备过程带缓存，不会每次全部重来。

### 后续增量编译

修改源码后运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build-windows.ps1 -Incremental
```

该命令跳过依赖准备和 CMake 重新配置，只编译发生变化的模块。构建脚本还会检查媒体读取器布局和语言键数量，自动补编译容易被 Windows 增量依赖漏掉的少量文件。

### 只准备依赖

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build-windows.ps1 -PrepareOnly
```

如果电脑由管理员提前配置好了所有工具，可增加 `-SkipToolInstall`，禁止脚本安装软件。

## 使用 GitHub Actions 编译

不想在本机准备工具时，可以让自己的 GitHub Actions 构建：

1. 在仓库 `Settings > Secrets and variables > Actions` 中添加：
   - `TDESKTOP_API_ID`
   - `TDESKTOP_API_HASH`
2. 打开 `Actions > Build ExteraGram Windows`。
3. 点击 `Run workflow`。
4. 构建完成后，在运行页面的 `Artifacts` 下载 `ExteraGram-Windows-Debug`。

Actions 只构建 Windows x64 Debug，不再运行与本项目无关的 macOS、Linux、Snap、Winget 和上游维护工作流。

## 无需编译的功能验证

修改传输或缓存逻辑后，可以先运行快速验证器：

```powershell
python tools\extera_verify.py
python tools\extera_verify.py --json
```

它会检查下载/上传窗口、上传会话渐进扩展、拖动缓存命中、媒体背景透明度接线，以及 768 MB 长视频完整缓存模型。验证器不能代替最终启动和实际账号测试，但通常可以在编译前发现接线错误。

## 能力边界

- 只能保存 Telegram 已经向当前登录账号提供的内容。
- 账号无权访问、服务器已经删除、已经过期且本地没有数据的媒体无法从客户端恢复。
- 阅后即焚、一次性媒体和 TTL 媒体仍保持保护。
- Telegram 原样转发由服务器校验，本项目没有伪造“转发自”信息。下载后作为新文件重新发送与原样转发不是同一功能。
- 完整视频缓存受 Telegram 设置中的媒体缓存容量和清理策略约束。

## 项目结构

- [`EXTERA_WINDOWS.md`](EXTERA_WINDOWS.md)：传输窗口、上传调度和连续缓存的技术说明。
- [`build-windows.ps1`](build-windows.ps1)：新电脑一条龙准备与 Debug 构建入口。
- [`tools/extera_build_debug.ps1`](tools/extera_build_debug.ps1)：可移植的配置和增量构建实现。
- [`tools/extera_verify.py`](tools/extera_verify.py)：无需编译的功能验证器。
- [`docs/building-win.md`](docs/building-win.md)：Telegram Desktop 上游手动构建说明。

## 隐私与凭据

- 不要把 `api_id`、`api_hash`、登录验证码、会话目录 `tdata` 或个人缓存提交到 GitHub。
- 本地脚本不会打印 API 凭据，也不会把凭据写入源码。
- GitHub Actions 构建时只使用仓库 Secrets；不要把凭据直接写进工作流文件。

## 上游与许可

项目基于 [Telegram Desktop](https://github.com/telegramdesktop/tdesktop)，并参考 ExteraGram 的传输行为和 Telegram-Media-Downloader 的可见媒体保存覆盖范围，以 Windows 原生客户端方式重新实现。

源代码继续遵循仓库中的 GPLv3 与 Telegram Desktop 相关许可文件。ExteraGram Windows 不是 Telegram 官方发行版。
