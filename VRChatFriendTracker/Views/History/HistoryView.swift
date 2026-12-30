import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showClearConfirmation = false

    var body: some View {
        List {
            if model.history.isEmpty {
                ContentUnavailableView(
                    "暂无记录",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("好友上线、下线、换房间、修改简介或信任等级后会记录在这里。")
                )
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .padding(.top, 50)
            } else {
                ForEach(model.history) { event in
                    let friend = model.friends.first(where: { $0.id == event.friendID })
                    if let friend {
                        NavigationLink {
                            FriendDetailView(friendID: friend.id)
                        } label: {
                            HistoryEventRow(event: event, friend: friend, worlds: model.worlds)
                        }
                    } else {
                        HistoryEventRow(event: event, friend: nil, worlds: model.worlds)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("全部记录（\(model.history.count)）")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("清空", role: .destructive) {
                    showClearConfirmation = true
                }
                .disabled(model.history.isEmpty)
            }
        }
        .confirmationDialog(
            "将删除全部实时动态记录，确定清空？",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("清空", role: .destructive) {
                model.clearHistory()
            }
            Button("取消", role: .cancel) {}
        }
    }
}

