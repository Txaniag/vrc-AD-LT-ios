import PhotosUI
import SwiftUI
import UIKit

struct PrintsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selectedPrint: PrintDTO?
    @State private var selectedPhoto: PhotosPickerItem?

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        NavigationStack {
            Group {
                if model.printsLoading, model.prints.isEmpty {
                    ProgressView("正在读取拍立得相册…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemGroupedBackground))
                } else if model.prints.isEmpty, let error = model.printsError {
                    ContentUnavailableView {
                        Label("拍立得载入失败", systemImage: "photo.badge.exclamationmark")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("重试") {
                            Task { await model.loadPrints(force: true) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                } else if model.prints.isEmpty, model.printsLoaded {
                    ContentUnavailableView {
                        Label("还没有拍立得", systemImage: "photo.on.rectangle.angled")
                    } description: {
                        Text("点左上角“上传”，把图片发送到 VRChat 拍立得相册。")
                    } actions: {
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Label("选择图片", systemImage: "photo.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                } else {
                    ScrollView {
                        if let error = model.printsError {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.top, 8)
                        }
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(model.prints) { print in
                                Button {
                                    selectedPrint = print
                                } label: {
                                    PrintGridCell(print: print)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                    }
                    .background(Color(uiColor: .systemGroupedBackground))
                    .refreshable {
                        await model.loadPrints(force: true)
                    }
                }
            }
            .navigationTitle("拍立得")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        if model.uploadPrintInProgress {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("上传", systemImage: "plus")
                        }
                    }
                    .disabled(model.uploadPrintInProgress)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if model.printsLoading {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            Task { await model.loadPrints(force: true) }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("刷新拍立得")
                    }
                }
            }
            .task {
                await model.loadPrints()
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                Task {
                    await upload(item)
                    selectedPhoto = nil
                }
            }
            .fullScreenCover(item: $selectedPrint) { print in
                PrintViewer(print: print) {
                    selectedPrint = nil
                    Task {
                        _ = await model.deletePrint(id: print.id)
                    }
                }
                .environmentObject(model)
            }
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let jpeg = Self.prepareJPEG(from: data) else {
                model.showToast("读取图片失败")
                return
            }
            _ = await model.uploadPrint(
                imageData: jpeg,
                mimeType: "image/jpeg",
                fileExtension: "jpg"
            )
        } catch {
            model.showToast("读取图片失败：\(error.localizedDescription)")
        }
    }

    private static func prepareJPEG(from data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let maxDimension: CGFloat = 2048
        let longest = max(image.size.width, image.size.height)
        let finalImage: UIImage
        if longest > maxDimension {
            let scale = maxDimension / longest
            let targetSize = CGSize(
                width: max(1, floor(image.size.width * scale)),
                height: max(1, floor(image.size.height * scale))
            )
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            finalImage = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: targetSize))
            }
        } else {
            finalImage = image
        }
        return finalImage.jpegData(compressionQuality: 0.9)
    }
}

private struct PrintGridCell: View {
    let print: PrintDTO

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color(uiColor: .tertiarySystemFill)
            AuthenticatedImage(
                urlString: print.files?.image,
                requiresAuth: true,
                contentMode: .fill
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(1, contentMode: .fit)

            if hasCaption {
                LinearGradient(
                    colors: [.clear, .black.opacity(0.72)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                VStack(alignment: .leading, spacing: 2) {
                    if let note = nonEmpty(print.note) {
                        Text(note)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    if let world = nonEmpty(print.worldName) {
                        Text(world)
                            .font(.caption2)
                            .lineLimit(1)
                            .opacity(0.85)
                    }
                }
                .foregroundStyle(.white)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 0.5)
        )
    }

    private var hasCaption: Bool {
        nonEmpty(print.note) != nil || nonEmpty(print.worldName) != nil
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private struct PrintViewer: View {
    let print: PrintDTO
    let onDelete: () -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var failed = false
    @State private var showShare = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(.vertical, 64)
                    .padding(.horizontal, 8)
            } else if failed {
                Label("无法载入图片", systemImage: "photo.badge.exclamationmark")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                ProgressView()
                    .tint(.white)
            }

            VStack(spacing: 0) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .accessibilityLabel("关闭")
                    Spacer()
                    Button(role: .destructive) {
                        showDeleteConfirmation = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.headline)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .accessibilityLabel("删除")
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 10) {
                    if let note = nonEmpty(print.note) {
                        Text(note)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    if let worldName = nonEmpty(print.worldName) {
                        Text(worldName)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    if image != nil {
                        Button {
                            showShare = true
                        } label: {
                            Label("分享 / 保存图片", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: 240)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .task(id: print.id) {
            await loadImage()
        }
        .sheet(isPresented: $showShare) {
            if let image {
                ActivityView(items: [image])
                    .presentationDetents([.medium, .large])
            }
        }
        .confirmationDialog(
            "将永久删除这张拍立得，确定继续？",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                onDelete()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func loadImage() async {
        guard let url = print.files?.image, !url.isEmpty else {
            failed = true
            return
        }
        guard let data = await model.imageData(for: url, requiresAuth: true),
              let decoded = UIImage(data: data) else {
            failed = true
            return
        }
        image = decoded
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
