import CoreGraphics
import Foundation
import SwiftUI

struct PrintPreviewSheet: View {
    let document: LabelDocument
    let settings: PrintJobSettings
    let continueToPrint: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var preview: CGImage?
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Label("打印预览", systemImage: "printer")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("\(document.paper.displayName)  ·  \(min(99, max(1, settings.copies))) 份  ·  \(settings.inverted ? "反色" : "黑白")")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Group {
                if let preview {
                    Image(decorative: preview, scale: 1, orientation: .up)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(18)
                        .accessibilityLabel("打印机黑白点阵")
                } else if let errorMessage {
                    ContentUnavailableView("无法生成预览", systemImage: "exclamationmark.triangle",
                                           description: Text(verbatim: errorMessage))
                } else {
                    ProgressView("正在生成预览…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .underPageBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            Text("显示 48 mm 打印头的点阵，窄纸靠右；已计入偏移；实际深浅取决于打印浓度和纸张")
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
            HStack {
                Spacer()
                Button("关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("继续打印…", action: continueToPrint)
                    .buttonStyle(.borderedProminent)
                    .disabled(preview == nil)
            }
        }
        .padding(22)
        .frame(width: 520, height: 430)
        .task { await render() }
    }

    private func render() async {
        let document = document
        let settings = settings
        let worker = Task.detached(priority: .userInitiated) {
            try PrintPreviewImage.make(document: document, settings: settings)
        }
        do {
            let image = try await withTaskCancellationHandler {
                try await worker.value
            } onCancel: {
                worker.cancel()
            }
            if !Task.isCancelled { preview = image }
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled { errorMessage = error.localizedDescription }
        }
    }
}

enum PrintPreviewImage {
    enum PreviewError: LocalizedError {
        case invalidImage
        var errorDescription: String? { "无法读取打印图像" }
    }

    static func make(document: LabelDocument, settings: PrintJobSettings) throws -> CGImage {
        let raster = try LabelRasterizer.raster(document: document,
                                                horizontalOffsetMM: settings.horizontalOffsetMM,
                                                verticalOffsetMM: settings.verticalOffsetMM)
        try Task.checkCancellation()
        let printable = PrintJobBuilder.printableRaster(raster, inverted: settings.inverted)
        return try make(raster: printable)
    }

    static func make(raster: P1Raster) throws -> CGImage {
        let bytes = Data(raster.dots.map { $0 ? UInt8(0) : UInt8(255) })
        try Task.checkCancellation()
        guard let provider = CGDataProvider(data: bytes as CFData),
              let image = CGImage(width: raster.width, height: raster.height, bitsPerComponent: 8,
                                  bitsPerPixel: 8, bytesPerRow: raster.width,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
                                  provider: provider, decode: nil, shouldInterpolate: false,
                                  intent: .defaultIntent) else {
            throw PreviewError.invalidImage
        }
        return image
    }
}
