import CoreGraphics
import Testing
@testable import P1Label

struct CanvasZoomTests {
    @Test func highZoomStepsAndPresetBounds() {
        #expect(CanvasZoom.increase(from: 1.1) == 1.2)
        #expect(CanvasZoom.increase(from: 2) == 2.25)
        #expect(CanvasZoom.decrease(from: 2.25) == 2)
        #expect(CanvasZoom.increase(from: 7) == 8)
        #expect(CanvasZoom.increase(from: 8) == nil)
        #expect(CanvasZoom.decrease(from: 0.5) == nil)
        #expect(CanvasZoom.presets.allSatisfy { CanvasZoom.percentages.contains($0) })
    }

    @Test func magnifiedPaperExceedsViewportOnBothAxes() {
        let paper = PaperSize(widthMM: 40, heightMM: 30)
        let viewport = CGSize(width: 730, height: 615)
        let fit = CanvasLayout.fitScale(viewport: viewport, paper: paper)
        let high = CanvasLayout.contentSize(viewport: viewport, paper: paper, scale: fit * 8)
        #expect(high.width > viewport.width * 6)
        #expect(high.height > viewport.height * 6)
        let restored = CanvasLayout.contentSize(viewport: viewport, paper: paper, scale: fit * CanvasZoom.fitted)
        #expect(restored == viewport)
    }
}
