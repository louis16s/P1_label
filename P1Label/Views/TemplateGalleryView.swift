import SwiftUI

struct TemplateGalleryView: View {
    let useTemplate: (DocumentTemplate) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var previews: [DocumentTemplate: CGImage] = [:]
    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Label("标签模板", systemImage: "square.grid.3x3")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("先看黑白效果，再挑一张开始编辑")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                LazyVGrid(columns: Self.columns, spacing: 12) {
                    ForEach(DocumentTemplate.gallery) { template in
                        TemplateCard(template: template, thumbnail: previews[template]) {
                            useTemplate(template)
                        }
                    }
                }
                .padding(2)
            }
        }
        .padding(22)
        .frame(width: 708, height: 565)
        .task {
            for template in DocumentTemplate.gallery {
                if Task.isCancelled { return }
                let result = await Task.detached(priority: .userInitiated) {
                    try? TemplateThumbnail.render(template.makeDocument())
                }.value
                guard !Task.isCancelled else { return }
                previews[template] = result
            }
        }
    }
}

private struct TemplateCard: View {
    let template: DocumentTemplate
    let thumbnail: CGImage?
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        let paper = template.paperSize
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(nsColor: .underPageBackgroundColor))
                    if let thumbnail {
                        Image(decorative: thumbnail, scale: 1)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .overlay { Rectangle().strokeBorder(Color.black.opacity(0.16)) }
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                            .padding(9)
                    } else {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .frame(height: 83)
                .accessibilityHidden(true)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(template.displayName).font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(paper.displayName).font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(template.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.52), in: RoundedRectangle(cornerRadius: 11))
            .overlay {
                RoundedRectangle(cornerRadius: 11)
                    .strokeBorder(hovered ? Color.accentColor : Color.primary.opacity(0.15))
            }
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel(template.displayName)
        .accessibilityHint("\(paper.displayName)，\(template.caption)")
    }
}

enum TemplateThumbnail {
    static func render(_ document: LabelDocument) throws -> CGImage? {
        let raster = try LabelRasterizer.raster(document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0)
        let image = try PrintPreviewImage.make(raster: raster)
        let width = document.paper.pixelWidth
        return image.cropping(to: CGRect(x: raster.width - width, y: 0, width: width, height: raster.height))
    }
}
