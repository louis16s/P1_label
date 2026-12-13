import SwiftUI

/// The starter is window UI, never part of the label document or print raster.
struct EmptyLabelStarter: View {
    let addText: () -> Void
    let chooseTemplate: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 5) {
                Label("从这里开始", systemImage: "tag")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("添加文本框，或选一个模板直接改")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 8) {
                Button("添加文本框", systemImage: "character.textbox", action: addText)
                    .buttonStyle(.borderedProminent)
                Button("浏览模板", systemImage: "rectangle.on.rectangle", action: chooseTemplate)
                    .buttonStyle(.bordered)
                    .fixedSize()
            }
            Text("也可以把图片拖进画布")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 17)
        .background(.background, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(.primary.opacity(0.12), lineWidth: 0.7)
                .allowsHitTesting(false)
        }
    }
}
