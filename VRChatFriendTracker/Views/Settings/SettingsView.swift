import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    @State private var showLogoutConfirmation = false
    @State private var checkingUpdate = false
    @State private var checkingSession = false
    @State private var availableUpdate: UpdateInfo?

    var body: some View {
        Form {
            Section {
                LabeledContent("显示名", value: model.ownUser?.displayName ?? "—")
                LabeledContent("登录账号", value: model.username ?? "—")
                Toggle(
                    "记住账号密码并自动登录",
                    isOn: settingBinding(\.autoLoginEnabled)
                )
                Button("退出登录", role: .destructive) {
                    showLogoutConfirmation = true
                }
            } header: {
                Text("账号")
            } footer: {
                Text("凭据使用 iOS 钥匙串保存。关闭自动登录会立即删除保存的账号密码，退出登录也会清除令牌。")
            }

            Section("外观") {
                Picker("主题", selection: settingBinding(\.themeMode)) {
                    ForEach(ThemeMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Toggle("好友卡片显示世界封面", isOn: settingBinding(\.friendCoverEnabled))
            }

            Section {
                Toggle("前台自动同步（每 5 秒）", isOn: settingBinding(\.autoRefreshEnabled))
                Toggle("后台刷新与动态通知", isOn: settingBinding(\.backgroundRefreshEnabled))
                LabeledContent("上次同步", value: TimeUtil.formatClock(model.lastSyncAt))
                Button {
                    Task { await model.manualRefresh() }
                } label: {
                    HStack {
                        Label("立即完整刷新", systemImage: "arrow.clockwise")
                        Spacer()
                        if model.isManualRefreshing {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(model.isManualRefreshing)
            } header: {
                Text("同步与提醒")
            } footer: {
                Text("iOS 不允许应用在后台每 5 秒持续轮询。开启“后台刷新”后，系统会在合适时机唤醒应用同步一次，并只对好友详情页中开启铃铛提醒的好友发送上线、下线和换房间通知；实际执行时间由系统决定。")
            }

            Section("安全与诊断") {
                NavigationLink {
                    DiagnosticsView()
                } label: {
                    Label("诊断信息", systemImage: "stethoscope")
                }
                Button {
                    Task {
                        checkingSession = true
                        _ = await model.verifySession()
                        checkingSession = false
                    }
                } label: {
                    HStack {
                        Label("检查当前登录会话", systemImage: "checkmark.shield")
                        Spacer()
                        if checkingSession {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(checkingSession)
            }

            Section {
                LabeledContent("当前版本", value: AppInfo.displayVersion)
                Button {
                    checkForUpdates()
                } label: {
                    HStack {
                        Label("检查更新", systemImage: "arrow.down.circle")
                        Spacer()
                        if checkingUpdate {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(checkingUpdate)
                Link(destination: AppInfo.upstreamReleasesURL) {
                    Label("打开 GitHub Releases", systemImage: "arrow.up.right.square")
                }
            } header: {
                Text("版本更新")
            } footer: {
                Text("更新信息来自原项目 GitHub 的 update.json / Releases。iOS 构建产物可从 GitHub Actions 的 Artifacts 下载。")
            }

            Section("说明") {
                Text("这是 qingyangdada/vrc-AD-LT 的原生 iOS 移植版本，使用 VRChat 非官方 API。非官方 API 可能违反 VRChat 服务条款，存在账号被限制的风险，请只在自己的账号上自用。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Link(destination: AppInfo.upstreamURL) {
                    Label("原 Android 项目", systemImage: "link")
                }
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if model.ownUser == nil {
                await model.refreshOwnProfile()
            }
        }
        .confirmationDialog(
            "退出登录",
            isPresented: $showLogoutConfirmation,
            titleVisibility: .visible
        ) {
            Button("退出登录", role: .destructive) {
                Task { await model.logout() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将清除本地保存的登录令牌和同步数据，确定退出？")
        }
        .alert(item: $availableUpdate) { info in
            Alert(
                title: Text("发现新版本 \(info.versionName)"),
                message: Text(
                    "当前版本：\(AppInfo.displayVersion)\n\n\(info.notes ?? "点击前往 GitHub Releases 查看详情。")"
                ),
                primaryButton: .default(Text("打开 GitHub")) {
                    UIApplication.shared.open(info.downloadURL ?? info.pageURL)
                },
                secondaryButton: .cancel(Text("知道了"))
            )
        }
    }

    private func checkForUpdates() {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        Task {
            let result = await UpdateChecker.check()
            checkingUpdate = false
            switch result {
            case .newer(let info):
                availableUpdate = info
            case .upToDate:
                model.showToast("已是最新版本")
            case .failed(let message):
                model.showToast("检查更新失败：\(message)")
            }
        }
    }

    private func settingBinding<Value>(_ keyPath: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { model.settings[keyPath: keyPath] = $0 }
        )
    }
}
