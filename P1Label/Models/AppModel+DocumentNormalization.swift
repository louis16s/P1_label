import Foundation

extension AppModel {
    /// Inspector bindings can briefly produce invalid values while a user is
    /// typing. Normalize them at the model boundary so every renderer and
    /// transport sees finite, bounded geometry.
    static func normalizedDocumentForEditing(_ source: LabelDocument) -> LabelDocument {
        var result = source
        let maximum = P1PrintGeometry.maximumDimensionMM
        result.name = String(result.name.prefix(DocumentLimits.maximumNameLength))
        if result.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            result.name = "未命名标签"
        }
        result.paper.widthMM = normalizedDimension(
            result.paper.widthMM,
            maximum: Double(P1PrintGeometry.maximumWidthDots) / P1PrintGeometry.dotsPerMillimeter
        )
        result.paper.heightMM = normalizedDimension(result.paper.heightMM, maximum: maximum)

        var seenIDs = Set<UUID>()
        for index in result.layers.indices {
            var layer = result.layers[index]
            if seenIDs.contains(layer.id) {
                layer.id = UUID()
            }
            seenIDs.insert(layer.id)
            if layer.id == result.layers[index].id,
               P1PrintGeometry.supports(layer),
               layer.name.count <= DocumentLimits.maximumNameLength,
               layer.text.count <= DocumentLimits.maximumTextLength {
                continue
            }
            layer.name = String(layer.name.prefix(DocumentLimits.maximumNameLength))
            layer.text = String(layer.text.prefix(DocumentLimits.maximumTextLength))
            layer.x = normalizedCoordinate(layer.x, maximum: maximum)
            layer.y = normalizedCoordinate(layer.y, maximum: maximum)
            layer.width = normalizedDimension(layer.width, maximum: maximum)
            layer.height = normalizedDimension(layer.height, maximum: maximum)
            layer.rotation = normalizedCoordinate(layer.rotation, maximum: 360_000)
            layer.fontSizeMM = normalizedDimension(layer.fontSizeMM, maximum: 100)
            layer.imageThreshold = layer.imageThreshold.isFinite
                ? min(1, max(0, layer.imageThreshold))
                : 0.62
            result.layers[index] = layer
        }
        return result
    }

    static func normalizedCanvasMove(_ source: LabelLayer, toX x: Double, toY y: Double, on paper: PaperSize) -> LabelLayer? {
        var layer = source
        let maximum = P1PrintGeometry.maximumDimensionMM
        layer.x = normalizedCoordinate(x, maximum: maximum)
        layer.y = normalizedCoordinate(y, maximum: maximum)
        guard layer.x != source.x || layer.y != source.y else { return nil }
        if layer.x != source.x, layer.kind == .text, layer.autoFitsText {
            layer.fitTextToPaper(paper)
        }
        return layer
    }

    private static func normalizedDimension(_ value: Double, maximum: Double) -> Double {
        guard value.isFinite else { return DocumentLimits.minimumDimensionMM }
        return min(maximum, max(DocumentLimits.minimumDimensionMM, value))
    }

    private static func normalizedCoordinate(_ value: Double, maximum: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(maximum, max(-maximum, value))
    }
}


extension LabelDocument {
    mutating func updateFittedText(from previous: LabelDocument) {
        guard layers.contains(where: { $0.kind == .text && $0.autoFitsText }) else { return }
        let old = Dictionary(previous.layers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in layers.indices where layers[index].kind == .text && layers[index].autoFitsText {
            var layer = layers[index]
            let before = old[layer.id]
            let inputsChanged = before.map {
                !$0.autoFitsText || $0.text != layer.text || $0.fontName != layer.fontName
                    || $0.fontSizeMM != layer.fontSizeMM || $0.isBold != layer.isBold || $0.isItalic != layer.isItalic
            } ?? true
            if let before, !inputsChanged, before.width != layer.width || before.height != layer.height {
                // Manually resizing the frame opts out; the user's chosen
                // width and height remain the authority from now on.
                layer.autoFitsText = false
            } else if inputsChanged || before?.x != layer.x || previous.paper.widthMM != paper.widthMM {
                layer.fitTextToPaper(paper)
            }
            layers[index] = layer
        }
    }
}
