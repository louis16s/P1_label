import Foundation

/// A legacy line remains a diagonal in its original rectangle. Endpoint editing
/// stores length and angle instead, so a perfectly flat line needs no zero-sized box.
enum LabelLineGeometry {
    enum End: CaseIterable { case start, end }
    static let hitHeight = 0.5

    static func localEndpoint(end: End, in size: CGSize, centered: Bool) -> CGPoint {
        CGPoint(x: end == .start ? 0 : size.width,
                y: centered ? size.height / 2 : (end == .start ? 0 : size.height))
    }

    static func endpoint(_ end: End, of layer: LabelLayer) -> CGPoint {
        let local = localEndpoint(end: end, in: CGSize(width: layer.width, height: layer.height),
                                  centered: layer.lineUsesEndpoints)
        let cx = layer.width / 2, cy = layer.height / 2
        let x = local.x - cx, y = local.y - cy
        let angle = layer.rotation * .pi / 180
        return CGPoint(x: layer.x + cx + x * cos(angle) - y * sin(angle),
                       y: layer.y + cy + x * sin(angle) + y * cos(angle))
    }

    static func drag(
        _ layer: LabelLayer, end: End, to point: CGPoint, paper: CGSize,
        axisTolerance: Double, snapAngle: Bool
    ) -> LabelLayer? {
        let fixed = endpoint(end == .start ? .end : .start, of: layer)
        let target = CGPoint(x: min(max(0, point.x), paper.width), y: min(max(0, point.y), paper.height))
        var dx = target.x - fixed.x, dy = target.y - fixed.y
        if snapAngle {
            let length = hypot(dx, dy)
            let step = Double.pi / 4
            let angle = (atan2(dy, dx) / step).rounded() * step
            dx = cos(angle) * length
            dy = sin(angle) * length
            if abs(dx) < 1e-9 { dx = 0 }
            if abs(dy) < 1e-9 { dy = 0 }
        } else if abs(dy) <= axisTolerance, abs(dx) >= abs(dy) {
            dy = 0
        } else if abs(dx) <= axisTolerance {
            dx = 0
        }
        if (0...paper.width).contains(fixed.x), (0...paper.height).contains(fixed.y) {
            var fraction = 1.0
            if dx > 0 { fraction = min(fraction, (paper.width - fixed.x) / dx) }
            if dx < 0 { fraction = min(fraction, -fixed.x / dx) }
            if dy > 0 { fraction = min(fraction, (paper.height - fixed.y) / dy) }
            if dy < 0 { fraction = min(fraction, -fixed.y / dy) }
            dx *= fraction
            dy *= fraction
        }
        let moving = CGPoint(x: fixed.x + dx, y: fixed.y + dy)
        return end == .start ? replacing(layer, start: moving, end: fixed)
                             : replacing(layer, start: fixed, end: moving)
    }

    static func aligned(_ layer: LabelLayer, vertical: Bool) -> LabelLayer {
        let a = endpoint(.start, of: layer), b = endpoint(.end, of: layer)
        let half = hypot(b.x - a.x, b.y - a.y) / 2
        let center = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let dx = vertical ? 0 : half, dy = vertical ? half : 0
        return replacing(layer, start: CGPoint(x: center.x - dx, y: center.y - dy),
                         end: CGPoint(x: center.x + dx, y: center.y + dy)) ?? layer
    }

    private static func replacing(_ layer: LabelLayer, start: CGPoint, end: CGPoint) -> LabelLayer? {
        let length = hypot(end.x - start.x, end.y - start.y)
        guard length.isFinite, length >= DocumentLimits.minimumDimensionMM,
              length <= P1PrintGeometry.maximumDimensionMM else { return nil }
        var result = layer
        result.lineUsesEndpoints = true
        result.width = length
        result.height = hitHeight
        result.x = (start.x + end.x) / 2 - length / 2
        result.y = (start.y + end.y) / 2 - hitHeight / 2
        result.rotation = atan2(end.y - start.y, end.x - start.x) * 180 / .pi
        return P1PrintGeometry.supports(result) ? result : nil
    }
}
