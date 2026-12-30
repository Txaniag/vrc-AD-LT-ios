import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            Group {
                if model.favoritesLoading, model.favoriteGroups.isEmpty {
                    ProgressView("正在读取收藏世界…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemGroupedBackground))
                } else if model.favoriteGroups.isEmpty, let error = model.favoritesError {
                    ContentUnavailableView {
                        Label("收藏载入失败", systemImage: "star.slash")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("重试") {
                            Task { await model.loadWorldFavorites(force: true) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                } else if model.favoriteGroups.isEmpty, model.favoritesLoaded {
                    ContentUnavailableView(
                        "还没有收藏世界",
                        systemImage: "star",
                        description: Text("在 VRChat 收藏的地图会按文件夹显示在这里。")
                    )
                    .background(Color(uiColor: .systemGroupedBackground))
                } else {
                    List {
                        if let error = model.favoritesError {
                            Section {
                                Label(error, systemImage: "exclamationmark.triangle.fill")
                                    .font(.footnote)
                                    .foregroundStyle(.orange)
                                    .listRowBackground(Color.clear)
                            }
                        }
                        ForEach(model.favoriteGroups) { group in
                            Section {
                                ForEach(group.worlds) { world in
                                    NavigationLink {
                                        WorldDetailView(worldID: world.id)
                                    } label: {
                                        FavoriteWorldRow(world: world)
                                    }
                                }
                            } header: {
                                Text("\(group.name)（\(group.worlds.count)）")
                                    .textCase(nil)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .refreshable {
                        await model.loadWorldFavorites(force: true)
                    }
                }
            }
            .navigationTitle("收藏世界")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if model.favoritesLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            Task { await model.loadWorldFavorites(force: true) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新收藏")
                    }
                }
            }
            .task {
                await model.loadWorldFavorites()
            }
        }
    }
}

private struct FavoriteWorldRow: View {
    let world: World

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: world.thumbnailURL ?? world.imageURL ?? "")) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else if phase.error != nil {
                    ZStack {
                        Color(uiColor: .tertiarySystemFill)
                        Image(systemName: "photo").foregroundStyle(.secondary)
                    }
                } else {
                    ZStack {
                        Color(uiColor: .tertiarySystemFill)
                        ProgressView().controlSize(.small)
                    }
                }
            }
            .frame(width: 100, height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Text(world.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                if let author = world.authorName, !author.isEmpty {
                    Text(author)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    if let capacity = world.capacity {
                        Label("\(capacity) 人", systemImage: "person.3.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let status = releaseStatusLabel(world.releaseStatus) {
                        SmallTag(text: status)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
    }

    private func releaseStatusLabel(_ status: String?) -> String? {
        switch status {
        case "public": return "公开"
        case "private": return "私密"
        case "hidden": return "隐藏"
        default: return nil
        }
    }
}

