import SwiftUI
import UIKit

struct DiagnosticsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var checkingSession = false

    private var diagnosticText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return model.diagnostics.map { entry in
            "[\(formatter.string(from: entry.time))] \(entry.tag): \(entry.message)"
        }.joined(separator: "\n")
    }

    var body: some View {
        List {
            Section {
                Button {
                    Task {
                        checkingSession = true
                        _ = await model.verifySession()
                        checkingSession = false
                    }
                } label: {
                    HStack {
                        Label("会话自检（检查当前登录是否仍有效）", systemImage: "checkmark.shield")
                        Spacer()
                        if checkingSession {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(checkingSession)

                if !diagnosticText.isEmpty {
                    Button {
                        UIPasteboard.general.string = diagnosticText
                        model.showToast("诊断信息已复制")
                    } label: {
                        Label("复制全部", systemImage: "doc.on.doc")
                    }
                    ShareLink(item: diagnosticText) {
                        Label("分享诊断信息", systemImage: "square.and.arrow.up")
                    }
                }
            }

            Section("最近 60 条日志") {
                if model.diagnostics.isEmpty {
                    Text("暂无记录")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(model.diagnostics.reversed())) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(entry.tag)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.accentColor)
                                Spacer()
                                Text(TimeUtil.formatClock(entry.time))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Text(entry.message)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("诊断信息")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("清空", role: .destructive) {
                    model.clearDiagnostics()
                }
                .disabled(model.diagnostics.isEmpty)
            }
        }
    }
}
