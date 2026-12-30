# 映途 · Reelway

这是一个以 iPad 为主的个人离线电影库原型。工程也包含 iPhone 和原生 macOS 目标。应用没有账号、后端或第三方运行时依赖。主界面来自包内 HTML、CSS 和 JavaScript，Swift 负责系统选片、下载、写盘、媒体检查和 AVKit 播放。断网时打开片库和播放本机文件不需要访问网页。

## 先试一次离线播放

1. 首次运行后，在「暮色列车」上点「加入片库」。等「下载与导入」显示「已存本机」。样片长 24 秒，无声音轨。
2. 回到「我的片库」，把影片卡片上的书签点亮。在「旅途片单」点「出发前检查」。
3. 播放到约第 8 秒，点「返回」。关闭应用，开飞行模式并确认 Wi-Fi 已断开，重新打开后选择「继续播放」。
4. 再用一部带声音的实际电影，快进到中段和片尾，检查耳机、音轨和字幕。先保留原片，直到验证离线副本和应用签名均可用。

## 如何启动

| 设备 | 做法 |
| --- | --- |
| iPad，快速试用 | 在「文件」解压整个压缩包，用苹果的 Swift Playground 打开其中的 `Reelway.swiftpm`，轻点运行 App。项目最低目标为 iPadOS 17，实际还要满足所装 Swift Playground 的系统要求。请使用运行窗口，勿仅在代码预览中测试。 |
| iPad / iPhone，真机部署 | Mac 上安装支持设备系统版本的 Xcode，建议 16 或更新版本。打开 `Reelway.xcodeproj`，选择 `Reelway` 方案与目标设备。在 Signing & Capabilities 选择你的 Team，把 Bundle Identifier 改成你自己的唯一标识，按 ⌘R。根据设备提示启用开发者模式。 |
| Mac | 在同一 Xcode 工程选择 `ReelwayMac` 方案和 My Mac，按 ⌘R。最低目标为 macOS 14。仅本机试用可以选择 Sign to Run Locally。 |
| 快速看界面 | 在 Mac 浏览器里打开随附的独立 HTML 体验版。它在当前页试播所选文件，刷新或关闭页面会清空临时片库和记录。网页预览环境可能限制选文件和播放，建议下载后打开。 |

这是源码工程，不含签名安装包。iPad 上的 Swift Playground 适合验证功能，独立应用请使用 Xcode 方案。两种构建方式使用的应用容器可能不同。苹果免费 Personal Team 的设备描述文件签发 7 天后到期，出差跨越有效期时，应用可能无法启动。在飞行前检查签名和可启动性，并在其他位置保留可播放的备用文件。

## 如何获取和管理电影

- **浏览器搜片**　在「添加影片」中输入片名，选择必应、美国国会图书馆的 National Screening Room 或 Internet Archive。搜索会交给系统浏览器。结果可能只提供在线播放，请按来源的下载许可操作。使用网站的下载按钮将普通文件存入「文件」的「下载」目录，再回到映途选择「从文件导入」。搜索结果不代表一定提供可用的下载。
- **文件导入**　支持多选 MP4、MOV、M4V。可从 iCloud 云盘、接入「文件」的网盘或外接盘选择。容器后缀不能保证编码可播，常见 H.264 视频配 AAC 音频比较适合试用。没有音轨的影片会单独标注。仅使用系统支持的嵌入式音轨和字幕，暂无外挂字幕、MKV 解封装或转码。
- **链接下载**　粘贴无需登录即可直接取得完整视频文件的 HTTPS 地址。支持部分无扩展名的资源地址。服务器需返回完整的 200 响应。链接不继承浏览器登录状态，不处理网页、DRM、M3U8、分段流或需要自定义请求头的来源。下载禁用蜂窝数据，这不控制浏览器或云端文件提供方自己的流量。
- **平台记录**　如果视频 App 能导出普通文件，导出后即可导入。若离线缓存只能留在原 App，可手动记录片名、平台、有效期和可选的官方页面。页面链接会交给系统打开，能否跳转到原 App 取决于平台。映途不会读取第三方 App 的私有缓存，不知道授权是否仍有效，也不会将其计入本机可看时长。
- **跨设备**　建议在 iCloud 云盘新建一个「电影」目录，作为三台设备共用的原片目录。影片菜单「导出文件」可把映途中已有的电影另存到那里。另一台设备需手动选择并导入，等本机副本完成。片库目录、片单、进度和平台记录按设备独立保存，没有自动同步。
- **旅途片单**　书签只做标记，不重复拷贝文件。剩余时长按通过检查的影片时长减去已播放时间计算。看过的影片想重看，可在「…」菜单重置进度。检查只比对文件大小、系统可播放性、轨道可解码性和一个抽样画面，不能保证整部电影无损或覆盖所有语言轨道。

## 文件和隐私

- 影片在应用的 Application Support 下存放，按 UUID 分目录保存离线副本、缩略图和进度。复制缓冲区为 2 MiB，通过 SHA-256 内容摘要识别重复影片。入库时需要先暂存完整副本，因此重复文件也要预留临时空间。空间检查额外预留 64 MiB，云盘提供方可能还需要额外空间。
- 完整复制或下载后写入待处理记录，经 AVFoundation 检查后才移动到正式片库。意外退出后，已经写完待处理记录的文件会重新检查。未复制完成的暂存文件会清理。不要在文件复制过程中强制退出。
- Xcode 的 iOS 目标使用系统后台下载会话。应用被用户强制结束、网络变化或服务器链接失效时可能需重下。Swift Playground 和 Mac 使用普通下载会话。复制、抽帧和最终入库请保持应用在前台。任务列表用于本次运行，已入库影片和进度持久化。
- 影片目录和暂存目录被标为不参与系统备份。删除应用、删除副本或更换应用容器可能导致副本丢失。请保留原件。搜索会把查询交给所选外部站点，粘贴直链时访问相应服务器，只有用户主动导出时才向所选位置复制文件。平台记录按原样保存在本机，不要往备注链接里放私密令牌。

## 开发和检查

- `Reelway.swiftpm/App/Media.swift` 处理分块复制、内容摘要、受保护内容识别与抽帧。
- `Downloads.swift` 处理文件下载和恢复，`Shelf.swift` 管理本机片库、任务和播放进度，`Reelway.swift` 放置 SwiftUI 外壳、WebKit 消息接口及播放器。
- `Reelway.swiftpm/Resources` 包含界面和内置的原创无声动画。页面只加载本地资源，浏览器搜索在应用之外打开。
- 两个 Xcode 目标直接引用同一份 Swift 与资源文件。修改时保留解压后的目录结构。若新增文件，请在 Xcode 中配置对应的 Target Membership。

在 Mac 上进入本目录执行下面的脚本。它用临时目录验证复制、抽帧、进度读写与坏文件拒绝，并对 macOS 和 iOS 模拟器目标执行免签编译。

```sh
bash Checks/check-apple.sh
```

界面逻辑测试可用 Node.js 20+ 和 jsdom 26.1.0 运行。jsdom 仅是测试依赖。独立 HTML 的导出只需要 Python 3。

```sh
npm install --prefix Checks --no-save --no-package-lock jsdom@26.1.0
node --test Checks/interface.cjs
python3 Checks/export_preview.py Reelway-Preview.html
```

本次在 Linux 上完成了 10 项界面逻辑测试、Swift 语法解析、工程引用和资源检查，并用 FFmpeg 完整解码内置短片。界面测试使用模拟的原生消息与媒体回调。尚未在 Xcode 上编译、签名或在苹果设备上验证 WebKit 渲染、真实下载、播放和持久化。建议真机另测长片、重复导入、过期链接、存储不足、后台返回以及断网冷启动。

## 苹果参考

[在 iPad 上运行 App Playground](https://support.apple.com/zh-cn/guide/playgrounds-ipad/itc650868b1f/ipados) · [免费开发账号限制](https://developer.apple.com/help/account/basics/about-your-developer-account/) · [Safari 下载位置](https://support.apple.com/zh-cn/102440) · [应用沙盒](https://support.apple.com/zh-cn/guide/security/sec15bfe098e/web) · [后台下载](https://developer.apple.com/documentation/foundation/downloading-files-in-the-background) · [离线影片与 iCloud 备份](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup)

