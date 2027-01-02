import SwiftUI

/// Renders the custom vector icon and selection micro-animation for each tab.
struct TabBarIconView: View {
    let tab: AppTab
    let tint: Color
    let trigger: Int

    var body: some View {
        switch tab {
        case .friends:
            FriendsTabIcon(tint: tint, trigger: trigger)
        case .favorites:
            FavoritesTabIcon(tint: tint, trigger: trigger)
        case .avatars:
            AvatarsTabIcon(tint: tint, trigger: trigger)
        case .prints:
            PrintsTabIcon(tint: tint, trigger: trigger)
        case .profile:
            ProfileTabIcon(tint: tint, trigger: trigger)
        }
    }
}

// MARK: - 1. 好友：圆形人像剪影 3D 球面左右绕转

private struct FriendsAnimValues {
    var circleScale: Double = 1.0
    var offsetX: Double = 0.0
    var offsetY: Double = 0.0
    var silhouetteScaleX: Double = 1.0
}

private struct FriendsTabIcon: View {
    let tint: Color
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        KeyframeAnimator(
            initialValue: FriendsAnimValues(),
            trigger: reduceMotion ? 0 : trigger
        ) { value in
            ZStack {
                Circle()
                    .fill(tint)

                PersonCutoutSilhouette()
                    .fill(.black)
                    .frame(width: 14, height: 15.5)
                    .offset(y: 0.5)
                    .scaleEffect(x: value.silhouetteScaleX, y: 1.0)
                    .offset(x: value.offsetX, y: value.offsetY)
                    .blendMode(.destinationOut)
            }
            .frame(width: 22, height: 22)
            .compositingGroup()
            .clipShape(Circle())
            .scaleEffect(value.circleScale)
        } keyframes: { _ in
            KeyframeTrack(\.circleScale) {
                CubicKeyframe(0.93, duration: 0.06)
                SpringKeyframe(1.07, duration: 0.16, spring: .bouncy)
                SpringKeyframe(1.0, duration: 0.22, spring: .snappy)
            }
            KeyframeTrack(\.offsetX) {
                CubicKeyframe(-14.0, duration: 0.15)
                MoveKeyframe(14.0)
                CubicKeyframe(-1.4, duration: 0.16)
                SpringKeyframe(0.0, duration: 0.13, spring: .snappy)
            }
            KeyframeTrack(\.offsetY) {
                CubicKeyframe(1.8, duration: 0.15)
                LinearKeyframe(1.8, duration: 0.03)
                SpringKeyframe(0.0, duration: 0.26, spring: .snappy)
            }
            KeyframeTrack(\.silhouetteScaleX) {
                CubicKeyframe(0.28, duration: 0.15)
                MoveKeyframe(0.28)
                CubicKeyframe(1.05, duration: 0.16)
                SpringKeyframe(1.0, duration: 0.13, spring: .snappy)
            }
        }
    }
}

/// Head-and-shoulders cutout path sized for the circular contacts emblem.
private struct PersonCutoutSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let headRadius = rect.width * 0.245
        let headCenter = CGPoint(x: rect.midX, y: rect.height * 0.30)
        path.addEllipse(
            in: CGRect(
                x: headCenter.x - headRadius,
                y: headCenter.y - headRadius,
                width: headRadius * 2,
                height: headRadius * 2
            )
        )

        let shoulderRect = CGRect(
            x: rect.width * 0.08,
            y: rect.height * 0.57,
            width: rect.width * 0.84,
            height: rect.height * 0.42
        )
        path.addPath(
            RoundedRectangle(cornerRadius: shoulderRect.height * 0.5, style: .continuous)
                .path(in: shoulderRect)
        )
        return path
    }
}

// MARK: - 2. 收藏：圆角五角星旋跃 + 星芒脉冲淡出

private struct StarAnimValues {
    var scale: Double = 1.0
    var rotation: Angle = .zero
    var sparkleProgress: Double = 0.0
}

private struct FavoritesTabIcon: View {
    let tint: Color
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sparkleAngles: [Double] = [36, 108, 180, 252, 324]

    var body: some View {
        KeyframeAnimator(
            initialValue: StarAnimValues(),
            trigger: reduceMotion ? 0 : trigger
        ) { value in
            let p = value.sparkleProgress
            let sparkleOpacity = p <= 0.01 ? 0.0 : (p < 0.32 ? p / 0.32 : max(0.0, (1.0 - p) / 0.68))
            let sparkleDistance = 8.0 + 5.5 * p

            ZStack {
                ForEach(sparkleAngles, id: \.self) { angle in
                    Capsule()
                        .fill(tint)
                        .frame(width: 1.8, height: max(1.6, 3.6 * (1.0 - 0.35 * p)))
                        .offset(y: -sparkleDistance)
                        .rotationEffect(.degrees(angle))
                        .opacity(sparkleOpacity)
                }

                RoundedStarShape(points: 5, innerRatio: 0.46, cornerRadius: 1.15)
                    .fill(tint)
                    .frame(width: 22, height: 22)
                    .scaleEffect(value.scale)
                    .rotationEffect(value.rotation)
            }
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                CubicKeyframe(0.80, duration: 0.06)
                SpringKeyframe(1.18, duration: 0.17, spring: .bouncy)
                SpringKeyframe(1.0, duration: 0.17, spring: .snappy)
            }
            KeyframeTrack(\.rotation) {
                CubicKeyframe(.degrees(72), duration: 0.36)
                LinearKeyframe(.degrees(72), duration: 0.04)
            }
            KeyframeTrack(\.sparkleProgress) {
                LinearKeyframe(0.0, duration: 0.05)
                CubicKeyframe(1.0, duration: 0.31)
                LinearKeyframe(1.0, duration: 0.04)
            }
        }
    }
}

private struct RoundedStarShape: Shape {
    let points: Int
    let innerRatio: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let count = points * 2
        let center = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.03)
        let outerRadius = min(rect.width, rect.height) * 0.49
        let innerRadius = outerRadius * innerRatio

        let vertices: [CGPoint] = (0..<count).map { index in
            let angle = (Double(index) * .pi / Double(points)) - (.pi / 2.0)
            let radius = index.isMultiple(of: 2) ? outerRadius : innerRadius
            return CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
        }

        var path = Path()
        let firstMid = CGPoint(
            x: (vertices[count - 1].x + vertices[0].x) / 2,
            y: (vertices[count - 1].y + vertices[0].y) / 2
        )
        path.move(to: firstMid)
        for index in 0..<count {
            let current = vertices[index]
            let next = vertices[(index + 1) % count]
            path.addArc(tangent1End: current, tangent2End: next, radius: cornerRadius)
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - 3. 模型：双面具错位弹跳分离

private struct MasksAnimValues {
    var frontScale: Double = 1.0
    var frontOffsetX: Double = 0.0
    var frontOffsetY: Double = 0.0
    var frontTilt: Angle = .zero
    var backOffsetX: Double = 0.0
    var backOffsetY: Double = 0.0
    var backTilt: Angle = .zero
}

private struct AvatarsTabIcon: View {
    let tint: Color
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        KeyframeAnimator(
            initialValue: MasksAnimValues(),
            trigger: reduceMotion ? 0 : trigger
        ) { value in
            ZStack {
                TheaterMaskLayer(tint: tint, isHappy: false)
                    .frame(width: 14, height: 15.5)
                    .rotationEffect(.degrees(10) + value.backTilt)
                    .offset(x: 4.2 + value.backOffsetX, y: -2.0 + value.backOffsetY)

                // Carve a crisp separating gap between the overlapping front and back masks.
                TheaterMaskOutlineShape()
                    .fill(.black)
                    .frame(width: 17.5, height: 19)
                    .rotationEffect(.degrees(-7) + value.frontTilt)
                    .scaleEffect(value.frontScale)
                    .offset(x: -3.2 + value.frontOffsetX, y: 1.8 + value.frontOffsetY)
                    .blendMode(.destinationOut)

                TheaterMaskLayer(tint: tint, isHappy: true)
                    .frame(width: 14.5, height: 16)
                    .rotationEffect(.degrees(-7) + value.frontTilt)
                    .scaleEffect(value.frontScale)
                    .offset(x: -3.2 + value.frontOffsetX, y: 1.8 + value.frontOffsetY)
            }
            .compositingGroup()
        } keyframes: { _ in
            KeyframeTrack(\.frontScale) {
                CubicKeyframe(0.89, duration: 0.06)
                SpringKeyframe(1.13, duration: 0.16, spring: .bouncy)
                SpringKeyframe(1.0, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.frontOffsetX) {
                CubicKeyframe(0.5, duration: 0.06)
                SpringKeyframe(-1.6, duration: 0.16, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.frontOffsetY) {
                CubicKeyframe(1.3, duration: 0.06)
                SpringKeyframe(-2.0, duration: 0.16, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.frontTilt) {
                CubicKeyframe(.degrees(4), duration: 0.06)
                SpringKeyframe(.degrees(-8), duration: 0.16, spring: .bouncy)
                SpringKeyframe(.zero, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.backOffsetX) {
                CubicKeyframe(-1.0, duration: 0.06)
                SpringKeyframe(2.2, duration: 0.16, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.backOffsetY) {
                CubicKeyframe(0.5, duration: 0.06)
                SpringKeyframe(-1.2, duration: 0.16, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.backTilt) {
                CubicKeyframe(.degrees(-5), duration: 0.06)
                SpringKeyframe(.degrees(11), duration: 0.16, spring: .bouncy)
                SpringKeyframe(.zero, duration: 0.18, spring: .snappy)
            }
        }
    }
}

private struct TheaterMaskLayer: View {
    let tint: Color
    let isHappy: Bool

    var body: some View {
        ZStack {
            TheaterMaskOutlineShape()
                .fill(tint)
            TheaterMaskFeaturesShape(isHappy: isHappy)
                .stroke(.black, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .blendMode(.destinationOut)
        }
        .compositingGroup()
    }
}

private struct TheaterMaskOutlineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: w * 0.12, y: h * 0.10))
        path.addQuadCurve(
            to: CGPoint(x: w * 0.88, y: h * 0.10),
            control: CGPoint(x: w * 0.50, y: h * 0.22)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.50, y: h * 0.96),
            control1: CGPoint(x: w * 0.98, y: h * 0.52),
            control2: CGPoint(x: w * 0.82, y: h * 0.90)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.12, y: h * 0.10),
            control1: CGPoint(x: w * 0.18, y: h * 0.90),
            control2: CGPoint(x: w * 0.02, y: h * 0.52)
        )
        path.closeSubpath()
        return path
    }
}

private struct TheaterMaskFeaturesShape: Shape {
    let isHappy: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height

        // Left and right eye arcs.
        path.move(to: CGPoint(x: w * 0.24, y: h * 0.42))
        path.addQuadCurve(
            to: CGPoint(x: w * 0.42, y: h * 0.42),
            control: CGPoint(x: w * 0.33, y: h * (isHappy ? 0.34 : 0.48))
        )
        path.move(to: CGPoint(x: w * 0.58, y: h * 0.42))
        path.addQuadCurve(
            to: CGPoint(x: w * 0.76, y: h * 0.42),
            control: CGPoint(x: w * 0.67, y: h * (isHappy ? 0.34 : 0.48))
        )

        // Smile or subtle expression arc.
        path.move(to: CGPoint(x: w * 0.34, y: h * 0.66))
        path.addQuadCurve(
            to: CGPoint(x: w * 0.66, y: h * 0.66),
            control: CGPoint(x: w * 0.50, y: h * (isHappy ? 0.80 : 0.58))
        )
        return path
    }
}

// MARK: - 4. 拍立得：叠放相纸错开弹出 + 快门高光扫过

private struct PrintsAnimValues {
    var backOffsetX: Double = 0.0
    var backOffsetY: Double = 0.0
    var backTilt: Angle = .zero
    var frontScale: Double = 1.0
    var frontOffsetY: Double = 0.0
    var frontTilt: Angle = .zero
    var glintProgress: Double = 0.0
}

private struct PrintsTabIcon: View {
    let tint: Color
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        KeyframeAnimator(
            initialValue: PrintsAnimValues(),
            trigger: reduceMotion ? 0 : trigger
        ) { value in
            let glintActive = value.glintProgress > 0.02 && value.glintProgress < 0.98
            let glintX = -18.0 + 36.0 * value.glintProgress

            ZStack {
                RoundedRectangle(cornerRadius: 2.6, style: .continuous)
                    .fill(tint.opacity(0.75))
                    .frame(width: 13.5, height: 15.5)
                    .rotationEffect(.degrees(-11) + value.backTilt)
                    .offset(x: -3.2 + value.backOffsetX, y: -1.3 + value.backOffsetY)

                RoundedRectangle(cornerRadius: 3.2, style: .continuous)
                    .fill(.black)
                    .frame(width: 18, height: 20)
                    .rotationEffect(.degrees(3) + value.frontTilt)
                    .scaleEffect(value.frontScale)
                    .offset(x: 2.2, y: 1.3 + value.frontOffsetY)
                    .blendMode(.destinationOut)

                ZStack {
                    RoundedRectangle(cornerRadius: 2.6, style: .continuous)
                        .fill(tint)

                    // Inner Polaroid photo cutout, leaving the wider bottom chin intact.
                    RoundedRectangle(cornerRadius: 1.3, style: .continuous)
                        .fill(.black)
                        .frame(width: 11.4, height: 9.8)
                        .offset(y: -1.8)
                        .blendMode(.destinationOut)

                    if glintActive {
                        Rectangle()
                            .fill(Color.white.opacity(0.65))
                            .frame(width: 5, height: 26)
                            .rotationEffect(.degrees(26))
                            .offset(x: glintX)
                            .blendMode(.sourceAtop)
                    }
                }
                .frame(width: 15, height: 17)
                .compositingGroup()
                .clipShape(RoundedRectangle(cornerRadius: 2.6, style: .continuous))
                .rotationEffect(.degrees(3) + value.frontTilt)
                .scaleEffect(value.frontScale)
                .offset(x: 2.2, y: 1.3 + value.frontOffsetY)
            }
            .compositingGroup()
        } keyframes: { _ in
            KeyframeTrack(\.backOffsetX) {
                SpringKeyframe(-2.6, duration: 0.16, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.22, spring: .snappy)
            }
            KeyframeTrack(\.backOffsetY) {
                SpringKeyframe(-1.4, duration: 0.16, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.22, spring: .snappy)
            }
            KeyframeTrack(\.backTilt) {
                SpringKeyframe(.degrees(-12), duration: 0.16, spring: .bouncy)
                SpringKeyframe(.zero, duration: 0.22, spring: .snappy)
            }
            KeyframeTrack(\.frontScale) {
                CubicKeyframe(0.91, duration: 0.05)
                SpringKeyframe(1.11, duration: 0.16, spring: .bouncy)
                SpringKeyframe(1.0, duration: 0.19, spring: .snappy)
            }
            KeyframeTrack(\.frontOffsetY) {
                CubicKeyframe(1.0, duration: 0.05)
                SpringKeyframe(-2.2, duration: 0.16, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.19, spring: .snappy)
            }
            KeyframeTrack(\.frontTilt) {
                SpringKeyframe(.degrees(6), duration: 0.16, spring: .bouncy)
                SpringKeyframe(.zero, duration: 0.24, spring: .snappy)
            }
            KeyframeTrack(\.glintProgress) {
                LinearKeyframe(0.0, duration: 0.08)
                CubicKeyframe(1.0, duration: 0.28)
                LinearKeyframe(1.0, duration: 0.04)
            }
        }
    }
}

// MARK: - 5. 我的：个人徽章点头微弹 + 外环双波纹扩散

private struct ProfileAnimValues {
    var badgeScale: Double = 1.0
    var headOffsetY: Double = 0.0
    var ringOneProgress: Double = 0.0
    var ringTwoProgress: Double = 0.0
}

private struct ProfileTabIcon: View {
    let tint: Color
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        KeyframeAnimator(
            initialValue: ProfileAnimValues(),
            trigger: reduceMotion ? 0 : trigger
        ) { value in
            ZStack {
                rippleRing(progress: value.ringOneProgress)
                rippleRing(progress: value.ringTwoProgress)

                ZStack {
                    Circle()
                        .strokeBorder(tint, lineWidth: 1.9)
                        .frame(width: 21.5, height: 21.5)

                    ZStack {
                        // Head with independent subtle nod.
                        Circle()
                            .fill(tint)
                            .frame(width: 6.4, height: 6.4)
                            .offset(y: -2.3 + value.headOffsetY)

                        // Rounded shoulders clipped neatly inside the ring.
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .fill(tint)
                            .frame(width: 12.6, height: 8.6)
                            .offset(y: 6.8)
                    }
                    .frame(width: 18.5, height: 18.5)
                    .clipShape(Circle())
                }
                .scaleEffect(value.badgeScale)
            }
        } keyframes: { _ in
            KeyframeTrack(\.badgeScale) {
                CubicKeyframe(0.89, duration: 0.06)
                SpringKeyframe(1.10, duration: 0.16, spring: .bouncy)
                SpringKeyframe(1.0, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.headOffsetY) {
                CubicKeyframe(1.3, duration: 0.07)
                SpringKeyframe(-1.6, duration: 0.15, spring: .bouncy)
                SpringKeyframe(0.0, duration: 0.18, spring: .snappy)
            }
            KeyframeTrack(\.ringOneProgress) {
                CubicKeyframe(1.0, duration: 0.34)
                LinearKeyframe(1.0, duration: 0.06)
            }
            KeyframeTrack(\.ringTwoProgress) {
                LinearKeyframe(0.0, duration: 0.09)
                CubicKeyframe(1.0, duration: 0.31)
            }
        }
    }

    private func rippleRing(progress: Double) -> some View {
        let active = progress > 0.01 && progress < 0.99
        let opacity = active ? (1.0 - progress) * 0.72 : 0.0
        return Circle()
            .stroke(tint, lineWidth: max(0.8, 1.6 * (1.0 - 0.5 * progress)))
            .frame(width: 21.5, height: 21.5)
            .scaleEffect(0.95 + 0.50 * progress)
            .opacity(opacity)
    }
}
