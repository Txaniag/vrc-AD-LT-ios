import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            FriendsView()
                .tabItem {
                    Label("好友", systemImage: "person.2.fill")
                }

            FavoritesView()
                .tabItem {
                    Label("收藏", systemImage: "star.fill")
                }

            AvatarsView()
                .tabItem {
                    Label("模型", systemImage: "theatermasks.fill")
                }

            PrintsView()
                .tabItem {
                    Label("拍立得", systemImage: "photo.on.rectangle.angled")
                }

            OwnProfileView()
                .tabItem {
                    Label("我的", systemImage: "person.crop.circle.fill")
                }
        }
    }
}

