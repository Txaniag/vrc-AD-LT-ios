import SwiftUI
import UIKit

struct MainTabView: View {
    @State private var selectedTab: AppTab = .friends
    @State private var mountedTabs: Set<AppTab> = [.friends]
    @State private var tabTriggers: [AppTab: Int] = [:]
    @State private var selectionFeedbackCount = 0
    @State private var isKeyboardVisible = false

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                ForEach(AppTab.allCases) { tab in
                    if mountedTabs.contains(tab) {
                        tabDestination(for: tab)
                            .opacity(selectedTab == tab ? 1 : 0)
                            .zIndex(selectedTab == tab ? 1 : 0)
                            .allowsHitTesting(selectedTab == tab)
                            .accessibilityHidden(selectedTab != tab)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaPadding(.bottom, isKeyboardVisible ? 0 : FloatingTabBar.reservedBottomPadding)

            if !isKeyboardVisible {
                FloatingTabBar(
                    selectedTab: $selectedTab,
                    triggers: tabTriggers,
                    feedbackTrigger: selectionFeedbackCount,
                    onSelect: handleTabSelection
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { notification in
            let height = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect)?.height ?? 0
            guard height > 80 else { return }
            withAnimation(.snappy(duration: 0.22)) {
                isKeyboardVisible = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.snappy(duration: 0.22)) {
                isKeyboardVisible = false
            }
        }
    }

    @ViewBuilder
    private func tabDestination(for tab: AppTab) -> some View {
        switch tab {
        case .friends:
            FriendsView()
        case .favorites:
            FavoritesView()
        case .avatars:
            AvatarsView()
        case .prints:
            PrintsView()
        case .profile:
            OwnProfileView()
        }
    }

    private func handleTabSelection(_ tab: AppTab) {
        mountedTabs.insert(tab)
        tabTriggers[tab, default: 0] += 1
        selectionFeedbackCount += 1
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            selectedTab = tab
        }
    }
}
