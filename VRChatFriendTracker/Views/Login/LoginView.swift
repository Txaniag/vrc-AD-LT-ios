import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var model: AppModel
    @State private var username = ""
    @State private var password = ""
    @State private var twoFactorCode = ""
    @FocusState private var focusedField: Field?

    private enum Field {
        case username, password, code
    }

    var body: some View {
        ZStack {
            background
            ScrollView {
                VStack(spacing: 22) {
                    header
                    if let challenge = model.twoFactorChallenge {
                        twoFactorCard(challenge)
                    } else {
                        loginCard
                    }
                    disclaimer
                }
                .frame(maxWidth: 480)
                .padding(.horizontal, 20)
                .padding(.top, 44)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            if username.isEmpty {
                username = model.username ?? ""
            }
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.10, blue: 0.38),
                    Color(red: 0.08, green: 0.15, blue: 0.31),
                    Color(red: 0.05, green: 0.08, blue: 0.16),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.purple.opacity(0.28))
                .frame(width: 320, height: 320)
                .blur(radius: 60)
                .offset(x: 150, y: -270)
            Circle()
                .fill(Color.blue.opacity(0.22))
                .frame(width: 280, height: 280)
                .blur(radius: 70)
                .offset(x: -170, y: 310)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.white.opacity(0.14))
                    .frame(width: 78, height: 78)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                    )
                Image(systemName: "person.2.wave.2.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text("VRC好友状态")
                .font(.largeTitle.bold())
                .foregroundStyle(.white)
            Text("登录 VRChat，随时查看好友在线与所在世界")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.76))
                .multilineTextAlignment(.center)
        }
    }

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("账号登录")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                Text("VRChat 账号")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("邮箱 / 用户名", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .submitLabel(.next)
                    .focused($focusedField, equals: .username)
                    .onSubmit { focusedField = .password }
                    .padding(12)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 11))
                    .disabled(model.isLoggingIn)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("密码")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                SecureField("VRChat 密码", text: $password)
                    .textContentType(.password)
                    .submitLabel(.go)
                    .focused($focusedField, equals: .password)
                    .onSubmit { submitLogin() }
                    .padding(12)
                    .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 11))
                    .disabled(model.isLoggingIn)
            }

            Toggle(isOn: Binding(
                get: { model.settings.autoLoginEnabled },
                set: { model.settings.autoLoginEnabled = $0 }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("记住账号密码并自动登录")
                        .font(.subheadline)
                    Text("凭据保存在 iOS 钥匙串，关闭后立即删除")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(model.isLoggingIn)

            if let error = model.loginError {
                errorBanner(error)
            }

            if model.hasSavedCredentials {
                Button {
                    Task { await model.autoLoginWithSavedCredentials() }
                } label: {
                    Label("使用已保存的账号密码登录", systemImage: "key.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(model.isLoggingIn)
            }

            Button(action: submitLogin) {
                HStack(spacing: 8) {
                    if model.isLoggingIn {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(model.isLoggingIn ? "正在登录…" : "登录")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.isLoggingIn || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 0.7)
        )
        .shadow(color: .black.opacity(0.22), radius: 24, y: 12)
    }

    private func twoFactorCard(_ challenge: TwoFactorChallenge) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "lock.shield.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("两步验证")
                        .font(.headline)
                    Text("账号 \(model.pendingUsername ?? model.username ?? "")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if challenge.methods.count > 1 {
                Picker(
                    "验证方式",
                    selection: Binding(
                        get: { challenge.selectedMethod },
                        set: { model.selectTwoFactorMethod($0) }
                    )
                ) {
                    ForEach(challenge.methods, id: \.self) { method in
                        Text(twoFactorMethodTitle(method)).tag(method)
                    }
                }
                .pickerStyle(.segmented)
            } else {
                Text("验证方式：\(twoFactorMethodTitle(challenge.selectedMethod))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text(twoFactorHint(challenge.selectedMethod))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            TextField("输入验证码", text: $twoFactorCode)
                .textContentType(.oneTimeCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(challenge.selectedMethod == "totp" || challenge.selectedMethod == "emailOtp" ? .numberPad : .asciiCapable)
                .submitLabel(.go)
                .focused($focusedField, equals: .code)
                .onSubmit { submitTwoFactor() }
                .onChange(of: challenge.selectedMethod) { _, _ in
                    twoFactorCode = ""
                }
                .padding(12)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 11))
                .disabled(model.isLoggingIn)

            if let error = model.loginError {
                errorBanner(error)
            }

            Button(action: submitTwoFactor) {
                HStack(spacing: 8) {
                    if model.isLoggingIn {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(model.isLoggingIn ? "正在验证…" : "验证并登录")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.isLoggingIn || twoFactorCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button("返回账号密码") {
                twoFactorCode = ""
                model.cancelTwoFactor()
            }
            .frame(maxWidth: .infinity)
            .disabled(model.isLoggingIn)
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 0.7)
        )
    }

    private var disclaimer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("使用前请注意", systemImage: "exclamationmark.shield.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.92))
            Text("本应用使用 VRChat 非官方 API，与 VRChat 官方无关。非官方 API 可能违反其服务条款，存在账号被限制的风险，请仅在自己账号上自用。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: AppInfo.upstreamURL) {
                Label("查看原 Android 项目", systemImage: "arrow.up.right.square")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.88))
            }
        }
        .padding(.horizontal, 4)
    }

    private func errorBanner(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(.red)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
    }

    private func submitLogin() {
        focusedField = nil
        Task {
            await model.login(
                username: username,
                password: password,
                remember: model.settings.autoLoginEnabled
            )
        }
    }

    private func submitTwoFactor() {
        focusedField = nil
        Task {
            await model.verifyTwoFactor(code: twoFactorCode)
        }
    }

    private func twoFactorMethodTitle(_ method: String) -> String {
        switch method {
        case "totp": return "验证器 App"
        case "emailOtp": return "邮箱验证码"
        case "otp": return "恢复代码"
        default: return method
        }
    }

    private func twoFactorHint(_ method: String) -> String {
        switch method {
        case "totp": return "打开验证器 App，输入当前 6 位动态验证码。"
        case "emailOtp": return "VRChat 会把验证码发送到账号注册邮箱，请查收后输入。"
        case "otp": return "输入 VRChat 账号保存的恢复代码。"
        default: return "请输入两步验证码。"
        }
    }
}
