import Foundation
import Testing
@testable import P1Label

struct CanvasMoveTests {
    @MainActor
    @Test func canvasMoveMatchesNormalEditingAndUndoesAsOneAction() throws {
        let defaults = try #require(UserDefaults(suiteName: "CanvasMoveTests.parity.\(UUID())"))
        let fast = AppModel(preferences: defaults)
        let general = AppModel(preferences: defaults)
        let start = makeDocument(layerCount: 40)
        fast.document = start
        general.document = start
        let baseline = fast.document
        let id = baseline.layers[0].id
        fast.beginDocumentEditTransaction()
        general.beginDocumentEditTransaction()
        for (x, y) in [(13.2, 5.0), (37.1, 8.0), (36.5, 8.0), (34.0, -1.0), (34.0, -1.0)] {
            fast.moveCanvasLayer(at: 0, id: id, x: x, y: y)
            var moved = general.document.layers[0]
            moved.x = x
            moved.y = y
            general.document.layers[0] = moved
            #expect(fast.document == general.document)
        }
        fast.endDocumentEditTransaction()
        general.endDocumentEditTransaction()
        let after = fast.document
        let untouched = baseline.layers.dropFirst()
        #expect(after.layers.dropFirst().elementsEqual(untouched))
        fast.undo()
        #expect(fast.document == baseline)
        fast.redo()
        #expect(fast.document == after)
    }

    @MainActor
    @Test func staleAndLockedDragCannotMoveOtherLayers() throws {
        let defaults = try #require(UserDefaults(suiteName: "CanvasMoveTests.guard.\(UUID())"))
        let model = AppModel(preferences: defaults)
        model.document = makeDocument(layerCount: 2)
        model.document.layers[1].isLocked = true
        let old = model.document
        model.moveCanvasLayer(at: 1, id: old.layers[0].id, x: 12, y: 12)
        model.moveCanvasLayer(at: 1, id: old.layers[1].id, x: 12, y: 12)
        model.moveCanvasLayer(at: 999, id: old.layers[0].id, x: 12, y: 12)
        #expect(model.document == old)
        model.moveCanvasLayer(at: 0, id: old.layers[0].id, x: .infinity, y: .nan)
        #expect(model.document.layers[0].x == 0)
        #expect(model.document.layers[0].y == 0)
    }

    @MainActor
    @Test func compareCanvasMoveModelCost() throws {
        guard ProcessInfo.processInfo.environment["P1_BENCH_CANVAS_MOVE"] == "1" else { return }
        let defaults = try #require(UserDefaults(suiteName: "CanvasMoveTests.bench.\(UUID())"))
        for count in [100, 2_000] {
            let doc = makeDocument(layerCount: count)
            let clock = ContinuousClock()
            let frames = 240
            func measure(fast: Bool) -> (Duration, LabelDocument) {
                let model = AppModel(preferences: defaults)
                model.document = doc
                let lastIndex = count - 1
                let id = doc.layers[lastIndex].id
                model.beginDocumentEditTransaction()
                let start = clock.now
                for i in 0..<frames {
                    let x = Double(5 + i % 20), y = Double(2 + i % 11)
                    if fast {
                        model.moveCanvasLayer(at: lastIndex, id: id, x: x, y: y)
                    } else {
                        var layer = model.document.layers[lastIndex]
                        layer.x = x
                        layer.y = y
                        model.document.layers[lastIndex] = layer
                    }
                }
                let time = start.duration(to: clock.now)
                model.endDocumentEditTransaction()
                return (time, model.document)
            }
            _ = measure(fast: false)
            _ = measure(fast: true)
            var originals: [Duration] = []
            var optimized: [Duration] = []
            for i in 0..<5 {
                let first = measure(fast: i.isMultiple(of: 2))
                let second = measure(fast: !i.isMultiple(of: 2))
                #expect(first.1 == second.1)
                originals.append(i.isMultiple(of: 2) ? second.0 : first.0)
                optimized.append(i.isMultiple(of: 2) ? first.0 : second.0)
            }
            print("CANVAS-MODEL \(count) layers, \(frames) moves: baseline \(originals.sorted()[2]), optimized \(optimized.sorted()[2])")
        }
    }

    private func makeDocument(layerCount: Int) -> LabelDocument {
        var doc = LabelDocument.blank
        var text = LabelLayer.text("自动换行需要在纸边重新计算文字的宽度和高度", x: 4, y: 3, fontSizeMM: 3)
        text.autoFitsText = true
        doc.layers = [text] + (1..<layerCount).map { LabelLayer.shape(.rectangle, x: Double($0 % 20), y: 3) }
        return doc
    }
}
