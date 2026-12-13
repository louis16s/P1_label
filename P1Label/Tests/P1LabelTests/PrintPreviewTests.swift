import CoreGraphics
import Foundation
import Testing
@testable import P1Label

struct PrintPreviewTests {
    @Test func previewPreservesBlackDotsAndTopToBottomRowOrder() throws {
        var raster = P1Raster(width: 8, height: 2)
        raster[1, 0] = true
        raster[7, 1] = true
        let image = try PrintPreviewImage.make(raster: raster)
        #expect(image.width == 8)
        #expect(image.height == 2)
        let data = try #require(image.dataProvider?.data)
        let bytes = data as Data
        #expect(bytes.enumerated().filter { $0.element == 0 }.map(\.offset) == [1, 15])
    }

    @Test func previewMatchesPrintRasterWithOffsetsAndInversion() throws {
        var document = LabelDocument.blank
        document.layers = [.text("P1", x: 4, y: 3, fontSizeMM: 3)]
        let settings = PrintJobSettings(horizontalOffsetMM: 1.5, verticalOffsetMM: -0.25,
                                        copies: 1, inverted: true, paperMode: .gap,
                                        gapLengthMM: 2, darkness: 0, speed: 0)
        let preview = try PrintPreviewImage.make(document: document, settings: settings)
        let expected = try LabelRasterizer.raster(document: document, horizontalOffsetMM: 1.5,
                                                   verticalOffsetMM: -0.25).inverted()
        let data = try #require(preview.dataProvider?.data)
        #expect(data as Data == Data(expected.dots.map { $0 ? 0 : 255 }))
    }
}
