import Foundation
import Testing
@testable import P1Label

struct DocumentSafetyTests {
    @MainActor
    @Test func switchingLabelsDuringSaveKeepsTheNewDocumentURL() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let oldURL = directory.appendingPathComponent("old.p1label.json")
        let newURL = directory.appendingPathComponent("new.p1label.json")
        let model = AppModel()
        model.document.name = "旧标签"
        model.saveDocument(to: oldURL)
        var replacement = LabelDocument.blank
        replacement.name = "新标签"
        model.loadDocument(replacement, from: newURL)
        await model.waitForDocumentOperation()
        #expect(model.currentDocumentURL == newURL)
        #expect(model.document == replacement)
        #expect(!model.hasUnsavedChanges)
        #expect(try DocumentFileService.readDocument(from: oldURL).name == "旧标签")
    }
    @Test func textCanMoveOutsidePaperWithoutMarkingTheUnusedPrintHead() throws {
        var document = LabelDocument.blank
        let targets = CanvasSnapTargets(horizontal: [], vertical: [])
        let position = targets.snap(
            x: -6, y: 2, layerSize: CGSize(width: 5, height: 5),
            paper: document.paper, allowsOverflow: true
        )
        #expect(position.x == -6)
        var layer = LabelLayer.text("M", x: position.x, y: position.y, fontSizeMM: 3)
        layer.width = 5
        document.layers = [layer]
        let raster = try LabelRasterizer.raster(
            document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0
        )
        #expect(raster == P1Raster(width: raster.width, height: raster.height))
    }
    @MainActor
    @Test func importingMultipleImagesIsOneUndoableEdit() async throws {
        let png = try #require(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jfZkAAAAASUVORK5CYII="
        ))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        try png.write(to: url)
        let model = AppModel()
        model.importImages(from: [url, url], at: CGPoint(x: 8, y: 1))
        await model.waitForDocumentOperation()
        #expect(model.document.layers.map(\.kind) == [.image, .image])
        #expect(model.document.layers.map(\.x) == [8, 9])
        #expect(model.document.layers.map(\.y) == [1, 2])
        model.undo()
        #expect(model.document.layers.isEmpty)

        model.importImages(from: [url], at: CGPoint(x: 100, y: -10))
        await model.waitForDocumentOperation()
        let image = try #require(model.document.layers.first)
        #expect(image.x + image.width == model.document.paper.widthMM)
        #expect(image.y == 0)
        model.undo()
        model.document.paper = PaperSize(widthMM: 10, heightMM: 8)
        model.importImages(from: [url], at: CGPoint(x: 9, y: 7))
        await model.waitForDocumentOperation()
        let fitted = try #require(model.document.layers.last)
        #expect(fitted.x + fitted.width <= 10)
        #expect(fitted.y + fitted.height <= 8)
        #expect(abs(fitted.width - fitted.height) < 0.001)

        let reopened = model.document
        model.importImages(from: [url])
        model.loadDocument(reopened, from: url.deletingPathExtension().appendingPathExtension("p1label.json"))
        await model.waitForDocumentOperation()
        #expect(model.document == reopened)
    }
    @Test func reducingSmallTextChangesPrintRaster() throws {
        var document = LabelDocument.blank
        document.layers = [.text("MMMM", x: 2, y: 2, fontSizeMM: 0.7)]
        let larger = try LabelRasterizer.raster(
            document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0
        )
        document.layers[0].setTextFontSize(0.25)
        let smaller = try LabelRasterizer.raster(
            document: document, horizontalOffsetMM: 0, verticalOffsetMM: 0
        )
        #expect(larger != smaller)
    }
    @Test func changingTextSizeUpdatesAutomaticHeightAndRespectsLock() {
        var layer = LabelLayer.text("文字", x: 0, y: 0, fontSizeMM: 3)
        let originalHeight = layer.height
        layer.setTextFontSize(4)
        #expect(layer.fontSizeMM == 4)
        #expect(layer.height > originalHeight)
        layer.setTextFontSize(3)
        #expect(layer.height == originalHeight)
        layer.height = 20
        layer.setTextFontSize(5)
        #expect(layer.height == 20)
        layer.isLocked = true
        layer.setTextFontSize(6)
        #expect(layer.fontSizeMM == 5)
    }
    @MainActor
    @Test func movingConfirmationPreservesThePreparedJob() async throws {
        let model = AppModel()
        model.addTextLayer()
        model.calibrationOffsetX = 0.3
        model.prepareDocumentPrint()
        await model.waitForPrintPreparation()
        let original = try #require(model.pendingPrint)

        #expect(model.presentsPrintConfirmation(in: .editor))
        let snapshot = model.document
        #expect(!model.showsPrinterSettings)
        #expect(model.inspectorSection == .paper)
        model.movePrintConfirmationToPrinter()
        #expect(model.showsPrinterSettings)
        #expect(model.inspectorSection == .paper)
        #expect(model.printConfirmationLocation == .printer)
        #expect(!model.presentsPrintConfirmation(in: .editor))
        #expect(model.document == snapshot)
        model.togglePrinterSettings()
        #expect(!model.showsPrinterSettings)
        #expect(model.inspectorSection == .paper)
        #expect(model.pendingPrint?.id == original.id)
        model.showPrinterSettings()
        model.usbDevices = [P1USBDevice(registryID: 1, productName: "Test P1", locationID: nil)]
        #expect(model.presentsPrintConfirmation(in: .editor))
        #expect(!model.presentsPrintConfirmation(in: .settings))
        #expect(model.pendingPrint?.id == original.id)
        #expect(model.pendingPrint?.settings?.horizontalOffsetMM == 0.3)
        #expect(!model.isSendingPrint)

        model.cancelPendingPrint()
        #expect(model.pendingPrint == nil)
    }

    @Test func imageFingerprintChangesWhenSourceIsReplaced() throws {
        var layer = LabelLayer.image(Data([1, 2, 3]), name: "图片", x: 0, y: 0)
        let original = layer.imageContentFingerprint
        layer.imageData = Data([3, 2, 1])
        #expect(layer.imageContentFingerprint != original)
        let restored = try JSONDecoder().decode(LabelLayer.self, from: JSONEncoder().encode(layer))
        #expect(restored == layer)
    }

    @MainActor
    @Test func pendingPrintAndRetryKeepGeneratedOffsets() async throws {
        let suite = "P1Label.snapshot.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = AppModel(preferences: preferences)
        model.calibrationOffsetX = -0.2
        model.prepareDocumentPrint()
        await model.waitForPrintPreparation()
        let job = try #require(model.pendingPrint)
        model.calibrationOffsetX = 0.7
        #expect(model.documentPrintConfirmationMessage.contains("-0.2"))
        #expect(!model.documentPrintConfirmationMessage.contains("0.7"))
        let id = model.printHistory.begin(job, connection: "测试")
        model.printHistory.markSucceeded(id)
        model.retryPrint(id)
        #expect(model.pendingPrint?.settings?.horizontalOffsetMM == -0.2)
        #expect(model.documentPrintConfirmationMessage.contains("-0.2"))
    }

    @MainActor
    @Test func cancelledCalibrationDoesNotReplacePrintedBaseline() {
        let model = AppModel()
        model.calibrationOffsetX = 0.9
        model.prepareTestPrint()
        model.cancelPendingPrint()
        #expect(model.lastCalibrationPaper == nil)
        #expect(model.lastCalibrationPrintOffsetX == 0)
    }

    @Test(arguments: [(16_383, 16_383), (Int.max, 1), (1, Int.max)])
    func imageRenderTargetIsBoundedForOversizedElements(width: Int, height: Int) {
        let target = LabelImageProcessor.safeTargetSize(width: width, height: height)
        #expect(target.width >= 1)
        #expect(target.height >= 1)
        let pixels = target.width.multipliedReportingOverflow(by: target.height)
        #expect(!pixels.overflow)
        #expect(pixels.partialValue <= LabelImageProcessor.maximumRenderPixels)
    }

    @Test func documentValidationRejectsDuplicateLayerIDs() throws {
        let first = LabelLayer.text("一", x: 1, y: 1, fontSizeMM: 3)
        var second = LabelLayer.text("二", x: 1, y: 5, fontSizeMM: 3)
        second.id = first.id
        var document = LabelDocument.blank
        document.layers = [first, second]
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("P1Label-invalid-\(UUID().uuidString).p1label.json")
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(throws: DocumentFileError.self) {
            try DocumentFileService.write(document, to: url)
        }
    }

    @Test func historyTransactionCoalescesOnlyWithinExplicitEdit() {
        var history = DocumentHistory(savedDocument: .blank)
        let first = LabelDocument.blank
        var second = first
        second.name = "第二步"
        var third = second
        third.name = "第三步"

        history.beginTransaction()
        history.recordChange(from: first)
        history.recordChange(from: second)
        history.endTransaction()
        history.recordChange(from: second, at: Date().addingTimeInterval(1))

        #expect(history.canUndo)
        let firstUndo = history.undo(current: third)
        #expect(firstUndo == second)
        let secondUndo = history.undo(current: second)
        #expect(secondUndo == first)
    }

    @Test func spuriousEndTransactionKeepsRapidEditsCoalesced() {
        var history = DocumentHistory(savedDocument: .blank)
        let original = LabelDocument.blank
        var firstEdit = original
        firstEdit.name = "第一次"
        var secondEdit = firstEdit
        secondEdit.name = "第二次"
        var thirdEdit = secondEdit
        thirdEdit.name = "第三次"

        history.recordChange(from: original)
        history.recordChange(from: firstEdit)
        // A canvas click without a drag ends a transaction that never began.
        history.endTransaction()
        history.recordChange(from: secondEdit, at: Date().addingTimeInterval(0.1))

        // The whole burst must remain a single undo step.
        #expect(history.undo(current: thirdEdit) == original)
        #expect(!history.canUndo)
    }

    @MainActor
    @Test func inspectorGeometryIsNormalizedAtModelBoundary() {
        let model = AppModel()
        model.addTextLayer()
        model.document.layers[0].width = -.infinity
        model.document.layers[0].height = 9_999
        model.document.layers[0].x = .nan
        model.document.layers[0].imageThreshold = .infinity

        let layer = model.document.layers[0]
        #expect(layer.width == 0.125)
        #expect(layer.height == P1PrintGeometry.maximumDimensionMM)
        #expect(layer.x == 0)
        #expect(layer.imageThreshold == 0.62)
    }
}
