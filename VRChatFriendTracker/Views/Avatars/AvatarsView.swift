import SwiftUI

struct AvatarsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""
    @State private var selectedAvatar: AvatarDTO?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    private var filteredAvatars: [AvatarDTO] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.ownAvatars }
        return model.ownAvatars.filter {
            ($0.name ?? "").localizedCaseInsensitiveContains(query)
                || ($0.authorName ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.avatarsLoading, model.ownAvatars.isEmpty {
                    ProgressView("正在读取模型列表…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemGroupedBackground))
                } else if model.ownAvatars.isEmpty, let error = model.avatarsError {
                    ContentUnavailableView {
                        Label("模型载入失败", systemImage: "theatermasks")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("重试") {
                            Task { await model.loadOwnAvatars(force: true) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                } else if model.ownAvatars.isEmpty, model.avatarsLoaded {
                    ContentUnavailableView(
                        "还没有模型",
                        systemImage: "theatermasks",
                        description: Text("当前账号拥有的公开、私密和隐藏模型会显示在这里。")
                    )
                    .background(Color(uiColor: .systemGroupedBackground))
                } else if filteredAvatars.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                        .background(Color(uiColor: .systemGroupedBackground))
                } else {
                    ScrollView {
                        if let error = model.avatarsError {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(filteredAvatars) { avatar in
                                Button {
                                    selectedAvatar = avatar
                                } label: {
                                    AvatarGridCell(avatar: avatar)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                    .refreshable {
                        await model.loadOwnAvatars(force: true)
                    }
                }
            }
            .navigationTitle("我的模型")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "搜索模型名称…")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if model.avatarsLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            Task { await model.loadOwnAvatars(force: true) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新模型")
                    }
                }
            }
            .task {
                await model.loadOwnAvatars()
            }
            .sheet(item: $selectedAvatar) { avatar in
                AvatarDetailSheet(avatarID: avatar.id)
                    .environmentObject(model)
            }
        }
    }
}

private struct AvatarGridCell: View {
    let avatar: AvatarDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AsyncImage(url: URL(string: avatar.thumbnailImageUrl ?? avatar.imageUrl ?? "")) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else if phase.error != nil {
                    ZStack {
                        Color(uiColor: .tertiarySystemFill)
                        Image(systemName: "theatermasks")
                            .font(.title)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ZStack {
                        Color(uiColor: .tertiarySystemFill)
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text(avatar.name ?? avatar.id)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(avatar.authorName ?? "未知作者")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }
}

private struct AvatarDetailSheet: View {
    let avatarID: String
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showRename = false
    @State private var draftName = ""

    private var avatar: AvatarDTO? {
        model.ownAvatars.first(where: { $0.id == avatarID })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let avatar {
                    VStack(alignment: .leading, spacing: 14) {
                        AsyncImage(url: URL(string: avatar.imageUrl ?? avatar.thumbnailImageUrl ?? "")) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFit()
                            } else if phase.error != nil {
                                ZStack {
                                    Color(uiColor: .tertiarySystemFill)
                                    Image(systemName: "theatermasks")
                                        .font(.largeTitle)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(height: 280)
                            } else {
                                ZStack {
                                    Color(uiColor: .tertiarySystemFill)
                                    ProgressView()
                                }
                                .frame(height: 280)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        CardView {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(avatar.name ?? avatar.id)
                                    .font(.title3.bold())
                                    .foregroundStyle(.primary)
                                LabeledContent("作者", value: avatar.authorName ?? "—")
                                LabeledContent("发布状态", value: releaseStatusLabel(avatar.releaseStatus))
                                LabeledContent("Avatar ID", value: avatar.id)
                                    .textSelection(.enabled)
                                if let description = avatar.description, !description.isEmpty {
                                    Divider()
                                    Text(description)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                }
                            }
                        }

                        VStack(spacing: 10) {
                            Button {
                                draftName = avatar.name ?? ""
                                showRename = true
                            } label: {
                                Label("重命名", systemImage: "pencil")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                UIPasteboard.general.string = avatar.id
                                model.showToast("Avatar ID 已复制")
                            } label: {
                                Label("复制 Avatar ID", systemImage: "doc.on.doc")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)

                            if let url = URL(string: "https://vrchat.com/home/avatar/\(avatar.id)") {
                                Link(destination: url) {
                                    Label("在 VRChat 网页打开", systemImage: "safari.fill")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("模型详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
            .alert("修改模型名称", isPresented: $showRename) {
                TextField("模型名称", text: $draftName)
                Button("确定") {
                    let name = draftName
                    Task {
                        _ = await model.renameAvatar(id: avatarID, newName: name)
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("名称不能为空，最多 64 个字符")
            }
        }
    }

    private func releaseStatusLabel(_ status: String?) -> String {
        switch status {
        case "public": return "公开"
        case "private": return "私密"
        case "hidden": return "隐藏"
        case let value? where !value.isEmpty: return value
        default: return "—"
        }
    }
}

