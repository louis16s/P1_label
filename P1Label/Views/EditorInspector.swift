import AppKit
import SwiftUI

struct CodeEditRequest: Equatable {
    let layerID: UUID
    private let token = UUID()

    init(layerID: UUID) { self.layerID = layerID }
}

enum EditorInspectorSection: String, CaseIterable, Identifiable {
    case editing = "编辑"
    case paper = "纸张"
    case batch = "批量"
    var id: Self { self }
}

struct EditorInspector: View {
    static let preferredWidth: CGFloat = 270
    private static let panelInset: CGFloat = 20

    @Bindable var model: AppModel
    @Binding var zoom: Double
    var codeEditRequest: CodeEditRequest? = nil
    @AppStorage("nudgeStep") private var nudgeStep = 0.1
    @AppStorage("snapToGrid") private var snapToGrid = true
    @AppStorage("snapToObjects") private var snapToObjects = true
    @State private var isPrintOffsetExpanded = false
    var body: some View {
        VStack(spacing: 0) {
            inspectorHeader
            Divider()
            if model.showsPrinterSettings {
                printerSettingsPane
            } else {
                switch model.inspectorSection {
                case .editing:
                    if let layer = selectedLayerBinding {
                        layerForm(layer)
                    } else {
                        emptyEditingPane
                    }
                case .paper:
                    paperForm
                case .batch:
                    InspectorBatchPane(model: model)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: codeEditRequest) { _, request in
            if let request, request.layerID == model.selectedLayerID {
                model.showsPrinterSettings = false
                model.inspectorSection = .editing
            }
        }
        .onChange(of: model.selectedLayerID) { previous, selected in
            if previous != selected, selected != nil, model.inspectorSection == .paper, !model.showsPrinterSettings {
                model.inspectorSection = .editing
            }
        }
    }

    private var printerSettingsPane: some View {
        VStack(spacing: 0) {
            HStack {
                Label("打印机设置", systemImage: "printer")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 5)
                inspectorButton("关闭打印机设置", icon: "xmark", enabled: true) {
                    model.showsPrinterSettings = false
                }
            }
            .padding(.horizontal, Self.panelInset)
            .padding(.vertical, 5)
            Divider()
            PrinterView(model: model)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var emptyEditingPane: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("未选择元素", systemImage: "cursorarrow")
                .font(.subheadline.weight(.semibold))
            Text("在画布点选一个元素即可编辑")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("纸张设置") { model.inspectorSection = .paper }
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Self.panelInset)
        .padding(.vertical, 12)
    }

    private var inspectorHeader: some View {
        VStack(spacing: 5) {
            ToolbarCapsule(height: 28) {
                HStack(spacing: 4) {
                    zoomControls
                    Spacer(minLength: 4)
                    Divider().frame(height: 15).padding(.horizontal, 3)
                    inspectorButton("撤销", icon: "arrow.uturn.backward", enabled: model.canUndo, action: model.undo)
                    inspectorButton("重做", icon: "arrow.uturn.forward", enabled: model.canRedo, action: model.redo)
                }
            }
            HStack(spacing: 2) {
                ForEach(EditorInspectorSection.allCases) { item in
                    let isSelected = !model.showsPrinterSettings && model.inspectorSection == item
                    Button {
                        model.showsPrinterSettings = false
                        model.inspectorSection = item
                    } label: {
                        Text(verbatim: item.rawValue)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 24)
                            .background(isSelected ? Color.accentColor : Color.clear, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(2)
            .frame(maxWidth: .infinity)
            .background(Color.primary.opacity(0.07), in: Capsule())
            .accessibilityElement(children: .contain)
            .accessibilityLabel("右侧面板")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Self.panelInset)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    private func layerForm(_ layer: Binding<LabelLayer>) -> some View {
        Form {
            Section {
                if model.selectedLayerIDs.count > 1 {
                    LabeledContent("多选", value: "\(model.selectedLayerIDs.count) 个元素")
                }
                LayerContentFields(
                    layer: layer,
                    codeEditRequest: codeEditRequest?.layerID == layer.wrappedValue.id ? codeEditRequest : nil
                )
                    .disabled(layer.wrappedValue.isLocked)
                HStack(spacing: 10) {
                    Toggle("隐藏", isOn: layer.isHidden)
                        .help("隐藏元素，不参与打印")
                    Toggle("锁定", isOn: layer.isLocked)
                        .help("防止误改或移动")
                }
            }

            Section {
                coordinateRow("位置", first: ("X", layer.x), second: ("Y", layer.y))
                if layer.wrappedValue.kind == .line {
                    LabeledContent("方向") {
                        HStack(spacing: 5) {
                            Button("水平") { layer.wrappedValue = LabelLineGeometry.aligned(layer.wrappedValue, vertical: false) }
                            Button("垂直") { layer.wrappedValue = LabelLineGeometry.aligned(layer.wrappedValue, vertical: true) }
                        }
                        .buttonStyle(.bordered)
                    }
                    if layer.wrappedValue.lineUsesEndpoints {
                        LabeledContent("长度 (mm)") {
                            TextField("长度", value: layer.width, format: .number.precision(.fractionLength(0...2)))
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .frame(width: 54)
                        }
                    }
                } else {
                    coordinateRow("尺寸", first: ("宽", layer.width), second: ("高", layer.height))
                }
                LabeledContent("旋转 (°)") {
                    TextField("旋转角度", value: layer.rotation, format: .number.precision(.fractionLength(0...1)))
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(width: 54)
                }
                HStack(spacing: 5) {
                    alignmentButton("align.horizontal.left", "左对齐", .left)
                    alignmentButton("align.horizontal.center", "水平居中", .horizontalCenter)
                    alignmentButton("align.horizontal.right", "右对齐", .right)
                    Divider().frame(height: 20)
                    alignmentButton("align.vertical.top", "顶对齐", .top)
                    alignmentButton("align.vertical.center", "垂直居中", .verticalCenter)
                    alignmentButton("align.vertical.bottom", "底对齐", .bottom)
                }
                DisclosureGroup("微调与吸附") {
                    Picker("移动步长", selection: $nudgeStep) {
                        Text("0.1 mm").tag(0.1)
                        Text("0.5 mm").tag(0.5)
                        Text("1 mm").tag(1.0)
                    }
                    LabeledContent("移动") {
                        NudgePad(step: nudgeStep) { dx, dy in
                            model.nudgeSelectedLayer(dx: dx, dy: dy)
                        }
                    }
                    Toggle("吸附网格", isOn: $snapToGrid)
                    Toggle("吸附纸边与元素", isOn: $snapToObjects)
                }
            }
            .disabled(layer.wrappedValue.isLocked)
        }
        .id(layer.wrappedValue.id)
        .formStyle(.grouped)
        .controlSize(.small)
        // Let SwiftUI manage selection and text focus here. The blank-area
        // AppKit monitor misidentifies these SwiftUI fields as blank space.
    }

    private var paperForm: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("纸张尺寸")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 10)

                HStack(spacing: 8) {
                    Text("尺寸 (mm)")
                    Spacer(minLength: 4)
                    coordinateField("宽", value: $model.document.paper.widthMM)
                    coordinateField("高", value: $model.document.paper.heightMM)
                }
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 28)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))

                DisclosureGroup(isExpanded: $isPrintOffsetExpanded) {
                    VStack(alignment: .leading, spacing: 6) {
                        offsetRow("左右偏移", value: $model.calibrationOffsetX)
                        offsetRow("上下偏移", value: $model.calibrationOffsetY)
                        Text("以 mm 为单位，负值向左或向上；标签纸按打印头右侧对齐")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 6)
                } label: {
                    Text(model.hasNonZeroPrintOffset ? "打印偏移 · 已调整" : "打印偏移")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(minHeight: 28)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
            }
            .padding(.horizontal, Self.panelInset)
            .padding(.vertical, 10)
        }
        .controlSize(.small)
        .background(InspectorFocusBridge())
    }

    private func offsetRow(_ title: String, value: Binding<Double>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField(title, value: value, format: .number.precision(.fractionLength(1)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 50)
                Stepper(title, value: value, in: -10...10, step: 0.1)
                    .labelsHidden()
            }
        }
    }

    private func coordinateRow(
        _ title: String, first: (String, Binding<Double>), second: (String, Binding<Double>)
    ) -> some View {
        LabeledContent("\(title) (mm)") {
            HStack(spacing: 8) {
                coordinateField(first.0, value: first.1)
                coordinateField(second.0, value: second.1)
            }
        }
    }

    private func coordinateField(_ title: String, value: Binding<Double>) -> some View {
        HStack(spacing: 3) {
            Text(verbatim: title).font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(title, value: value, format: .number.precision(.fractionLength(0...2)))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 44)
        }
    }

    private var zoomControls: some View {
        let lowerZoom = CanvasZoom.decrease(from: zoom)
        let higherZoom = CanvasZoom.increase(from: zoom)
        let percentage = CanvasZoom.percent(zoom)
        return HStack(spacing: 3) {
            inspectorButton("缩小画布", icon: "minus.magnifyingglass", enabled: lowerZoom != nil) {
                if let lowerZoom { zoom = lowerZoom }
            }
            Menu {
                ForEach(CanvasZoom.presets, id: \.self) { preset in
                    Button {
                        zoom = Double(preset) / 100
                    } label: {
                        if preset == percentage {
                            Label("\(preset)%", systemImage: "checkmark")
                        } else {
                            Text("\(preset)%")
                        }
                    }
                }
            } label: {
                Text("\(percentage)%")
                    .monospacedDigit()
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .frame(width: 36)
            .accessibilityLabel("画布缩放 \(percentage)%")
            .help("选择缩放比例")
            inspectorButton("放大画布", icon: "plus.magnifyingglass", enabled: higherZoom != nil) {
                if let higherZoom { zoom = higherZoom }
            }
            inspectorButton("适应画布", icon: "arrow.down.right.and.arrow.up.left", enabled: zoom != CanvasZoom.fitted) {
                zoom = CanvasZoom.fitted
            }
        }
    }

    private func inspectorButton(
        _ title: String, icon: String, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.48))
                .frame(width: 24, height: 23)
                .contentShape(Rectangle())
        }
        .buttonStyle(InspectorToolbarButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(title)
        .help(title)
    }

    /// A field ending editing during a reorder or delete must not write into a different layer.
    private var selectedLayerBinding: Binding<LabelLayer>? {
        guard let id = model.selectedLayerID,
              let index = model.document.layers.firstIndex(where: { $0.id == id }) else { return nil }
        let initial = model.document.layers[index]
        func resolve() -> Int? {
            let layers = model.document.layers
            if layers.indices.contains(index), layers[index].id == id { return index }
            return layers.firstIndex { $0.id == id }
        }
        return Binding(
            get: { resolve().map { model.document.layers[$0] } ?? initial },
            set: { updated in
                guard updated.id == id, let current = resolve() else { return }
                if updated != model.document.layers[current] {
                    model.document.layers[current] = updated
                }
            }
        )
    }

    private func alignmentButton(
        _ systemImage: String,
        _ help: String,
        _ alignment: LayerAlignment
    ) -> some View {
        Button {
            model.alignSelection(alignment)
        } label: {
            Image(systemName: systemImage).frame(width: 16, height: 18)
        }
        .buttonStyle(.bordered)
        .help(help)
        .disabled(!model.canAlignSelection)
    }
}

private struct NudgePad: View {
    let step: Double
    let nudge: (Double, Double) -> Void

    var body: some View {
        HStack(spacing: 4) {
            nudgeButton("arrow.left", help: "向左移动") { nudge(-step, 0) }
            nudgeButton("arrow.up", help: "向上移动") { nudge(0, -step) }
            nudgeButton("arrow.down", help: "向下移动") { nudge(0, step) }
            nudgeButton("arrow.right", help: "向右移动") { nudge(step, 0) }
        }
    }

    private func nudgeButton(_ image: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image).frame(width: 21, height: 20)
        }
        .buttonStyle(.bordered)
        .help("\(help) \(step.formatted()) mm")
        .accessibilityLabel(help)
    }
}

private struct LayerContentFields: View {
    @Binding var layer: LabelLayer
    let codeEditRequest: CodeEditRequest?
    @FocusState private var isCodeFieldFocused: Bool
    private static let fontFamilies = NSFontManager.shared.availableFontFamilies

    var body: some View {
        if layer.kind == .text {
            Group {
                VStack(alignment: .leading, spacing: 6) {
                    fieldHeading("文本框")
                    TextField("文本框内容", text: $layer.text, prompt: Text("输入要打印的文字"), axis: .vertical)
                        .labelsHidden()
                        .multilineTextAlignment(.leading)
                        .lineLimit(2...6)
                        .textFieldStyle(.roundedBorder)
                }
                Toggle("文本框自动适应", isOn: $layer.autoFitsText)
                    .help("根据内容调整宽度，碰到纸张右边缘后换行；手动调整宽高会关闭")
                Picker("字体", selection: $layer.fontName) {
                    Text("系统字体").tag(".AppleSystemUIFont")
                    Divider()
                    ForEach(Self.fontFamilies, id: \.self) { family in
                        Text(family).tag(family)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: layer.fontName) { oldValue, newValue in
                    updateAutomaticHeight(oldFamily: oldValue, newFamily: newValue)
                }
                LabeledContent("字号 (mm)") {
                    HStack(spacing: 4) {
                        TextField("字号", value: Binding(
                            get: { layer.fontSizeMM },
                            set: { setFontSize($0) }
                        ), format: .number.precision(.fractionLength(0...3)))
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .frame(width: 44)
                        Stepper(
                            "字号",
                            value: Binding(
                                get: { layer.fontSizeMM },
                                set: { setFontSize($0) }
                            ),
                            in: DocumentLimits.minimumDimensionMM...100,
                            step: 0.1
                        )
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityLabel("调整字号")
                    }
                }
                HStack(spacing: 6) {
                    FormatToggle(title: "粗体", systemImage: "bold", isOn: $layer.isBold)
                    FormatToggle(title: "斜体", systemImage: "italic", isOn: $layer.isItalic)
                    FormatToggle(title: "下划线", systemImage: "underline", isOn: $layer.isUnderline)
                    FormatToggle(title: "删除线", systemImage: "strikethrough", isOn: $layer.isStrikethrough)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("文本格式")
                .onChange(of: layer.isBold) { oldValue, newValue in
                    updateAutomaticHeight(oldBold: oldValue, newBold: newValue)
                }
                .onChange(of: layer.isItalic) { oldValue, newValue in
                    updateAutomaticHeight(oldItalic: oldValue, newItalic: newValue)
                }
                Picker("对齐", selection: $layer.textAlignment) {
                    Label("左对齐", systemImage: "text.alignleft").tag(LabelTextAlignment.leading)
                    Label("居中", systemImage: "text.aligncenter").tag(LabelTextAlignment.center)
                    Label("右对齐", systemImage: "text.alignright").tag(LabelTextAlignment.trailing)
                }
                .pickerStyle(.segmented)
            }
        } else if layer.kind == .qrCode || layer.kind == .barcode {
            codeFields
        } else if layer.kind == .image {
            Group {
                fieldHeading("图片")
                Picker("画布预览", selection: $layer.imagePreviewMode) {
                    ForEach(LabelImagePreviewMode.allCases, id: \.self) {
                        Text($0.displayName).tag($0)
                    }
                }
                .pickerStyle(.segmented)
                Picker("缩放", selection: $layer.imageScaleMode) {
                    ForEach(LabelImageScaleMode.allCases, id: \.self) {
                        Text($0.displayName).tag($0)
                    }
                }
                Picker("黑白算法", selection: $layer.imageAlgorithm) {
                    ForEach(LabelImageAlgorithm.allCases, id: \.self) {
                        Text($0.displayName).tag($0)
                    }
                }
                .pickerStyle(.menu)
                Text(layer.imageAlgorithm.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(value: $layer.imageThreshold, in: 0.05...0.95) {
                    Text(layer.imageAlgorithm == .otsu
                         ? "黑色阈值：自动计算"
                         : "黑色阈值 \(Int((layer.imageThreshold * 100).rounded()))%")
                } minimumValueLabel: {
                    Image(systemName: "sun.max")
                } maximumValueLabel: {
                    Image(systemName: "moon")
                }
                .disabled(layer.imageAlgorithm == .otsu)
                Text(layer.imagePreviewMode == .printResult
                     ? "画布显示最终热敏打印点阵"
                     : "彩色和灰度仅用于编辑预览；打印时仍使用所选黑白算法")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var codeFields: some View {
        let isQR = layer.kind == .qrCode
        let title = isQR ? "二维码内容" : "条形码内容"
        let issue = LabelCodeContent.issue(kind: layer.kind, text: layer.text)
        return VStack(alignment: .leading, spacing: 6) {
            fieldHeading(title)
            Group {
                if isQR {
                    TextField("二维码内容", text: $layer.text, prompt: Text("输入网址或文字"), axis: .vertical)
                        .lineLimit(2...5)
                } else {
                    TextField("条形码内容", text: $layer.text, prompt: Text("例如 P1-0001"))
                }
            }
            .labelsHidden()
            .multilineTextAlignment(.leading)
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(title)
            .accessibilityIdentifier(isQR ? "qr-code-content" : "barcode-content")
            .focused($isCodeFieldFocused)
            Text(issue?.message ?? (isQR ? "可输入网址、中文或其他文字" : "Code 128：输入英文字母、数字或半角符号"))
                .font(.caption)
                .foregroundStyle(issue == nil ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)
            if layer.isLocked {
                Text("解锁后可修改编码内容")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: codeEditRequest) {
            guard codeEditRequest != nil, !layer.isLocked else { return }
            await Task.yield()
            if !Task.isCancelled { isCodeFieldFocused = true }
        }
    }

    private func fieldHeading(_ title: String) -> some View {
        Text(verbatim: title)
            .font(.subheadline.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private func setFontSize(_ size: Double) {
        var updated = layer
        updated.setTextFontSize(size)
        if updated != layer { layer = updated }
    }

    private func updateAutomaticHeight(oldFamily: String, newFamily: String) {
        guard !layer.autoFitsText, LabelTextMetrics.isAutomaticHeight(
            layer.height,
            family: oldFamily,
            fontSizeMM: layer.fontSizeMM,
            isBold: layer.isBold,
            isItalic: layer.isItalic
        ) else { return }
        layer.height = LabelTextMetrics.automaticHeightMM(
            family: newFamily,
            fontSizeMM: layer.fontSizeMM,
            isBold: layer.isBold,
            isItalic: layer.isItalic
        )
    }

    private func updateAutomaticHeight(oldBold: Bool, newBold: Bool) {
        guard !layer.autoFitsText, LabelTextMetrics.isAutomaticHeight(
            layer.height,
            family: layer.fontName,
            fontSizeMM: layer.fontSizeMM,
            isBold: oldBold,
            isItalic: layer.isItalic
        ) else { return }
        layer.height = LabelTextMetrics.automaticHeightMM(
            family: layer.fontName,
            fontSizeMM: layer.fontSizeMM,
            isBold: newBold,
            isItalic: layer.isItalic
        )
    }

    private func updateAutomaticHeight(oldItalic: Bool, newItalic: Bool) {
        guard !layer.autoFitsText, LabelTextMetrics.isAutomaticHeight(
            layer.height,
            family: layer.fontName,
            fontSizeMM: layer.fontSizeMM,
            isBold: layer.isBold,
            isItalic: oldItalic
        ) else { return }
        layer.height = LabelTextMetrics.automaticHeightMM(
            family: layer.fontName,
            fontSizeMM: layer.fontSizeMM,
            isBold: layer.isBold,
            isItalic: newItalic
        )
    }
}

private struct FormatToggle: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Image(systemName: systemImage)
                .frame(width: 18, height: 18)
        }
        .toggleStyle(.button)
        .labelStyle(.iconOnly)
        .help(title)
        .accessibilityLabel(title)
    }
}


private struct InspectorToolbarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.primary.opacity(isEnabled ? (configuration.isPressed ? 0.14 : (isHovered ? 0.07 : 0)) : 0))
            }
            .onHover { isHovered = $0 }
    }
}
