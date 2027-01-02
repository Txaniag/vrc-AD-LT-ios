import SwiftUI

/// Floating Liquid Glass tab bar with animated vector icons and drag-scrub selection.
struct FloatingTabBar: View {
    static let reservedBottomPadding: CGFloat = 76

    @Binding var selectedTab: AppTab
    let triggers: [AppTab: Int]
    let feedbackTrigger: Int
    let onSelect: (AppTab) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var pillNamespace
    @State private var barWidth: CGFloat = 0
    @State private var isScrubbing = false
    @State private var lastScrubTab: AppTab?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                tabItemButton(for: tab)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .preference(key: TabBarWidthPreferenceKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(TabBarWidthPreferenceKey.self) { width in
            barWidth = width
        }
        .contentShape(Capsule())
        .coordinateSpace(name: "FloatingTabBarSpace")
        .simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named("FloatingTabBarSpace"))
                .onChanged { value in
                    if !isScrubbing {
                        isScrubbing = true
                        lastScrubTab = selectedTab
                    }
                    let hovered = AppTab.tab(atLocationX: value.location.x, barWidth: barWidth)
                    if hovered != lastScrubTab {
                        lastScrubTab = hovered
                        onSelect(hovered)
                    }
                }
                .onEnded { _ in
                    isScrubbing = false
                    lastScrubTab = nil
                }
        )
        .modifier(LiquidGlassBarModifier())
        .sensoryFeedback(.selection, trigger: feedbackTrigger)
    }

    @ViewBuilder
    private func tabItemButton(for tab: AppTab) -> some View {
        let isSelected = selectedTab == tab
        let tint = itemTint(isSelected: isSelected)

        Button {
            onSelect(tab)
        } label: {
            VStack(spacing: 2) {
                TabBarIconView(
                    tab: tab,
                    tint: tint,
                    trigger: triggers[tab, default: 0]
                )
                .frame(width: 26, height: 26)

                Text(tab.title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background {
                if isSelected {
                    Capsule()
                        .fill(activePillFill)
                        .overlay(
                            Capsule()
                                .strokeBorder(activePillBorder, lineWidth: 0.5)
                        )
                        .scaleEffect(isScrubbing ? 1.05 : 1.0)
                        .matchedGeometryEffect(id: "ActiveTabPill", in: pillNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func itemTint(isSelected: Bool) -> Color {
        if isSelected {
            return Color.accentColor
        }
        return colorScheme == .dark ? Color.white.opacity(0.82) : Color.primary.opacity(0.75)
    }

    private var activePillFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.065)
    }

    private var activePillBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.06)
    }
}

private struct LiquidGlassBarModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer {
                content
                    .glassEffect(.regular.interactive(), in: Capsule())
            }
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.08),
                            lineWidth: 0.5
                        )
                )
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.14), radius: 16, y: 6)
        }
    }
}

private struct TabBarWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
