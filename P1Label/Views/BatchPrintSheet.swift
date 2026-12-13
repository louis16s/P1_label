import SwiftUI

struct BatchPrintSheet: View {
    let totalRows: Int
    let copies: Int
    let usesCSV: Bool
    let onSubmit: (BatchPrintPlan, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var printsAll = true
    @State private var rangeText = ""
    @FocusState private var rangeFocused: Bool

    var body: some View {
        let scope: BatchPrintPlan.Scope = printsAll ? .all : .rows(rangeText)
        let result = Result { try BatchPrintPlan(scope: scope, totalRows: totalRows) }
        let plan = try? result.get()

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("批量打印").font(.title2.bold())
                Text(usesCSV ? "CSV · \(totalRows) 行数据（不含表头）" : "连续编号 · \(totalRows) 条记录")
                    .foregroundStyle(.secondary)
            }
            Picker("打印范围", selection: $printsAll) {
                Text("全部").tag(true)
                Text("指定行").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("打印范围")
            .onChange(of: printsAll) { _, all in rangeFocused = !all }

            if !printsAll {
                VStack(alignment: .leading, spacing: 5) {
                    TextField("行号，例如 2–5、8", text: $rangeText)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("要打印的行号")
                        .focused($rangeFocused)
                    if case let .failure(error) = result {
                        Text(error.localizedDescription)
                            .font(.caption)
                            .foregroundStyle(rangeText.isEmpty ? Color.secondary : Color.red)
                    } else {
                        Text("按原始行号打印，重复输入的行只选一次")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if let plan {
                LabeledContent("本次计划") {
                    Text("\(plan.summary) × \(copies) 份，共 \(plan.rows.count * copies) 张")
                        .monospacedDigit()
                }
                if let first = plan.rows.first {
                    Text("试打只发第 \(first) 行的一份；确认纸面无误后，可指定剩余行继续打印")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider()
            HStack {
                Button("取消", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("试打一张…") {
                    if let plan { onSubmit(plan, true) }
                }
                .disabled(plan == nil)
                Button("继续打印…") {
                    if let plan { onSubmit(plan, false) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(plan == nil)
            }
        }
        .padding(24)
        .frame(width: 460)
    }
}
