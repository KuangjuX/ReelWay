# 映途 · Reelway

把电影保存在 iPad、iPhone 或 Mac 上，出差前选片，断网后接着看。映途优先适配 iPad，无需注册账号或搭建服务器。

![映途片库首页，内置暮色列车样片](Docs/Library.png)

## 从 Mac 传片到 iPad

1. 在 Mac 打开映途，导入 MP4、MOV、M4V，或先把内置的 24 秒无声样片「暮色列车」加入片库。
2. 两台设备连接同一 Wi-Fi，首次使用时允许映途访问本地网络。在 Mac 的「家庭片库」选择「开启共享」，记下设备名和 16 位配对码。
3. 在 iPad 或 iPhone 的「家庭片库」选择「查找 Mac」，按设备名选中这台 Mac，输入配对码。可搜索、多选、全选筛选结果，界面会显示所需空间并跳过已入库的影片。
4. 点「下载到本机」，在「下载与导入」查看进度。保持 Mac 唤醒、两端应用在前台。等所有任务显示「已存本机」，再在 Mac 选择「停止共享」。
5. 点影片书签加入「旅途片单」，设置行程时长并运行「出发前检查」。打开飞行模式、关闭 Wi-Fi，重新启动映途，试播几段并检查续播、声音和字幕。

<img src="Docs/Family.png" alt="家庭片库中的多选和容量提示" width="520">

上图为 WebKit 在平板宽度下的示例数据。实际列表来自配对的 Mac。另一台 Mac 也可以作为接收端。

### 共享范围和故障处理

- 默认关闭共享。开启后，同一局域网中持有本次配对码的设备可读取当时所有可用的 MP4、MOV 和 M4V 影片的片名、格式、大小、时长、音轨状态、标识与内容摘要，并下载原片。请在可信网络上使用，妥善保管配对码。
- 共享时导航栏显示绿色圆点。传输使用 Bonjour 发现设备，采用 TLS 1.2 预共享密钥连接。停止共享、关闭 Mac 窗口或退出应用会终止服务。再次开启会生成新码。新增影片需要重开共享并重新配对。各设备独立保存播放进度、片单和平台记录。
- 找不到设备时，请确认两端允许访问本地网络，Mac 允许映途接受入站连接，路由器没有启用访客隔离。无法直连时，可在影片菜单选择「导出文件」，通过 iCloud 云盘或移动硬盘手动传输。
- 家庭片库按队列逐部传输，支持取消。断开连接会取消尚未传完的影片，已入库副本保留。中断的影片需要重新下载。接收端会校对文件大小与 SHA-256 摘要，检查解码、轨道和画面后才正式入库。检查通过仍建议出发前断网试播。

## 如何启动

| 设备 | 做法 |
| --- | --- |
| iPad，快速试用 | 在「文件」解压整个压缩包，用苹果的 Swift Playground 打开其中的 `Reelway.swiftpm`，轻点运行 App。项目最低目标为 iPadOS 17，实际还要满足所装 Swift Playground 的系统要求。请使用运行窗口，勿仅在代码预览中测试。 |
| iPad / iPhone，真机部署 | Mac 上安装支持设备系统版本的 Xcode，建议 16 或更新版本。打开 `Reelway.xcodeproj`，选择 `Reelway` 方案与目标设备。在 Signing & Capabilities 选择你的 Team，把 Bundle Identifier 改成你自己的唯一标识，按 ⌘R。根据设备提示启用开发者模式。 |
| Mac | 在同一 Xcode 工程选择 `ReelwayMac` 方案和 My Mac，按 ⌘R。最低目标为 macOS 14。仅本机试用可以选择 Sign to Run Locally。 |
| 快速看界面 | 用浏览器打开导出的 `Reelway-Preview.html`。体验版无家庭片库和原生下载能力。它在当前页试播所选文件，刷新或关闭页面会清空临时片库和记录。网页预览环境可能限制选文件和播放，建议下载后打开。 |

Mac 已安装 Apple Command Line Tools 时，也可以在仓库根目录执行 `bash Checks/build-mac.sh`，然后打开 `build/ReelwayMac.app`。脚本为当前 Mac 架构构建并进行本机临时签名，未做分发公证。

Swift Playground 工程通过 `LocalNetwork.plist` 提供本地网络声明。若宿主未合并声明，应用会隐藏「家庭片库」入口，其余离线功能仍可使用。此时建议用 Xcode 部署。

这是源码工程，不含签名安装包。iPad 上的 Swift Playground 适合验证功能，独立应用请使用 Xcode 方案。两种构建方式使用的应用容器可能不同。苹果免费 Personal Team 的设备描述文件签发 7 天后到期，出差跨越有效期时，应用可能无法启动。在飞行前检查签名和可启动性，并在其他位置保留可播放的备用文件。

## 如何获取和管理电影

### 在原生应用里保存网页影片

1. 在「添加影片 → 浏览器搜片」粘贴 HTTPS 播放页，或按片名搜索。搜索可选必应、美国国会图书馆或 Internet Archive。粘贴完整网页地址会直接打开该页。
2. 等页面加载后，点底部「识别视频」或「视频 · 数量」。动态页面可先在网站播放，再重新识别。核对来源、文件名与格式，确认网站允许下载后，填写片名并点「保存」。
3. 在「下载与导入」确认已存本机。出发前请关闭网络试播，检查画面、声音和续播。HLS 离线包由系统管理，存储紧张时可能被清理。它只能在下载的设备上播放，无法导出或通过家庭片库传输。

浏览器检查当前页面的视频元素和下载链接。只有在线播放、受保护、禁止下载、依赖专用播放器或仅提供临时 blob 地址的页面可能没有可用结果。外部页面在独立的临时 WebKit 会话中打开，无法调用本地片库接口。浏览器体验版仍使用外部浏览器，不能生成 HLS 离线包。

### 其他入口和支持范围

- **文件导入**　支持多选 MP4、MOV、M4V。可从 iCloud 云盘、接入「文件」的网盘或外接盘选择。容器后缀不能保证编码可播，常见 H.264 视频配 AAC 音频比较适合试用。没有音轨的影片会单独标注。仅使用系统支持的嵌入式音轨和字幕，暂无外挂字幕、MKV 解封装或转码。
- **链接下载**　支持无需登录的 HTTPS 视频文件与未加密的 M3U8 点播列表。播放页可指定「播放页」，无扩展名的 HLS 地址请指定「HLS 点播」。普通文件需返回完整的 200 响应。下载不继承网页登录状态，不附带自定义请求头，禁用蜂窝数据。浏览器浏览网页、播放视频或云盘导入可能使用蜂窝数据。
- **HLS 点播**　下载前检查主列表和各清晰度的子列表。拒绝直播、加密、DRM 和非 HTTPS 地址。每个列表最多 2 MiB，总计最多 49 个列表。由 AVFoundation 选择画质，下载后验证系统离线可播状态、解码画面并生成封面。按来源地址摘要判断重复，临时链接变化后可能重复入库。
- **平台记录**　如果视频 App 能导出普通文件，导出后即可导入。若离线缓存只能留在原 App，可手动记录片名、平台、有效期和可选的官方页面。页面链接会交给系统打开，能否跳转到原 App 取决于平台。映途不会读取第三方 App 的私有缓存，不知道授权是否仍有效，也不会将其计入本机可看时长。
- **跨设备**　从 Mac 获取电影可用「家庭片库」。其他方向可在影片菜单「导出文件」中选择 iCloud 云盘或移动硬盘，再在另一台设备导入。
- **旅途片单**　书签只做标记，不重复拷贝文件。剩余时长按通过检查的影片时长减去已播放时间计算。看过的影片想重看，可在「…」菜单重置进度。检查只比对文件大小、系统可播放性、轨道可解码性和一个抽样画面，不能保证整部电影无损或覆盖所有语言轨道。

## 文件和隐私

- 普通视频文件在应用的 Application Support 下存放，按 UUID 分目录保存离线副本、缩略图和进度。复制缓冲区为 2 MiB，通过 SHA-256 内容摘要识别重复影片。入库时需要先暂存完整副本，因此重复文件也要预留临时空间。空间检查额外预留 64 MiB，云盘提供方可能还需要额外空间。
- 完整复制或下载后写入待处理记录，经 AVFoundation 检查后才移动到正式片库。意外退出后，已经写完待处理记录的文件会重新检查。未复制完成的暂存文件会清理。不要在文件复制过程中强制退出。
- HLS 使用系统后台下载会话。普通文件在 Xcode 的 iOS 目标使用后台下载会话，在 Swift Playground 和 Mac 使用普通下载会话。应用被用户强制结束、网络变化或服务器链接失效时可能需重下。复制、抽帧和最终入库请保持应用在前台。任务列表用于本次运行，已入库影片和进度持久化。
- 影片目录和暂存目录被标为不参与系统备份。删除应用、删除副本或更换应用容器可能导致副本丢失。请保留原件。搜索会把查询交给所选外部站点，粘贴直链时访问相应服务器，使用家庭片库时会与配对设备传输影片，手动导出时会在所选位置生成副本。平台记录按原样保存在本机，不要往备注链接里放私密令牌。

## 运行开发检查

原生代码位于 `Reelway.swiftpm/App`。`Reelway.swift` 承载 SwiftUI 窗口、WebKit 消息和 AVKit 播放，`Shelf.swift` 负责片库和串行任务，`Media.swift` 负责文件校验与抽帧，`Downloads.swift` 负责 HTTPS 文件下载，`Browser.swift` 负责网页浏览与媒体识别，`HLS.swift` 负责点播列表检查与离线下载。`HomeLibrary.swift` 管理发现和配对，`LocalTransfer.swift` 负责传输。Xcode 的两个目标与 Swift Playground 共用这些源文件及 `Resources` 下的离线页面和媒体资源。

| 命令 | 检查内容 |
| --- | --- |
| `bash Checks/check-apple.sh --local` | 使用 Apple Command Line Tools 编译 Mac 源码，实测样片解码、进度、坏文件拒绝、TLS 回环传输和错误配对码拒绝 |
| `bash Checks/check-webkit.sh` | 在已登录桌面会话的 Mac 上，用真实 WKWebView、临时片库和仅回环可见的 Bonjour 服务，检查样片入库、重复导入、重新加载、配对与下载、网页视频识别和受保护列表拒绝 |
| `python3 Checks/check-hls.py` | Mac 上另需 FFmpeg。用自带样片和静音音轨在回环地址生成 HLS 点播服务，下载入库后停供媒体，验证离线解码、重新打开、续播位置和删除 |
| `bash Checks/check-apple.sh` | 需要完整 Xcode。运行媒体和传输测试，免签构建 macOS 与 iOS 模拟器目标，检查两份产物的本地网络权限声明 |
| `npm ci --prefix Checks --ignore-scripts`、`npm test --prefix Checks` | 使用 Node.js 20+ 和 jsdom 运行界面逻辑测试，模拟原生消息及播放器回调 |
| `python3 Checks/export_preview.py Reelway-Preview.html` | 从当前资源导出单文件浏览器体验版 |

[GitHub Actions](https://github.com/KuangjuX/ReelWay/actions/workflows/checks.yml) 在主分支更新和拉取请求时检查界面与 Apple 工程。下载对应运行的 `Reelway-Preview` 可获得浏览器体验版，`Reelway-iPad` 则包含 Swift Playground 源码包。

回环测试在同一台 Mac 上执行。真机验收请另测首次本地网络授权、跨设备长片传输、传输中断和取消、低存储空间、后台返回及飞行模式冷启动。

## 苹果参考

[在 iPad 上运行 App Playground](https://support.apple.com/zh-cn/guide/playgrounds-ipad/itc650868b1f/ipados) · [免费开发账号限制](https://developer.apple.com/help/account/basics/about-your-developer-account/) · [Safari 下载位置](https://support.apple.com/zh-cn/102440) · [应用沙盒](https://support.apple.com/zh-cn/guide/security/sec15bfe098e/web) · [HLS 离线播放](https://developer.apple.com/documentation/avfoundation/using-avfoundation-to-play-and-persist-http-live-streams) · [后台下载](https://developer.apple.com/documentation/foundation/downloading-files-in-the-background) · [离线影片与 iCloud 备份](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup)
