import Foundation

enum LabelCodeContent {
    enum Issue: Equatable {
        case emptyQR, emptyBarcode, unsupportedBarcode

        var message: String {
            switch self {
            case .emptyQR: "请填写二维码内容"
            case .emptyBarcode: "请填写条形码内容"
            case .unsupportedBarcode: "Code 128 仅支持英文字母、数字和半角符号，不支持中文、全角字符或换行"
            }
        }
    }

    static func issue(kind: LabelLayer.Kind, text: String) -> Issue? {
        switch kind {
        case .qrCode:
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .emptyQR : nil
        case .barcode:
            if text.isEmpty || text.utf8.allSatisfy({ $0 == 0x20 }) { return .emptyBarcode }
            return text.utf8.allSatisfy { (0x20...0x7e).contains($0) } ? nil : .unsupportedBarcode
        default:
            return nil
        }
    }
}
