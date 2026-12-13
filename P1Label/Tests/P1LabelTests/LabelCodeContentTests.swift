import Testing
@testable import P1Label

@MainActor
struct LabelCodeContentTests {
    @Test func editedCodeContentsChangeCanvasAndPrintRaster() throws {
        for kind in [LabelLayer.Kind.qrCode, .barcode] {
            var layer = LabelLayer.shape(kind, x: 2, y: 2)
            func raster() throws -> P1Raster {
                var document = LabelDocument.blank
                document.layers = [layer]
                return try LabelRasterizer.raster(document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0)
            }
            let before = try raster()
            let cachedBefore = kind == .qrCode
                ? LabelPreviewCache.shared.qrCode(layer.text)
                : LabelPreviewCache.shared.barcode(layer.text)
            layer.text = kind == .qrCode ? "紫薇 2026" : "LOT-9A61"
            let after = try raster()
            let cachedAfter = kind == .qrCode
                ? LabelPreviewCache.shared.qrCode(layer.text)
                : LabelPreviewCache.shared.barcode(layer.text)
            #expect(before != after)
            #expect(cachedBefore != nil && cachedAfter != nil && cachedBefore !== cachedAfter)
        }
    }

    @Test func emptyOrInvalidCodesNeverRenderSamplePayloads() {
        for (kind, text) in [(LabelLayer.Kind.qrCode, ""), (.barcode, ""), (.barcode, "中文-01"), (.barcode, "A\nB")] {
            var document = LabelDocument.blank
            var layer = LabelLayer.shape(kind, x: 2, y: 2)
            layer.text = text
            document.layers = [layer]
            let image = kind == .qrCode
                ? LabelPreviewCache.shared.qrCode(text)
                : LabelPreviewCache.shared.barcode(text)
            #expect(image == nil)
            #expect(throws: LabelRasterizer.RenderError.self) {
                try LabelRasterizer.raster(document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0)
            }
            document.layers[0].isHidden = true
            #expect((try? LabelRasterizer.raster(document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0)) != nil)
        }
    }
}
