import Foundation

enum DocumentTemplate: String, CaseIterable, Identifiable, Sendable {
    case blank, address, price, asset, stock, lab, plant, pantry, cable, gift

    static let gallery: [Self] = [.price, .address, .asset, .stock, .lab, .plant, .pantry, .cable, .gift]

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blank: "空白标签"
        case .address: "地址标签"
        case .price: "价格标签"
        case .asset: "资产标签"
        case .stock: "库存标签"
        case .lab: "实验样品"
        case .plant: "植物组培"
        case .pantry: "食品收纳"
        case .cable: "线缆标签"
        case .gift: "礼物封签"
        }
    }

    var caption: String {
        switch self {
        case .blank: "从空白开始"
        case .address: "收件人、电话和地址"
        case .price: "醒目价格与条形码"
        case .asset: "二维码与设备编号"
        case .stock: "货号、库位和批次"
        case .lab: "样品编号、日期和条件"
        case .plant: "品种、培养基和继代记录"
        case .pantry: "品名、装盒日和食用提示"
        case .cable: "设备归属与端口编号"
        case .gift: "手作包装与送礼"
        }
    }

    var paperSize: PaperSize {
        switch self {
        case .address: PaperSize(widthMM: 45, heightMM: 30)
        case .stock: PaperSize(widthMM: 48, heightMM: 30)
        case .lab: PaperSize(widthMM: 40, heightMM: 25)
        case .cable: PaperSize(widthMM: 40, heightMM: 16)
        case .gift: PaperSize(widthMM: 35, heightMM: 30)
        default: PaperSize(widthMM: 40, heightMM: 30)
        }
    }

    func makeDocument() -> LabelDocument {
        switch self {
        case .blank:
            return LabelDocument(name: "未命名标签", paper: paperSize, layers: [])
        case .address:
            return document([
                text("配送标签 / DELIVERY", 3, 2.5, 39, 3.2, size: 2.1),
                rule(3, 7, 39),
                text("收件人  林同学", 3, 8.7, 39, 5.3, size: 3.6, bold: true),
                text("138 0000 0000", 3, 15.0, 39, 4, size: 2.7, bold: true),
                text("广东省广州市天河区", 3, 20.2, 39, 3.9, size: 2.5),
                text("示例路 12 号", 3, 24.2, 39, 3.9, size: 2.5),
            ])
        case .price:
            return document([
                text("手作摩卡", 3, 2.5, 34, 4.6, size: 3.2, bold: true),
                rule(3, 8, 34),
                text("¥ 29.90", 3, 8.8, 34, 10, size: 7.1, bold: true),
                code(.barcode, "SKU-02990", 3, 20, 34, 7),
            ])
        case .asset:
            return document([
                text("设备资产 / ASSET", 3, 2.3, 34, 4.5, size: 3.0, bold: true),
                rule(3, 8, 34),
                code(.qrCode, "P1-ASSET-0001", 3, 11, 15, 15),
                text("A-0001", 20, 11.5, 17, 5, size: 3.4, bold: true),
                text("设备：显微镜", 20, 17.5, 17, 4, size: 2.3),
                text("部门：实验室", 20, 22.4, 17, 4, size: 2.3),
            ])
        case .stock:
            return document([
                text("库存 / INVENTORY", 3, 2.2, 42, 4, size: 2.6, bold: true),
                text("B-024", 3, 7, 23, 7, size: 5, bold: true),
                text("库位  A-03", 27, 8.6, 18, 4, size: 2.5),
                rule(3, 15, 42),
                code(.barcode, "B024-2612", 4, 17, 40, 7),
                text("批次  2612", 3, 25, 42, 3.2, size: 2.2, alignment: .center),
            ])
        case .lab:
            return document([
                text("实验样品 / SAMPLE", 3, 2, 34, 3.4, size: 2.4, bold: true),
                rule(3, 6.5, 34),
                text("S-024", 3, 7.3, 34, 7, size: 4.9, bold: true),
                text("日期  2026-12-13", 3, 15, 34, 3.5, size: 2.4),
                text("条件  4 °C", 3, 19.5, 34, 3.5, size: 2.4),
            ])
        case .plant:
            return document([
                text("组培记录 / CULTURE", 3, 2.4, 34, 3.6, size: 2.4),
                text("紫薇 · 小叶", 3, 7.3, 34, 6, size: 4.0, bold: true),
                rule(3, 14.3, 34),
                text("培养基  WPM", 3, 16, 34, 3.7, size: 2.5),
                text("代次  P03", 3, 20.5, 34, 3.6, size: 2.5),
                text("接种  2026-12-13", 3, 25, 34, 3.5, size: 2.4),
            ])
        case .pantry:
            return document([
                outline(2.6, 2.6, 34.8, 24.8),
                text("厨房收纳", 5, 4.5, 30, 3.6, size: 2.4, alignment: .center),
                text("燕麦片", 5, 9.2, 30, 7, size: 4.8, bold: true, alignment: .center),
                rule(9, 17.4, 22),
                text("装盒  2026-12-13", 5, 19.1, 30, 3.5, size: 2.3, alignment: .center),
                text("建议密封保存", 5, 23.2, 30, 3.3, size: 2.2, alignment: .center),
            ])
        case .cable:
            return document([
                text("USB-C", 3, 2.4, 22, 6, size: 4, bold: true),
                text("PORT 01", 25, 3.6, 12, 4.2, size: 2.5, bold: true, alignment: .trailing),
                rule(3, 9, 34),
                text("书桌扩展坞", 3, 10.3, 34, 3.7, size: 2.6),
            ])
        case .gift:
            return document([
                text("HANDMADE", 3, 3.3, 29, 4, size: 2.5, alignment: .center),
                rule(11, 9, 13),
                text("一份心意", 3, 11, 29, 8, size: 5, bold: true, alignment: .center),
                rule(11, 21, 13),
                text("FOR YOU", 3, 23, 29, 4, size: 2.5, alignment: .center),
            ])
        }
    }

    private func document(_ layers: [LabelLayer]) -> LabelDocument {
        LabelDocument(name: displayName, paper: paperSize, layers: layers)
    }

    private func text(_ content: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double,
                      size: Double, bold: Bool = false, alignment: LabelTextAlignment = .leading) -> LabelLayer {
        var layer = LabelLayer.text(content, x: x, y: y, fontSizeMM: size)
        layer.width = width
        layer.height = height
        layer.isBold = bold
        layer.textAlignment = alignment
        return layer
    }

    private func rule(_ x: Double, _ y: Double, _ width: Double) -> LabelLayer {
        var layer = LabelLayer.shape(.line, x: x, y: y)
        layer.width = width
        return layer
    }

    private func outline(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> LabelLayer {
        var layer = LabelLayer.shape(.rectangle, x: x, y: y)
        layer.width = width
        layer.height = height
        return layer
    }

    private func code(_ kind: LabelLayer.Kind, _ payload: String, _ x: Double, _ y: Double,
                      _ width: Double, _ height: Double) -> LabelLayer {
        var layer = LabelLayer.shape(kind, x: x, y: y)
        layer.text = payload
        layer.width = width
        layer.height = height
        return layer
    }
}

enum PendingDocumentAction: Sendable, Equatable {
    case newDocument(DocumentTemplate)
    case open(URL)
    case terminate

    var confirmationName: String {
        switch self {
        case .newDocument: "新建标签"
        case .open: "打开其他标签"
        case .terminate: "退出 P1 Label"
        }
    }
}

enum UnsavedChangesDecision {
    case save
    case discard
    case cancel
}
