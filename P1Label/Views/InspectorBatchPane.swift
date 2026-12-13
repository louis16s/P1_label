import SwiftUI

struct InspectorBatchPane: View {
    @Bindable var model: AppModel
    @State private var showsPreview = false
    @State private var session: BatchPrintSession?
    @State private var submission: BatchPrintSubmission?

    var body: some View {
        Form {
            Section("数据来源") {
                if model.batchRecords.isEmpty {
                    LabeledContent("模式", value: "连续编号")
                    Stepper("起始序号：\(model.serialStart)", value: $model.serialStart, in: 0...999_999)
                    Stepper("生成数量：\(model.serialCount)", value: $model.serialCount, in: 1...999)
                    Button("导入 CSV…", systemImage: "tablecells", action: model.requestImportCSV)
                } else {
                    LabeledContent("已导入 CSV", value: "\(model.batchRecords.count) 行")
                    Stepper("起始序号：\(model.serialStart)", value: $model.serialStart, in: 0...999_999)
                    Button("预览数据…", systemImage: "list.bullet.rectangle") { showsPreview = true }
                        .popover(isPresented: $showsPreview) { CSVBatchPreview(model: model) }
                    HStack {
                        Button("替换 CSV…", action: model.requestImportCSV)
                        Spacer()
                        Button("清除", role: .destructive, action: model.clearBatchData)
                            .help("清除 CSV，返回连续编号")
                    }
                }
            }
            Section("打印") {
                Button(action: openPrintSheet) {
                    Label("批量打印…", systemImage: "printer")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canPrepareBatch)
                Text(!hasVisibleLayers
                     ? "先新增一个可见元素"
                     : "下一步可选择打印范围，也可以先试打一张")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Text(model.batchRecords.isEmpty
                     ? "在文本框或条码里输入 {{序号}}，即可生成连续编号"
                     : "在标签里输入 {{字段名}}，即可替换成每行的 CSV 内容")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .controlSize(.small)
        .background(InspectorFocusBridge())
        .sheet(item: $session, onDismiss: {
            guard let submission else { return }
            self.submission = nil
            model.prepareBatchPrint(plan: submission.plan, trial: submission.trial,
                                    expectedRevision: submission.revision, expectedCopies: submission.copies)
        }) { session in
            BatchPrintSheet(totalRows: session.totalRows, copies: session.copies, usesCSV: session.usesCSV) { plan, trial in
                submission = BatchPrintSubmission(plan: plan, trial: trial, revision: session.revision, copies: session.copies)
                self.session = nil
            }
        }
    }

    private var hasVisibleLayers: Bool { model.document.layers.contains { !$0.isHidden } }
    private var canPrepareBatch: Bool { hasVisibleLayers && !model.isSendingPrint && !model.isPreparingPrint }

    private func openPrintSheet() {
        guard canPrepareBatch else { return }
        session = BatchPrintSession(totalRows: model.batchRowCount, copies: model.printCopies,
                                    usesCSV: !model.batchRecords.isEmpty, revision: model.batchDataRevision)
    }
}

private struct BatchPrintSession: Identifiable {
    let id = UUID()
    let totalRows: Int
    let copies: Int
    let usesCSV: Bool
    let revision: UUID
}

private struct BatchPrintSubmission {
    let plan: BatchPrintPlan
    let trial: Bool
    let revision: UUID
    let copies: Int
}
