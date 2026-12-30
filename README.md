# VRChat Friend Tracker · iOS

这是 [qingyangdada/vrc-AD-LT](https://github.com/qingyangdada/vrc-AD-LT) 的原生 iOS 移植版本，使用 SwiftUI 编写，不用 WebView、不用 Kotlin Multiplatform，也没有第三方 Swift 依赖。

登录自己的 VRChat 账号后，可以查看好友在线状态、所在世界与房间类型、信任等级、简介、备注、共同好友和本地变化时间线，并管理收藏世界、自己的模型、拍立得相册和个人资料。

> **风险提示**：本项目使用 VRChat 非官方 API，与 VRChat 官方无关。非官方 API 可能违反 VRChat 服务条款，存在账号被限制/封禁的风险。请只在你自己账号上自用。本项目也不是原 Android 项目的官方发布。

## 功能

- **VRChat 登录与 2FA**：账号密码登录，支持验证器 App（TOTP）、邮箱验证码（emailOtp）、恢复代码（OTP）；会话 Cookie 与可选保存的账号密码都放在 iOS 钥匙串。
- **好友列表**：在线人数与三色状态灯、搜索昵称/备注、置顶、每 5 秒前台同步、世界封面、同房间聚类排序、离线折叠与离线活跃时间排序。
- **好友详情**：完整头像/信任等级/管理员/Troll 标记、简介和数据探测器可点击链接、备注、当前世界与房间人数/区域、共同好友、该类好友的变化时间线、每好友动态提醒开关。
- **变化历史**：简介、信任等级、上线/下线、换房间变化保存在本地，支持全部时间线和清空。
- **收藏世界**：读取 VRChat 地图收藏，按收藏文件夹分组，显示缩略图、作者、容量和完整世界详情。
- **我的模型**：分页读取当前账号拥有的全部模型，查看详情、复制 ID、网页打开和重命名。
- **拍立得**：读取自己的 VRChat Prints，从相册上传（自动压缩成 JPEG）、全屏查看、分享/保存到系统相册、删除；需要登录 Cookie 的图片由应用携带 Cookie 下载。
- **个人资料**：修改状态灯、状态文字、人称代词和简介，查看账号信息，复制 ID 或打开 VRChat 主页。
- **设置与诊断**：系统/浅色/深色主题、好友封面开关、自动同步、后台刷新、通知权限、导出/复制/清空最近 60 条诊断日志。
- **更新检查**：在设置页手动检查，读取原项目 GitHub 的 `update.json` 与 Releases API；若 Release 带 `.ipa` 则优先打开 `.ipa`，否则打开 Releases 页面。

## iOS 与 Android 的差异

iOS 不允许普通应用像 Android 前台服务那样在后台每 5 秒持续轮询，因此：

- 应用在前台时保持 5 秒同步。
- 后台使用 `BGAppRefreshTask`。开启“后台刷新与动态通知”后，系统会在它认为合适的时机唤醒应用同步；实际间隔由 iOS 决定，可能十几分钟到数小时，也可能因低电量/省电模式而跳过。
- 后台通知只针对在好友详情页里打开了铃铛的**已关注变化**（上线、下线、换位置）。请同时在系统设置中允许通知。
- 没有 Android 的悬浮窗式实时监控服务，也没有 WebSocket Pipeline；前台状态依赖 5 秒轮询。

## 用 GitHub Actions 构建

仓库已包含可直接打开的 `VRChatFriendTracker.xcodeproj` 和：

- `.github/workflows/ios.yml`：编译应用与测试目标、构建 **未签名 IPA**、上传 Actions Artifact。
- `.github/workflows/ios-signed.yml`：可选，使用你自己的 Apple 证书和描述文件构建**已签名 IPA**。

### 1. 普通构建（无需证书）

1. 在 GitHub 新建一个空仓库，把本目录推送到 `main` 分支。
2. 打开仓库的 **Actions → iOS Build**，等待任务完成。
3. 在该次运行页面底部下载 Artifact：`VRChatFriendTracker-unsigned-ipa`。
4. 解压后得到 `VRChatFriendTracker-unsigned.ipa`。

GitHub 的 macOS Runner 没有你的 Apple 证书，所以默认产物一定是**未签名 IPA**，不能直接点开安装。可以在 Windows/macOS 上用 [Sideloadly](https://sideloadly.io/) 或 AltStore 使用自己的 Apple ID 重签后安装；免费 Apple ID 的签名通常 7 天需要续签。

### 2. 打版本标签自动发布 Release

版本号与 `project.yml`、`Info.plist` 对应当前为 `1.8.7 (122)`。推送一个标签即可自动创建/更新 GitHub Release 并附带未签名 IPA：

```bash
git tag v1.8.7
git push origin v1.8.7
```

### 3. 可选：GitHub 直接构建已签名 IPA

在 GitHub 仓库 **Settings → Secrets and variables → Actions** 添加：

| Secret | 内容 |
| --- | --- |
| `IOS_CERTIFICATE_P12_BASE64` | `.p12` 证书的 Base64 |
| `IOS_CERTIFICATE_PASSWORD` | `.p12` 导出密码 |
| `IOS_PROVISIONING_PROFILE_BASE64` | `.mobileprovision` 的 Base64 |
| `IOS_TEAM_ID` | Apple Developer Team ID |

生成 Base64 的 macOS 命令：

```bash
base64 -i certificate.p12 | pbcopy
base64 -i profile.mobileprovision | pbcopy
```

然后运行 **Actions → iOS Signed IPA → Run workflow**：

- `bundle_id` 默认 `com.vrc.friendtracker.ios`，必须与描述文件里的 App ID 一致。
- `export_method` 可选 `ad-hoc`、`development`、`app-store-connect`。
- 上述 `development` 描述文件必须包含目标 iPhone 的 UDID；`ad-hoc`/`app-store-connect` 需要对应的 Distribution 证书和描述文件。
- 产物在 Artifact `VRChatFriendTracker-signed-ipa`，不需要把证书提交进仓库。

## 本机构建

需要 macOS 和 Xcode 16 或更新版本。工程文件已提交，直接打开即可：

```bash
open VRChatFriendTracker.xcodeproj
```

如果增删了 Swift 文件，可用仓库内的生成脚本重建工程（不依赖 XcodeGen）：

```bash
node scripts/generate_xcodeproj.mjs
```

也可以用命令行构建：

```bash
xcodebuild \
  -project VRChatFriendTracker.xcodeproj \
  -scheme VRChatFriendTracker \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing
```

工程最低系统为 iOS 17。没有第三方 Swift Package 或 CocoaPods 依赖。

## 登录与会话说明

- 登录使用 `GET /api/1/auth/user` + Basic Auth；VRChat 的 2FA 挑战可能返回 HTTP 401 或 HTTP 200。
- 2FA 验证使用 `/auth/twofactorauth/{totp|emailotp|otp}/verify`。验证通过后把待确认 Cookie 提升为正式 `auth` Cookie，再调用 `/auth/user` 确认会话。
- 普通请求响应里的 `Set-Cookie: auth=...` 会滑动更新会话；`twoFactorAuth` 会作为“记住此设备”Cookie 保留。
- 会话、用户名和可选保存的密码都存放在 Keychain，访问级别为 `AfterFirstUnlockThisDeviceOnly`。关闭“记住账号密码并自动登录”会立即删除保存的密码；退出登录会清除所有令牌和本地同步数据。
- 诊断日志不会写入密码或完整 Cookie，只记录标签、HTTP 状态码、路径/截断响应和数量统计。

## 项目结构

```text
vrc-AD-LT-ios/
├─ VRChatFriendTracker.xcodeproj  # 已生成的标准 Xcode 工程
├─ project.yml                    # 可选 XcodeGen 定义（参考）
├─ .github/workflows/
│  ├─ ios.yml                     # 测试 + 未签名 IPA + Release
│  └─ ios-signed.yml              # 可选签名 IPA
├─ VRChatFriendTracker/
│  ├─ App/                        # App 入口、AppModel、生命周期、后台刷新
│  ├─ Models/                     # API DTO 与本地持久化模型
│  ├─ Services/                   # API、Keychain、Token、同步、通知、更新
│  ├─ Utilities/                  # 状态/信任等级/房间/排序/时间/历史格式化
│  ├─ Views/                      # 登录、好友、详情、历史、收藏、模型、拍立得、我的、设置
│  └─ Resources/                  # Info.plist、Assets、AppIcon
├─ VRChatFriendTrackerTests/      # 核心逻辑单元测试
└─ scripts/                       # 生成 Xcode 工程与 1024 像素 App Icon
```

## 数据与缓存

- 好友、世界缓存、最多 5000 条历史、本人资料、诊断日志保存到应用沙盒的 `Application Support/VRChatFriendTracker/snapshot-v1.json`。
- 设置单独保存到 `settings-v1.json`。
- 好友列表只做轻量在线同步；首次登录和手动刷新会同步在线 + 离线列表。完整资料（标签/头像）和简介按优先级分 3 并发后台补齐，避免启动时一次压垮 VRChat API。
- 同一好友/同一类型的相同变化在 60 秒内去重；在线好友从在线列表连续消失两轮才会标记离线，防止单次接口抖动造成误报。

## 更新检查与 fork

更新检查默认指向原 Android 项目 `qingyangdada/vrc-AD-LT`，版本号沿用 `1.8.7 (122)`，因此不会因为原项目的 Android 构建号而弹出假更新。如果你把 iOS 版发布到自己的仓库，请修改：

- `VRChatFriendTracker/Services/UpdateChecker.swift` 中的 `ownerRepo`；
- `project.yml` 中的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`；
- 如需自定义下载资产，在 `update.json` 里加入 `ipaUrl`，或在 GitHub Release 上传 `.ipa` 资产。

## 致谢

- 原 Android 项目：[qingyangdada/vrc-AD-LT](https://github.com/qingyangdada/vrc-AD-LT)
- VRChat API 行为逻辑参考原项目的登录、好友同步、排序、历史与收藏实现。
- 本项目不是 VRChat 官方客户端，也不代表原项目作者发布。
