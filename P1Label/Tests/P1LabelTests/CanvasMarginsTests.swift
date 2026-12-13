import CoreGraphics
import Testing
@testable import P1Label

struct CanvasMarginsTests {
    @Test func compactMarginsExpandTheFittedPageWithoutClippingIt() {
        let viewport = CGSize(width: 730, height: 615)
        let paper = PaperSize(widthMM: 40, heightMM: 30)
        let fit = CanvasLayout.fitScale(viewport: viewport, paper: paper)
        let previousScale = min(
            (viewport.width - 58) / (paper.widthMM * 1.1),
            (viewport.height - 58) / (paper.heightMM * 1.1)
        )
        #expect(fit > previousScale * 1.04)
        let wide = paper.widthMM * fit
        let high = paper.heightMM * fit
        #expect(wide / high == paper.widthMM / paper.heightMM)
        #expect(wide < viewport.width)
        #expect(high < viewport.height)
        let further = CanvasLayout.contentSize(viewport: viewport, paper: paper, scale: fit * 1.2)
        #expect(further.width > viewport.width)
    }
}
