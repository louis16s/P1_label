import Testing
@testable import P1Label

struct TemplateGalleryTests {
    @Test func everyGalleryTemplateIsEditableAndRendersAtItsOwnPaperSize() throws {
        #expect(DocumentTemplate.gallery.count == 9)
        #expect(Set(DocumentTemplate.gallery).count == DocumentTemplate.gallery.count)
        for template in DocumentTemplate.gallery {
            let doc = template.makeDocument()
            #expect(!doc.layers.isEmpty)
            #expect(doc.layers.contains { $0.kind == .text })
            for layer in doc.layers {
                #expect(layer.x >= 0 && layer.y >= 0)
                #expect(layer.x + layer.width <= doc.paper.widthMM + 0.001)
                #expect(layer.y + layer.height <= doc.paper.heightMM + 0.001)
                #expect(P1PrintGeometry.supports(layer))
            }
            let raster = try LabelRasterizer.raster(document: doc, horizontalOffsetMM: 0, verticalOffsetMM: 0)
            let ink = raster.dots.filter { $0 }.count
            #expect(ink > 150 && ink < raster.width * raster.height / 3)
            let rendered = try TemplateThumbnail.render(doc)
            let thumbnail = try #require(rendered)
            #expect(thumbnail.width == doc.paper.pixelWidth)
            #expect(thumbnail.height == doc.paper.pixelHeight)
        }
    }
}
