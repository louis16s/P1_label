import SwiftUI

struct CSVPreviewRow {
    let index: Int
    let fields: [String: String]

    init?(records: [[String: String]], index: Int, serialStart: Int) {
        guard !records.isEmpty else { return nil }
        self.index = min(max(0, index), records.count - 1)
        var record = records[self.index]
        // Match AppModel.prepareBatchPrint, including a CSV column named 序号.
        record["序号"] = String(serialStart + self.index)
        fields = record
    }

    func content(for layers: [LabelLayer]) -> [LabelLayer] {
        layers.compactMap { layer in
            guard !layer.isHidden else { return nil }
            switch layer.kind {
            case .text, .barcode, .qrCode:
                var preview = layer
                preview.text = PrintJobBuilder.substituteFields(in: layer.text, record: fields)
                return preview
            case .image, .rectangle, .ellipse, .line:
                return nil
            }
        }
    }
}

struct CSVBatchPreview: View {
    let model: AppModel
    @State private var index = 0

    var body: some View {
        let records = model.batchRecords
        if let row = CSVPreviewRow(records: records, index: index, serialStart: model.serialStart) {
            let layers = row.content(for: model.document.layers)
            let missing = PrintJobBuilder.missingBatchFields(
                PrintJobBuilder.batchFieldNames(in: model.document.layers), in: row.fields
            )
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("批量预览").font(.headline)
                    Spacer()
                    Stepper("第 \(row.index + 1) / \(records.count) 行", value: Binding(
                        get: { row.index },
                        set: { index = $0 }
                    ), in: 0...(records.count - 1))
                    .monospacedDigit()
                    .fixedSize()
                }
                if !missing.isEmpty {
                    Label("缺少字段：\(missing.joined(separator: "、"))", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                        .help("请核对模板占位符和 CSV 列名；缺少字段的批次不会进入打印确认")
                }
                List {
                    Section("标签内容") {
                        if layers.isEmpty {
                            Text("没有可见的文本框、条码或二维码").foregroundStyle(.secondary)
                        }
                        ForEach(layers) { layer in
                            entry(layer.name, layer.text)
                        }
                    }
                    Section("可用字段") {
                        ForEach(row.fields.keys.sorted(), id: \.self) { key in
                            entry("{{\(key)}}", row.fields[key] ?? "")
                        }
                    }
                }
                .listStyle(.bordered)
                .textSelection(.enabled)
                Text("序号从 \(model.serialStart) 开始生成，覆盖 CSV 中的同名列")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .frame(width: 380, height: 360)
        }
    }

    private func entry(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if value.isEmpty {
                Text("（空值）").italic().foregroundStyle(.secondary)
            } else {
                Text(verbatim: value).lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("\(title)\n\(value)")
    }
}
