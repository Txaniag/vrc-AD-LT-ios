import SwiftUI

struct OwnProfileView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var editor: ProfileEditField?
    @State private var draft = ""

    private let statusOptions: [StatusOption] = [
        StatusOption(id: StatusLight.active, title: "在线", color: StatusLight.color(status: StatusLight.active, isOnline: true)),
        StatusOption(id: StatusLight.joinMe, title: "Join Me", color: StatusLight.color(status: StatusLight.joinMe, isOnline: true)),
        StatusOption(id: StatusLight.askMe, title: "Ask Me", color: StatusLight.color(status: StatusLight.askMe, isOnline: true)),
        StatusOption(id: StatusLight.busy, title: "Busy", color: StatusLight.color(status: StatusLight.busy, isOnline: true)),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if let user = model.ownUser {
                    ScrollView {
                        VStack(spacing: 14) {
                            headerCard(user)
                            statusCard(user)
                            bioCard(user)
                            accountCard(user)
                            actionButtons(user)
                        }
                        .padding(16)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                    .refreshable {
                        await model.refreshOwnProfile()
                    }
                } else {
                    ContentUnavailableView {
                        Label("尚未读取个人资料", systemImage: "person.crop.circle.badge.questionmark")
                    } description: {
                        Text("检查网络连接后重试，或重新登录。")
                    } actions: {
                        Button("重试") {
                            Task { await model.refreshOwnProfile() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                }
            }
            .navigationTitle("我的资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("设置")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await model.refreshOwnProfile() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新个人资料")
                }
            }
            .task {
                if model.ownUser == nil {
                    await model.refreshOwnProfile()
                }
            }
            .sheet(item: $editor) { field in
                ProfileTextEditor(
                    title: field.title,
                    placeholder: field.placeholder,
                    multiline: field == .bio,
                    maxLength: field.maxLength,
                    text: $draft
                ) { value in
                    Task {
                        switch field {
                        case .pronouns:
                            _ = await model.updateOwnPronouns(value)
                        case .description:
                            _ = await model.updateOwnStatusDescription(value)
                        case .bio:
                            _ = await model.updateOwnBio(value)
                        }
                    }
                }
            }
        }
    }

    private func headerCard(_ user: UserDTO) -> some View {
        let rank = TrustRank.from(tags: user.tags)
        let isOnline = StatusLight.isOnline(location: user.location, state: user.state)
        let avatar = user.profilePicOverrideThumbnail
            ?? user.profilePicOverride
            ?? user.currentAvatarThumbnailImageUrl
            ?? user.currentAvatarImageUrl
        let fallback = (user.profilePicOverrideThumbnail?.isEmpty == false || user.profilePicOverride?.isEmpty == false)
            ? (user.currentAvatarThumbnailImageUrl ?? user.currentAvatarImageUrl)
            : nil

        return CardView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    AvatarView(
                        primaryURL: avatar,
                        fallbackURL: fallback,
                        name: user.displayName,
                        size: 86
                    )
                    VStack(alignment: .leading, spacing: 7) {
                        Text(user.displayName)
                            .font(.title2.bold())
                            .foregroundStyle(rank.color(for: colorScheme))
                            .lineLimit(2)
                        HStack(spacing: 6) {
                            StatusDot(status: user.status, isOnline: isOnline)
                            Text(StatusLight.label(status: user.status, isOnline: isOnline))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(StatusLight.color(status: user.status, isOnline: isOnline))
                        }
                        HStack(spacing: 6) {
                            RankBadge(rank: rank)
                            if TrustRank.isModerator(tags: user.tags, developerType: user.developerType) {
                                SmallTag(text: "管理员", color: .pink)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }

                HStack {
                    if let pronouns = nonEmpty(user.pronouns) {
                        Text(pronouns)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("未设置人称代词")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button {
                        beginEdit(.pronouns, text: user.pronouns ?? "")
                    } label: {
                        Label("修改", systemImage: "pencil")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    private func statusCard(_ user: UserDTO) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("状态")
                        .font(.headline)
                    Spacer()
                    Button {
                        beginEdit(.description, text: user.statusDescription ?? "")
                    } label: {
                        Label("状态文字", systemImage: "pencil")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                    spacing: 8
                ) {
                    ForEach(statusOptions) { option in
                        let selected = (user.status ?? StatusLight.active) == option.id
                        Button {
                            guard !selected else { return }
                            Task { _ = await model.updateOwnStatus(option.id) }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 10, height: 10)
                                Text(option.title)
                                    .font(.subheadline.weight(selected ? .semibold : .regular))
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(option.color)
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 10)
                            .background(
                                selected ? option.color.opacity(0.14) : Color(uiColor: .tertiarySystemFill),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(selected ? option.color.opacity(0.45) : .clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let description = nonEmpty(user.statusDescription) {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
            }
        }
    }

    private func bioCard(_ user: UserDTO) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("简介")
                        .font(.headline)
                    Spacer()
                    Button {
                        beginEdit(.bio, text: user.bio ?? "")
                    } label: {
                        Label("修改", systemImage: "pencil")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if let bio = nonEmpty(user.bio) {
                    LinkTextView(text: bio)
                } else {
                    Text("暂无简介")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }

                if let links = user.bioLinks, !links.isEmpty {
                    Divider()
                    ForEach(links, id: \.self) { value in
                        if let url = normalizedURL(value) {
                            Link(destination: url) {
                                Label(value, systemImage: "link")
                                    .font(.subheadline)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
        }
    }

    private func accountCard(_ user: UserDTO) -> some View {
        CardView {
            VStack(alignment: .leading, spacing: 10) {
                Text("账号信息")
                    .font(.headline)
                InfoRow(label: "用户名", value: user.username ?? model.username ?? "—")
                InfoRow(label: "最近上线", value: TimeUtil.formatFull(TimeUtil.parseISO(user.lastLogin)))
                InfoRow(label: "最近活跃", value: TimeUtil.formatFull(TimeUtil.parseISO(user.lastActivity)))
                InfoRow(label: "平台", value: user.lastPlatform ?? "—")
                InfoRow(label: "User ID", value: user.id)
            }
        }
    }

    private func actionButtons(_ user: UserDTO) -> some View {
        VStack(spacing: 10) {
            Button {
                UIPasteboard.general.string = user.id
                model.showToast("用户 ID 已复制")
            } label: {
                Label("复制用户 ID", systemImage: "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            if let url = URL(string: "https://vrchat.com/home/user/\(user.id)") {
                Link(destination: url) {
                    Label("在 VRChat 网页打开主页", systemImage: "arrow.up.right.square")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func beginEdit(_ field: ProfileEditField, text: String) {
        draft = text
        editor = field
    }

    private func normalizedURL(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct StatusOption: Identifiable {
    let id: String
    let title: String
    let color: Color
}

private struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.subheadline)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}

private enum ProfileEditField: String, Identifiable {
    case pronouns, description, bio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pronouns: return "修改人称代词"
        case .description: return "修改状态文字"
        case .bio: return "修改简介"
        }
    }

    var placeholder: String {
        switch self {
        case .pronouns: return "例如：他/她、they/them"
        case .description: return "例如：正在摸鱼"
        case .bio: return "介绍一下自己吧"
        }
    }

    var maxLength: Int {
        switch self {
        case .pronouns: return 32
        case .description: return 256
        case .bio: return 512
        }
    }
}

private struct ProfileTextEditor: View {
    let title: String
    let placeholder: String
    let multiline: Bool
    let maxLength: Int
    @Binding var text: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if multiline {
                        ZStack(alignment: .topLeading) {
                            if text.isEmpty {
                                Text(placeholder)
                                    .font(.body)
                                    .foregroundStyle(.tertiary)
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                            }
                            TextEditor(text: $text)
                                .frame(minHeight: 150)
                        }
                    } else {
                        TextField(placeholder, text: $text)
                    }
                } footer: {
                    Text("\(text.count)/\(maxLength)，留空即清除")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(text.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                }
            }
            .onChange(of: text) { _, newValue in
                if newValue.count > maxLength {
                    text = String(newValue.prefix(maxLength))
                }
            }
        }
    }
}
