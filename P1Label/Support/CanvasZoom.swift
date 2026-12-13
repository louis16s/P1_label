enum CanvasZoom {
    static let fitted = 1.0
    static let percentages = Array(stride(from: 50, through: 200, by: 10))
        + [225, 250, 275, 300, 350, 400, 500, 600, 700, 800]
    static let presets = [50, 100, 110, 150, 200, 300, 400, 600, 800]

    static func percent(_ scale: Double) -> Int {
        guard scale.isFinite else { return 100 }
        return Int((min(8, max(0.5, scale)) * 100).rounded())
    }

    static func increase(from scale: Double) -> Double? {
        percentages.first { $0 > percent(scale) }.map { Double($0) / 100 }
    }

    static func decrease(from scale: Double) -> Double? {
        percentages.last { $0 < percent(scale) }.map { Double($0) / 100 }
    }
}
