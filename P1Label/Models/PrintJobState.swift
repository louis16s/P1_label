import Foundation

enum PrintConfirmationLocation {
    case editor, printer, settings, history
}

struct PendingPrint: Identifiable, Sendable {
    enum Source: Sendable, Equatable {
        case calibration
        case paperCalibration
        case document
    }

    let id = UUID()
    let data: Data
    let name: String
    let source: Source
    var settings: PrintJobSettings? = nil
    var calibrationPaper: PaperSize? = nil
}

enum LayerAlignment {
    case left
    case horizontalCenter
    case right
    case top
    case verticalCenter
    case bottom
}
