import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct EditorView: View {
    @Bindable var model: AppModel
    @State private var zoom = CanvasZoom.fitted
    @State private var codeEditRequest: CodeEditRequest?

    var body: some View {
        HStack(spacing: 0) {
            EditableCanvas(
                document: $model.document,
                selection: $model.selectedLayerID,
                selections: $model.selectedLayerIDs,
                zoom: $zoom,
                moveSelection: model.nudgeSelectedLayer,
                commitLayerMove: model.moveCanvasLayer,
                deleteSelection: model.deleteSelectedLayer,
                beginEditTransaction: model.beginDocumentEditTransaction,
                endEditTransaction: model.endDocumentEditTransaction,
                importImages: model.importImages,
                addFirstText: model.addTextLayer,
                chooseTemplate: { model.showsTemplateGallery = true },
                editCode: { codeEditRequest = CodeEditRequest(layerID: $0) }
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            EditorInspector(model: model, zoom: $zoom, codeEditRequest: codeEditRequest)
                .frame(width: EditorInspector.preferredWidth)
        }
        .navigationTitle("")
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Label(model.document.paper.displayName, systemImage: "doc")
                    .monospacedDigit()
                Text("\(model.document.layers.count) 个元素")
                Spacer(minLength: 8)
                if model.isImportingImages {
                    ProgressView().controlSize(.small)
                    Text("正在导入图片…")
                }
                if model.isPreparingPrint {
                    ProgressView().controlSize(.small)
                }
                if !model.printStatus.isEmpty,
                   !["尚未连接打印机", "未连接打印机"].contains(model.printStatus) {
                    Text(model.printStatus)
                        .lineLimit(2)
                        .help(model.printStatus)
                }
                if model.isPreparingPrint {
                    Button("取消生成") { model.cancelPendingPrint() }
                }
                Divider().frame(height: 14)
                Button {
                    model.togglePrinterSettings()
                } label: {
                    Label(model.hasConnectedPrinter ? model.activePrintConnectionName
                          : model.isDiscoveringUSB ? "检测打印机…" : "未连接打印机",
                          systemImage: model.hasConnectedPrinter ? "printer.fill" : "printer")
                    .fixedSize()
                }
                .buttonStyle(.borderless)
                .help("打开打印机设置")
            }
            .foregroundStyle(.secondary)
            .font(.caption)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }
}

private struct EditableCanvas: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var document: LabelDocument
    @Binding var selection: UUID?
    @Binding var selections: Set<UUID>
    @Binding var zoom: Double
    let moveSelection: (Double, Double) -> Void
    let commitLayerMove: (Int, UUID, Double, Double) -> Void
    let deleteSelection: () -> Void
    let beginEditTransaction: () -> Void
    let endEditTransaction: () -> Void
    let importImages: ([URL], CGPoint?) -> Void
    let addFirstText: () -> Void
    let chooseTemplate: () -> Void
    let editCode: (UUID) -> Void
    @State private var isImageDropTargeted = false
    @FocusState private var canvasHasKeyboardFocus: Bool
    @State private var editingObjectID: UUID?
    @State private var snapTargets: CanvasSnapTargets?
    @State private var activeGuides = CanvasGuideState.none
    @AppStorage("nudgeStep") private var keyboardStep = 0.1
    @AppStorage("snapToGrid") private var snapToGrid = true
    @AppStorage("snapToObjects") private var snapToObjects = true

    private var paperColor: Color {
        colorScheme == .dark ? Color(red: 0.075, green: 0.080, blue: 0.095) : .white
    }

    private var workAreaColor: Color {
        colorScheme == .dark
            ? Color(red: 0.154, green: 0.160, blue: 0.177)
            : Color(nsColor: .underPageBackgroundColor)
    }

    private var paperOutlineColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.28) : Color.black.opacity(0.20)
    }

    var body: some View {
        GeometryReader { viewport in
            let fitScale = CanvasLayout.fitScale(
                viewport: viewport.size,
                paper: document.paper
            )
            let scale = fitScale * zoom
            let contentSize = CanvasLayout.contentSize(
                viewport: viewport.size,
                paper: document.paper,
                scale: scale
            )

            ScrollView([.horizontal, .vertical]) {
                ZStack {
                    Rectangle()
                        .fill(workAreaColor)
                        .contentShape(Rectangle())
                        .onTapGesture { clearSelection() }

                    paperCanvas(scale: scale)
                        .overlay {
                            if isImageDropTargeted {
                                Rectangle()
                                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                                    .allowsHitTesting(false)
                            }
                        }
                    if document.layers.isEmpty, !isImageDropTargeted {
                        EmptyLabelStarter(addText: addFirstText, chooseTemplate: chooseTemplate)
                            .padding(18)
                    }
                }
                .frame(width: contentSize.width, height: contentSize.height)
                .dropDestination(for: URL.self) { urls, location in
                    let files = urls.filter { url in
                        guard url.isFileURL,
                              let type = UTType(filenameExtension: url.pathExtension) else { return false }
                        return type.conforms(to: .image) || type.conforms(to: .pdf)
                    }
                    guard !files.isEmpty else { return false }
                    let x = (location.x - (contentSize.width - document.paper.widthMM * scale) / 2) / scale
                    let y = (location.y - (contentSize.height - document.paper.heightMM * scale) / 2) / scale
                    importImages(files, CGPoint(x: x, y: y))
                    canvasHasKeyboardFocus = true
                    return true
                } isTargeted: {
                    isImageDropTargeted = $0
                }
            }
            .defaultScrollAnchor(.center, for: .sizeChanges)
            .scrollIndicators(contentSize.width > viewport.size.width || contentSize.height > viewport.size.height
                              ? .visible : .hidden)
            .accessibilityIdentifier("label-editor-canvas")
            .background(workAreaColor)
            .focusable()
            .focusEffectDisabled()
            .focused($canvasHasKeyboardFocus)
            .onMoveCommand { direction in
                guard !selections.isEmpty else { return }
                switch direction {
                case .left: moveSelection(-keyboardStep, 0)
                case .right: moveSelection(keyboardStep, 0)
                case .up: moveSelection(0, -keyboardStep)
                case .down: moveSelection(0, keyboardStep)
                @unknown default: break
                }
            }
        }
    }

    private func paperCanvas(scale: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(paperColor)
                .overlay { Rectangle().strokeBorder(paperOutlineColor, lineWidth: 1) }
                .allowsHitTesting(false)
            alignmentGuides(scale: scale)
            ForEach($document.layers) { $layer in
                CanvasLayer(
                    layer: $layer,
                    isSelected: selections.contains(layer.id),
                    isEditing: editingObjectID == layer.id,
                    scale: scale,
                    keyboardStep: keyboardStep,
                    snapToGrid: snapToGrid,
                    paperWidth: document.paper.widthMM,
                    paperHeight: document.paper.heightMM,
                    paperColor: paperColor,
                    moveSelection: moveSelection,
                    deleteSelection: deleteSelection,
                    beginDrag: { beginLayerDrag(layer.id) },
                    moveLayer: { x, y in moveLayer(layer.id, proposedX: x, proposedY: y) },
                    endDrag: endLayerDrag,
                    beginEditTransaction: beginEditTransaction,
                    endEditTransaction: endEditTransaction
                ) { additive in
                    select(layer.id, additive: additive)
                } beginEditing: {
                    select(layer.id, additive: false)
                    editingObjectID = layer.kind == .text ? layer.id : nil
                    if layer.kind == .qrCode || layer.kind == .barcode {
                        editCode(layer.id)
                    }
                } endEditing: {
                    if editingObjectID == layer.id {
                        editingObjectID = nil
                    }
                }
            }
        }
        .frame(
            width: document.paper.widthMM * scale,
            height: document.paper.heightMM * scale,
            alignment: .topLeading
        )
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }

    @ViewBuilder
    private func alignmentGuides(scale: Double) -> some View {
        if let x = activeGuides.verticalMM {
            Rectangle()
                .fill(Color.accentColor.opacity(0.75))
                .frame(width: 1, height: document.paper.heightMM * scale)
                .position(x: x * scale, y: document.paper.heightMM * scale / 2)
                .allowsHitTesting(false)
        }
        if let y = activeGuides.horizontalMM {
            Rectangle()
                .fill(Color.accentColor.opacity(0.75))
                .frame(width: document.paper.widthMM * scale, height: 1)
                .position(x: document.paper.widthMM * scale / 2, y: y * scale)
                .allowsHitTesting(false)
        }
    }

    private func beginLayerDrag(_ id: UUID) {
        beginEditTransaction()
        activeGuides = .none
        snapTargets = snapToObjects
            ? CanvasSnapTargets.make(
                paper: document.paper,
                layers: document.layers,
                excluding: id
            )
            : nil
    }

    private func moveLayer(_ id: UUID, proposedX: Double, proposedY: Double) {
        guard let index = document.layers.firstIndex(where: { $0.id == id }) else { return }
        let layer = document.layers[index]
        let targets: CanvasSnapTargets
        if snapToObjects {
            targets = snapTargets ?? CanvasSnapTargets.make(
                paper: document.paper,
                layers: document.layers,
                excluding: id
            )
        } else {
            targets = CanvasSnapTargets(horizontal: [], vertical: [])
        }
        let result = targets.snap(
            x: proposedX,
            y: proposedY,
            layerSize: CGSize(width: layer.width, height: layer.height),
            paper: document.paper,
            allowsOverflow: layer.kind == .text,
            gridStep: snapToGrid ? 0.5 : nil
        )
        if activeGuides != result.guides {
            activeGuides = result.guides
        }
        commitLayerMove(index, id, result.x, result.y)
    }

    private func endLayerDrag() {
        endEditTransaction()
        snapTargets = nil
        activeGuides = .none
    }


    private func select(_ id: UUID, additive: Bool) {
        if additive {
            if selections.contains(id) {
                selections.remove(id)
                if selection == id {
                    selection = selections.first
                }
            } else {
                selections.insert(id)
                selection = id
            }
            editingObjectID = nil
            return
        }
        if selection != id || selections.count != 1 {
            editingObjectID = nil
        }
        selections = [id]
        selection = id
    }

    private func clearSelection() {
        selection = nil
        selections = []
        editingObjectID = nil
    }
}

private struct CanvasLayer: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var layer: LabelLayer
    let isSelected: Bool
    let isEditing: Bool
    let scale: Double
    let keyboardStep: Double
    let snapToGrid: Bool
    let paperWidth: Double
    let paperHeight: Double
    let paperColor: Color
    let moveSelection: (Double, Double) -> Void
    let deleteSelection: () -> Void
    let beginDrag: () -> Void
    let moveLayer: (Double, Double) -> Void
    let endDrag: () -> Void
    let beginEditTransaction: () -> Void
    let endEditTransaction: () -> Void
    let select: (Bool) -> Void
    let beginEditing: () -> Void
    let endEditing: () -> Void
    @State private var dragStart: CGPoint?
    @State private var resizeStart: LayerRect?
    @State private var lineDragStart: LabelLayer?
    @FocusState private var isTextFocused: Bool

    private var editorInk: Color { colorScheme == .dark ? Color(white: 0.94) : .black }

    var body: some View {
        rendered
            .opacity(layer.isHidden ? 0.35 : 1)
            .frame(
                width: max(2, layer.width * scale),
                height: max(2, layer.height * scale),
                alignment: .topLeading
            )
            .background {
                if layer.kind == .text, isSelected {
                    Rectangle()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.94))
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if isSelected {
                    Rectangle()
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .overlay {
                if !isEditing {
                    CanvasLayerInputCapture(
                        normalStep: keyboardStep,
                        onSingleClick: select,
                        onDoubleClick: {
                            if !layer.isLocked, [.text, .qrCode, .barcode].contains(layer.kind) {
                                beginEditing()
                            } else {
                                select(false)
                            }
                        },
                        onMove: { dx, dy in
                            guard !layer.isLocked else { return }
                            moveSelection(dx, dy)
                        },
                        onDrag: { translation in
                            guard !layer.isLocked else { return }
                            if dragStart == nil {
                                dragStart = CGPoint(x: layer.x, y: layer.y)
                                if !isSelected { select(false) }
                                beginDrag()
                            }
                            guard let dragStart else { return }
                            moveLayer(
                                dragStart.x + translation.width / scale,
                                dragStart.y + translation.height / scale
                            )
                        },
                        onDragEnded: {
                            dragStart = nil
                            endDrag()
                        },
                        onDelete: deleteSelection
                    )
                    .accessibilityLabel(layer.name)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if layer.isLocked {
                    LockBadge(
                        keyboardStep: keyboardStep,
                        select: { select(false) },
                        unlock: {
                            layer.isLocked = false
                            select(false)
                        }
                    )
                    .offset(x: 7, y: 7)
                }
            }
            .overlay {
                if isSelected, !layer.isLocked {
                    if layer.kind == .line {
                        GeometryReader { geometry in
                            ForEach(LabelLineGeometry.End.allCases, id: \.self) { end in
                                ResizeBadge(
                                    keyboardStep: keyboardStep,
                                    select: { select(false) },
                                    title: end == .start ? "拖动直线起点" : "拖动直线终点",
                                    onDrag: { resizeLine(end: end, translation: $0) }
                                )
                                .position(LabelLineGeometry.localEndpoint(
                                    end: end, in: geometry.size, centered: layer.lineUsesEndpoints
                                ))
                            }
                        }
                    } else {
                        ResizeHandles(
                            keyboardStep: keyboardStep,
                            select: { select(false) }
                        ) { handle, translation in
                            resize(handle: handle, translation: translation)
                        }
                        .frame(
                            width: max(2, layer.width * scale),
                            height: max(2, layer.height * scale)
                        )
                    }
                }
            }
            .rotationEffect(.degrees(layer.rotation))
            .position(
                x: (layer.x + layer.width / 2) * scale,
                y: (layer.y + layer.height / 2) * scale
            )
            .onChange(of: isTextFocused) { oldValue, newValue in
                if oldValue, !newValue, isEditing {
                    endEditing()
                }
            }
            .onChange(of: layer.isLocked) { _, isLocked in
                if isLocked, isEditing {
                    endEditing()
                }
            }
            .contextMenu {
                Button(layer.isLocked ? "解锁元素" : "锁定元素",
                       systemImage: layer.isLocked ? "lock.open" : "lock") {
                    layer.isLocked.toggle()
                    select(false)
                }
            }
    }

    private func resizeLine(end: LabelLineGeometry.End, translation: CGSize?) {
        guard let translation else {
            if lineDragStart != nil { endEditTransaction() }
            lineDragStart = nil
            return
        }
        if lineDragStart == nil {
            lineDragStart = layer
            beginEditTransaction()
        }
        guard let original = lineDragStart else { return }
        let origin = LabelLineGeometry.endpoint(end, of: original)
        let proposed = CGPoint(x: snap(origin.x + translation.width / scale),
                               y: snap(origin.y + translation.height / scale))
        if let updated = LabelLineGeometry.drag(
            original, end: end, to: proposed, paper: CGSize(width: paperWidth, height: paperHeight),
            axisTolerance: 6 / scale, snapAngle: NSEvent.modifierFlags.contains(.shift)
        ), updated != layer {
            layer = updated
        }
    }

    private func resize(handle: ResizeHandlePosition, translation: CGSize?) {
        guard let translation else {
            resizeStart = nil
            endEditTransaction()
            return
        }
        if resizeStart == nil {
            beginEditTransaction()
            resizeStart = LayerRect(
                x: layer.x,
                y: layer.y,
                width: layer.width,
                height: layer.height
            )
        }
        guard let resizeStart else { return }
        let dx = translation.width / scale
        let dy = translation.height / scale
        let minimum = 1.0
        let left = resizeStart.x
        let right = resizeStart.x + resizeStart.width
        let top = resizeStart.y
        let bottom = resizeStart.y + resizeStart.height

        var resizedLayer = layer
        if handle.movesLeft {
            let newLeft = min(right - minimum, max(0, snap(left + dx)))
            resizedLayer.x = newLeft
            resizedLayer.width = right - newLeft
        } else if handle.movesRight {
            let newRight = max(left + minimum, min(paperWidth, snap(right + dx)))
            resizedLayer.x = left
            resizedLayer.width = newRight - left
        }

        if handle.movesTop {
            let newTop = min(bottom - minimum, max(0, snap(top + dy)))
            resizedLayer.y = newTop
            resizedLayer.height = bottom - newTop
        } else if handle.movesBottom {
            let newBottom = max(top + minimum, min(paperHeight, snap(bottom + dy)))
            resizedLayer.y = top
            resizedLayer.height = newBottom - top
        }
        if resizedLayer != layer {
            layer = resizedLayer
        }
    }

    private func snap(_ value: Double) -> Double {
        snapToGrid ? (value * 2).rounded() / 2 : value
    }

    private var canvasFont: Font {
        let size = layer.fontSizeMM * scale
        return layer.fontName == ".AppleSystemUIFont" ? .system(size: size) : .custom(layer.fontName, size: size)
    }

    @ViewBuilder private var rendered: some View {
        switch layer.kind {
        case .text:
            if isEditing {
                TextField("文本框", text: $layer.text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(canvasFont)
                    .fontWeight(layer.isBold ? .bold : .regular)
                    .italic(layer.isItalic)
                    .underline(layer.isUnderline)
                    .strikethrough(layer.isStrikethrough)
                    .multilineTextAlignment(layer.textAlignment.swiftUIAlignment)
                    .foregroundStyle(editorInk)
                    .background(paperColor)
                    .focused($isTextFocused)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: layer.textAlignment.frameAlignment)
                    .onAppear {
                        DispatchQueue.main.async { isTextFocused = true }
                    }
                    .onExitCommand { endEditing() }
            } else {
                Text(layer.text.isEmpty ? "文本框" : layer.text)
                    .font(canvasFont)
                    .fontWeight(layer.isBold ? .bold : .regular)
                    .italic(layer.isItalic)
                    .underline(layer.isUnderline)
                    .strikethrough(layer.isStrikethrough)
                    .multilineTextAlignment(layer.textAlignment.swiftUIAlignment)
                    .foregroundStyle(editorInk)
                    .lineLimit(nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: layer.textAlignment.frameAlignment)
            }
        case .rectangle:
            Rectangle().stroke(editorInk, lineWidth: max(1, scale / 5))
        case .ellipse:
            Ellipse().stroke(editorInk, lineWidth: max(1, scale / 5))
        case .line:
            GeometryReader { geometry in
                Path {
                    $0.move(to: LabelLineGeometry.localEndpoint(
                        end: .start, in: geometry.size, centered: layer.lineUsesEndpoints
                    ))
                    $0.addLine(to: LabelLineGeometry.localEndpoint(
                        end: .end, in: geometry.size, centered: layer.lineUsesEndpoints
                    ))
                }
                .stroke(editorInk, lineWidth: max(1, scale / 5))
            }
        case .qrCode:
            QRCodeView(value: layer.text)
        case .barcode:
            if let image = LabelPreviewCache.shared.barcode(layer.text) {
                CanvasCodeArtwork(image: image)
            } else {
                Image(systemName: "barcode").resizable().scaledToFit().foregroundStyle(.gray.opacity(0.45))
            }
        case .image:
            AsyncLayerImagePreview(layer: layer, scale: scale)
        }
    }
}

private struct AsyncLayerImagePreview: View {
    let layer: LabelLayer
    let scale: Double
    @State private var image: NSImage?

    private var requestKey: String {
        let key = LabelPreviewCache.shared.imageKey(for: layer, scale: scale).key
        return key as String
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(layer.imagePreviewMode == .printResult ? .none : .high)
                    .aspectRatio(contentMode: layer.imageScaleMode == .fit ? .fit : .fill)
                    .clipped()
            } else {
                Image(systemName: "photo")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
        }
        .task(id: requestKey) {
            let cache = LabelPreviewCache.shared
            let rendered = await cache.imagePreview(for: layer, scale: scale)
            guard !Task.isCancelled else { return }
            image = rendered
        }
    }
}

private struct LockBadge: View {
    let keyboardStep: Double
    let select: () -> Void
    let unlock: () -> Void

    var body: some View {
        ZStack {
            Circle()
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
            Image(systemName: "lock.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            CanvasLayerInputCapture(
                normalStep: keyboardStep,
                onSingleClick: { _ in select() },
                onDoubleClick: unlock,
                onMove: { _, _ in },
                onDrag: { _ in },
                onDragEnded: {}
            )
        }
        .frame(width: 22, height: 22)
        .help("已锁定；双击解锁")
        .accessibilityLabel("已锁定；双击解锁")
    }
}

private struct ResizeHandles: View {
    let keyboardStep: Double
    let select: () -> Void
    let onDrag: (ResizeHandlePosition, CGSize?) -> Void

    var body: some View {
        GeometryReader { geometry in
            ForEach(ResizeHandlePosition.allCases) { handle in
                ResizeBadge(
                    keyboardStep: keyboardStep,
                    select: select,
                    onDrag: { onDrag(handle, $0) }
                )
                .position(handle.position(in: geometry.size))
            }
        }
    }
}

private struct ResizeBadge: View {
    let keyboardStep: Double
    let select: () -> Void
    var title = "拖动调整元素大小"
    let onDrag: (CGSize?) -> Void

    var body: some View {
        ZStack {
            Circle()
                .fill(.white)
                .stroke(Color.accentColor, lineWidth: 1.5)
                .shadow(color: .black.opacity(0.16), radius: 1, y: 1)
            CanvasLayerInputCapture(
                normalStep: keyboardStep,
                onSingleClick: { _ in select() },
                onDoubleClick: select,
                onMove: { _, _ in },
                onDrag: { onDrag($0) },
                onDragEnded: { onDrag(nil) }
            )
        }
        .frame(width: 12, height: 12)
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct LayerRect {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
}

private enum ResizeHandlePosition: String, CaseIterable, Identifiable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    var id: String { rawValue }
    var movesLeft: Bool { self == .topLeft || self == .left || self == .bottomLeft }
    var movesRight: Bool { self == .topRight || self == .right || self == .bottomRight }
    var movesTop: Bool { self == .topLeft || self == .top || self == .topRight }
    var movesBottom: Bool { self == .bottomLeft || self == .bottom || self == .bottomRight }

    func position(in size: CGSize) -> CGPoint {
        switch self {
        case .topLeft: CGPoint(x: 0, y: 0)
        case .top: CGPoint(x: size.width / 2, y: 0)
        case .topRight: CGPoint(x: size.width, y: 0)
        case .right: CGPoint(x: size.width, y: size.height / 2)
        case .bottomRight: CGPoint(x: size.width, y: size.height)
        case .bottom: CGPoint(x: size.width / 2, y: size.height)
        case .bottomLeft: CGPoint(x: 0, y: size.height)
        case .left: CGPoint(x: 0, y: size.height / 2)
        }
    }
}

private extension LabelTextAlignment {
    var swiftUIAlignment: TextAlignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .leading: .topLeading
        case .center: .top
        case .trailing: .topTrailing
        }
    }
}

private struct QRCodeView: View {
    let value: String

    var body: some View {
        if let image = LabelPreviewCache.shared.qrCode(value) {
            CanvasCodeArtwork(image: image)
        } else {
            Image(systemName: "qrcode").resizable().scaledToFit().foregroundStyle(.gray.opacity(0.45))
        }
    }

}

/// Codes keep their light quiet zone on the dark editing surface.
/// The print raster is generated independently of this view.
private struct CanvasCodeArtwork: View {
    let image: NSImage

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .background(.white)
    }
}
