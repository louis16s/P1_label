import SwiftUI

struct MainToolbar: ToolbarContent {
    @Bindable var model: AppModel
    let showPrintPreview: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            ToolbarCapsule {
                EditableLabelTitle(model: model)
            }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .primaryAction) {
            ToolbarCapsule {
                InsertionToolbar(model: model)
            }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            ToolbarCapsule {
                if model.hasPrintWaitingInPrinterPane {
                    documentTool("继续打印…", icon: "printer") { model.showPrinterSettings() }
                } else {
                    documentTool("打印标签…", icon: "printer.fill", action: model.prepareDocumentPrint)
                        .disabled(model.document.layers.isEmpty || model.isSendingPrint || model.isPreparingPrint)
                }
            }
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            ToolbarCapsule {
                HStack(spacing: 4) {
                    documentTool("新建标签", icon: "doc.badge.plus", action: model.requestNewDocument)
                    documentTool("打开标签…", icon: "folder", action: model.requestOpenDocument)
                    Button(action: model.requestSave) {
                        FloppyDiskIcon()
                            .stroke(style: StrokeStyle(lineWidth: 1.55, lineCap: .round, lineJoin: .round))
                            .frame(width: 16, height: 16)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("保存")
                    .help("保存标签")
                    documentTool("打印机设置", icon: "gearshape") { model.togglePrinterSettings() }
                    documentTool("打印预览", icon: "doc.text.magnifyingglass", action: showPrintPreview)
                        .disabled(!model.document.layers.contains { !$0.isHidden } || model.isSendingPrint || model.isPreparingPrint)
                }
            }
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func documentTool(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title)
        .help(title)
    }
}

struct ToolbarCapsule<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var height: CGFloat = 34
    var width: CGFloat? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 6)
            .frame(minHeight: height)
            .frame(width: width)
            .background {
                Capsule()
                    .fill(colorScheme == .light ? Color.white : Color(nsColor: .controlBackgroundColor))
                    .overlay {
                        Capsule().strokeBorder(.primary.opacity(0.13), lineWidth: 0.5)
                    }
                    .allowsHitTesting(false)
            }
    }
}

private struct FloppyDiskIcon: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x / 16, y: rect.minY + rect.height * y / 16)
        }
        var path = Path()
        path.move(to: point(1, 1))
        path.addLine(to: point(11.5, 1))
        path.addLine(to: point(15, 4.5))
        path.addLine(to: point(15, 15))
        path.addLine(to: point(1, 15))
        path.closeSubpath()
        path.move(to: point(4.5, 1))
        path.addLine(to: point(4.5, 6))
        path.addLine(to: point(10.5, 6))
        path.addLine(to: point(10.5, 1))
        path.move(to: point(4, 15))
        path.addLine(to: point(4, 9))
        path.addLine(to: point(12, 9))
        path.addLine(to: point(12, 15))
        return path
    }
}

private struct InsertionToolbar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 4) {
            tool("新增文本框", icon: "character.textbox", action: model.addTextLayer)
            tool("导入图片", icon: "photo", action: model.requestImportImage)
            tool("新增二维码", icon: "qrcode") { model.addShapeLayer(.qrCode) }
            tool("新增 Code 128 条码", icon: "barcode") { model.addShapeLayer(.barcode) }
            Menu {
                Button("矩形", systemImage: "rectangle") { model.addShapeLayer(.rectangle) }
                Button("圆形", systemImage: "circle") { model.addShapeLayer(.ellipse) }
                Button("直线", systemImage: "line.diagonal") { model.addShapeLayer(.line) }
            } label: {
                Image(systemName: "square.on.circle")
                    .font(.system(size: 15, weight: .medium))
                    .frame(minWidth: 22, minHeight: 26)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("形状")
            .help("添加形状")
        }
    }

    private func tool(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title)
        .help(title)
    }
}

private struct EditableLabelTitle: View {
    @Bindable var model: AppModel
    @State private var isEditing = false
    @State private var draftName = ""
    @State private var editingDocumentID: UUID?
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isEditing {
                TextField("标签名称", text: $draftName)
                    .textFieldStyle(.roundedBorder)
                    .font(.headline)
                    .frame(width: 218)
                    .focused($isFocused)
                    .onSubmit { commit() }
                    .onExitCommand { cancel() }
            } else {
                Button(action: beginEditing) {
                    Text(model.document.name + (model.hasUnsavedChanges ? " — 已编辑" : ""))
                        .font(.headline)
                        .lineLimit(1)
                        .frame(maxWidth: 208, alignment: .leading)
                        .padding(.horizontal, 5)
                        .frame(minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("单击或双击修改标签名称")
                .accessibilityHint("单击或双击修改标签名称")
            }
        }
        .onChange(of: isFocused) { wasFocused, focused in
            if wasFocused, !focused, isEditing {
                commit()
            }
        }
    }

    private func beginEditing() {
        editingDocumentID = model.document.id
        draftName = model.document.name
        isEditing = true
        DispatchQueue.main.async { isFocused = true }
    }

    private func commit() {
        guard isEditing else { return }
        let cleaned = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        isEditing = false
        isFocused = false
        if editingDocumentID == model.document.id {
            model.document.name = cleaned.isEmpty ? "未命名标签" : cleaned
        }
    }

    private func cancel() {
        guard isEditing else { return }
        isEditing = false
        isFocused = false
    }
}
