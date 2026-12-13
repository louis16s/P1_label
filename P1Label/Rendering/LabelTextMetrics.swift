import AppKit
import Foundation

extension LabelLayer {
    mutating func setTextFontSize(_ size: Double) {
        guard size.isFinite, kind == .text, !isLocked else { return }
        var updated = self
        updated.fontSizeMM = min(100, max(DocumentLimits.minimumDimensionMM, size))
        if !autoFitsText, LabelTextMetrics.isAutomaticHeight(
            self.height, family: self.fontName, fontSizeMM: self.fontSizeMM,
            isBold: self.isBold, isItalic: self.isItalic
        ) {
            updated.height = LabelTextMetrics.automaticHeightMM(
                family: updated.fontName, fontSizeMM: updated.fontSizeMM,
                isBold: updated.isBold, isItalic: updated.isItalic
            )
        }
        self = updated
    }

    mutating func fitTextToPaper(_ paper: PaperSize) {
        guard kind == .text, autoFitsText, x.isFinite, paper.widthMM.isFinite,
              fontSizeMM.isFinite, fontSizeMM > 0 else { return }
        let headWidth = Double(P1PrintGeometry.maximumWidthDots) / P1PrintGeometry.dotsPerMillimeter
        let maximumWidth = max(DocumentLimits.minimumDimensionMM, min(headWidth, paper.widthMM) - max(0, x))
        let fitted = LabelTextMetrics.fittedSizeMM(for: self, maximumWidth: maximumWidth)
        width = fitted.width
        height = fitted.height
    }
}

enum LabelTextMetrics {
    private static let cache = FontMetricCache()

    static func font(
        family: String,
        pointSize: Double,
        isBold: Bool = false,
        isItalic: Bool = false
    ) -> NSFont {
        cache.withLock {
            makeFont(
                family: family,
                pointSize: pointSize,
                isBold: isBold,
                isItalic: isItalic
            )
        }
    }

    private static func makeFont(
        family: String,
        pointSize: Double,
        isBold: Bool,
        isItalic: Bool
    ) -> NSFont {
        let manager = NSFontManager.shared
        var font = manager.convert(
            NSFont.systemFont(ofSize: max(1, pointSize)),
            toFamily: family
        )
        if isBold {
            font = manager.convert(font, toHaveTrait: .boldFontMask)
        }
        if isItalic {
            font = manager.convert(font, toHaveTrait: .italicFontMask)
        }
        return font
    }

    static func fittedSizeMM(for layer: LabelLayer, maximumWidth: Double) -> CGSize {
        let scale = P1PrintGeometry.dotsPerMillimeter
        let typeface = font(family: layer.fontName, pointSize: layer.fontSizeMM * scale,
                            isBold: layer.isBold, isItalic: layer.isItalic)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let text = layer.text.isEmpty ? "文字" : layer.text
        let attributed = NSAttributedString(string: text, attributes: [.font: typeface, .paragraphStyle: paragraph])
        let available = max(1, Int((maximumWidth * scale).rounded(.down)))
        let measure = CGSize(width: 1_000_000, height: 1_000_000)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let ideal = attributed.boundingRect(with: measure, options: options)
        // A small inset avoids clipping due to pixel rounding and differing
        // font render sizes between the SwiftUI canvas and the printer.
        let width = min(CGFloat(available), max(10, ceil(ideal.width) + 4))
        let wrapped = attributed.boundingRect(with: CGSize(width: width, height: measure.height), options: options)
        let oneLine = automaticHeightMM(
            family: layer.fontName, fontSizeMM: layer.fontSizeMM,
            isBold: layer.isBold, isItalic: layer.isItalic
        )
        let height = min(P1PrintGeometry.maximumDimensionMM, max(oneLine, (ceil(wrapped.height) + 2) / scale))
        return CGSize(width: width / scale, height: height)
    }

    static func automaticHeightMM(
        family: String,
        fontSizeMM: Double,
        isBold: Bool = false,
        isItalic: Bool = false
    ) -> Double {
        let key = FontMetricKey(family: family, isBold: isBold, isItalic: isItalic)
        let lineHeightRatio = cache.lineHeightRatio(for: key) {
            let referenceSize = 100.0
            let font = makeFont(
                family: family,
                pointSize: referenceSize,
                isBold: isBold,
                isItalic: isItalic
            )
            return Double(font.ascender - font.descender + font.leading) / referenceSize
        }
        return max(1, (fontSizeMM * lineHeightRatio * 10).rounded() / 10)
    }

    static func isAutomaticHeight(
        _ height: Double,
        family: String,
        fontSizeMM: Double,
        isBold: Bool = false,
        isItalic: Bool = false
    ) -> Bool {
        abs(height - fontSizeMM) < 0.051
            || abs(height - automaticHeightMM(
                family: family,
                fontSizeMM: fontSizeMM,
                isBold: isBold,
                isItalic: isItalic
            )) < 0.051
    }
}

private struct FontMetricKey: Hashable {
    let family: String
    let isBold: Bool
    let isItalic: Bool
}

private final class FontMetricCache: @unchecked Sendable {
    private let lock = NSLock()
    private var lineHeightRatios: [FontMetricKey: Double] = [:]

    func withLock<T>(_ operation: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return operation()
    }

    func lineHeightRatio(
        for key: FontMetricKey,
        calculate: () -> Double
    ) -> Double {
        withLock {
            if let cached = lineHeightRatios[key] {
                return cached
            }
            let value = calculate()
            lineHeightRatios[key] = value
            return value
        }
    }
}
