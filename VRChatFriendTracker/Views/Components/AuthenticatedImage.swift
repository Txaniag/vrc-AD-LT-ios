import SwiftUI
import UIKit

struct AuthenticatedImage: View {
    @EnvironmentObject private var model: AppModel
    let urlString: String?
    var requiresAuth = true
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(systemName: "photo")
                    .font(.title)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .task(id: "\(requiresAuth)|\(urlString ?? "")") {
            await load()
        }
    }

    private func load() async {
        image = nil
        failed = false
        guard let urlString, !urlString.isEmpty else {
            failed = true
            return
        }
        guard let data = await model.imageData(for: urlString, requiresAuth: requiresAuth),
              let decoded = UIImage(data: data) else {
            failed = true
            return
        }
        image = decoded
    }
}

