import SwiftUI
import UIKit

struct AvatarView: View {
    let primaryURL: String?
    let fallbackURL: String?
    let name: String
    let size: CGFloat

    var body: some View {
        Group {
            if let url = validURL(primaryURL) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        fallbackImage
                    case .empty:
                        ZStack {
                            placeholder
                            ProgressView().controlSize(.small)
                        }
                    @unknown default:
                        fallbackImage
                    }
                }
            } else {
                fallbackImage
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .accessibilityLabel("\(name) 的头像")
    }

    @ViewBuilder
    private var fallbackImage: some View {
        if let url = validURL(fallbackURL) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    placeholder
                case .empty:
                    placeholder
                @unknown default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.38, green: 0.28, blue: 0.82), Color(red: 0.20, green: 0.48, blue: 0.80)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(String(name.prefix(1)).uppercased())
                .font(.system(size: max(14, size * 0.38), weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
    }

    private func validURL(_ value: String?) -> URL? {
        guard let value, !value.isEmpty else { return nil }
        return URL(string: value)
    }
}

