import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import P1Label

struct LineAndImportTests {
    @Test func draggingEndsSnapsToAxesWithoutMovingTheOtherEnd() throws {
        let paper = CGSize(width: 40, height: 30)
        let line = LabelLayer.shape(.line, x: 6, y: 6)
        let a = LabelLineGeometry.endpoint(.start, of: line)
        let horizontal = try #require(LabelLineGeometry.drag(
            line, end: .end, to: CGPoint(x: 27, y: a.y + 0.2), paper: paper,
            axisTolerance: 0.5, snapAngle: false
        ))
        #expect(LabelLineGeometry.endpoint(.start, of: horizontal) == a)
        #expect(horizontal.rotation == 0)
        let vertical = try #require(LabelLineGeometry.drag(
            horizontal, end: .end, to: CGPoint(x: a.x + 0.2, y: 22), paper: paper,
            axisTolerance: 0.5, snapAngle: false
        ))
        #expect(vertical.rotation == 90)
        #expect(abs(LabelLineGeometry.endpoint(.start, of: vertical).x - a.x) < 1e-8)
        #expect(abs(LabelLineGeometry.endpoint(.start, of: vertical).y - a.y) < 1e-8)
        let diagonal = try #require(LabelLineGeometry.drag(
            vertical, end: .start, to: CGPoint(x: 30, y: 1), paper: paper,
            axisTolerance: 0.5, snapAngle: true
        ))
        #expect(abs(diagonal.rotation.remainder(dividingBy: 45)) < 1e-8)
        let lockedEnd = LabelLineGeometry.endpoint(.end, of: vertical)
        let fixedEnd = LabelLineGeometry.endpoint(.end, of: diagonal)
        #expect(hypot(fixedEnd.x - lockedEnd.x, fixedEnd.y - lockedEnd.y) < 1e-8)
    }

    @Test func legacyLineKeepsItsEndpointsAndNewModeRoundTrips() throws {
        let legacy = LabelLayer(kind: .line, name: "旧线", x: 3, y: 4, width: 12, height: 9)
        let data = try JSONEncoder().encode(legacy)
        let reopened = try JSONDecoder().decode(LabelLayer.self, from: data)
        #expect(!reopened.lineUsesEndpoints)
        #expect(LabelLineGeometry.endpoint(.start, of: reopened) == CGPoint(x: 3, y: 4))
        #expect(LabelLineGeometry.endpoint(.end, of: reopened) == CGPoint(x: 15, y: 13))
        let result = LabelLineGeometry.aligned(reopened, vertical: false)
        #expect(result.width == 15)
        #expect(result.rotation == 0)
        #expect(try JSONDecoder().decode(LabelLayer.self, from: JSONEncoder().encode(result)) == result)
    }

    @Test func horizontalAndVerticalLinesUseTheSameGeometryInPrintRaster() throws {
        var doc = LabelDocument.blank
        let horizontal = LabelLayer.shape(.line, x: 6, y: 6)
        doc.layers = [horizontal]
        let h = try LabelRasterizer.raster(document: doc, horizontalOffsetMM: 0, verticalOffsetMM: 0)
        doc.layers = [LabelLineGeometry.aligned(horizontal, vertical: true)]
        let v = try LabelRasterizer.raster(document: doc, horizontalOffsetMM: 0, verticalOffsetMM: 0)
        func extents(_ raster: P1Raster) -> (Int, Int) {
            var rows = Set<Int>(), columns = Set<Int>()
            for y in 0..<raster.height {
                for x in 0..<raster.width where raster[x,y] {
                    rows.insert(y); columns.insert(x)
                }
            }
            return (columns.count, rows.count)
        }
        let hs = extents(h), vs = extents(v)
        #expect(hs.0 > 80 && (1...3).contains(hs.1))
        #expect(vs.1 > 80 && (1...3).contains(vs.0))
    }

    @Test func imageImportUsesExactEXIFDimensionsAndRejectsInvalidData() throws {
        let context = try #require(CGContext(
            data: nil, width: 1000, height: 401, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let encoder = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(encoder, image, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(encoder))
        let ratio = try #require(LabelImageProcessor.sourceAspectRatio(data: data as Data))
        #expect(abs(ratio - 0.401) < 0.001)
        #expect(LabelImageProcessor.sourceAspectRatio(data: Data([0, 1, 2])) == nil)
    }
}
