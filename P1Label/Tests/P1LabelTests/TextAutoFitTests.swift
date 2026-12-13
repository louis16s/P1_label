import Foundation
import Testing
@testable import P1Label

struct TextAutoFitTests {
    @Test @MainActor func textStartsShortGrowsAndWrapsAtPaperEdge() throws {
        let model = AppModel()
        model.addTextLayer()
        let before = try #require(model.document.layers.first)
        #expect(before.autoFitsText)
        #expect(before.width < 10)
        model.document.layers[0].text = "短标签文字"
        #expect(model.document.layers[0].width > before.width)
        #expect(abs(model.document.layers[0].height - before.height) < 0.3)
        model.beginDocumentEditTransaction()
        model.document.layers[0].text = "这是需要自动换行的长标签文字，标签右边缘到了就换行"
        model.endDocumentEditTransaction()
        let after = model.document.layers[0]
        #expect(after.width + after.x <= model.document.paper.widthMM)
        #expect(after.height > before.height * 1.5)
        model.undo()
        let restored = try #require(model.document.layers.first)
        #expect(restored.text == "短标签文字")
        #expect(restored.height < after.height)
    }

    @Test @MainActor func manualWidthPersistsAndLegacyFilesStayFixed() throws {
        let model = AppModel()
        model.addTextLayer()
        model.document.layers[0].width = 15
        model.document.layers[0].text = String(repeating: "文字", count: 20)
        #expect(model.document.layers[0].width == 15)
        #expect(!model.document.layers[0].autoFitsText)
        model.document.layers[0].autoFitsText = true
        let saved = try JSONDecoder().decode(LabelLayer.self, from: JSONEncoder().encode(model.document.layers[0]))
        #expect(saved.autoFitsText)
        let legacy = try JSONDecoder().decode(LabelLayer.self, from: Data(#"{"kind":"text","width":25,"height":4}"#.utf8))
        #expect(!legacy.autoFitsText)
        #expect(legacy.width == 25)
    }

    @Test func measuredMultipleLinesReachThePrintRaster() throws {
        var layer = LabelLayer.text(String(repeating: "文字", count: 12), x: 4, y: 3, fontSizeMM: 3)
        layer.autoFitsText = true
        var document = LabelDocument.blank
        layer.fitTextToPaper(document.paper)
        document.layers = [layer]
        let raster = try LabelRasterizer.raster(document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0)
        let afterFirstLine = 8 * 8
        #expect((afterFirstLine..<raster.height).contains { y in
            (0..<raster.width).contains { raster[$0, y] }
        })
    }
}
