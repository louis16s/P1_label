import SwiftUI

struct PrinterView: View {
    @Environment(\.openWindow) private var openWindow
    @Bindable var model: AppModel
    private var bluetoothPrinter: BluetoothPrinterController { model.bluetoothPrinter }

    var body: some View {
        Form {
            Section("连接状态") {
                HStack(alignment: .center, spacing: 7) {
                    Image(systemName: model.hasConnectedPrinter ? "printer.fill" : "printer")
                        .foregroundStyle(connectionStatusColor)
                    Text(model.hasConnectedPrinter ? model.activePrintConnectionName
                         : model.isDiscoveringUSB ? "正在检测 USB…" : "未连接")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button(action: refreshConnectionAndStatus) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新连接")
                    .help("重新检测 USB 或读取已连接的打印机状态")
                    .disabled(model.isDiscoveringUSB || model.isVerifyingUSB || model.isSendingPrint)
                }
                if model.hasConnectedPrinter {
                    Text(connectionStatusTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(connectionStatusColor)
                }
                if !model.hasConnectedPrinter || displayedDeviceStatus?.isReady != true || model.isVerifyingUSB {
                    Text(connectionStatusDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.hasPrintWaitingInPrinterPane, !model.hasConnectedPrinter {
                    let jobName = model.pendingPrint?.name ?? "标签"
                    VStack(alignment: .leading, spacing: 5) {
                        Text("待打印：\(jobName)").font(.caption).lineLimit(2)
                        Button("取消待打印任务") { model.cancelPendingPrint() }
                    }
                }
            }
            Section("蓝牙") {
                HStack {
                    Text(bluetoothStateText)
                    Spacer()
                    if bluetoothPrinter.state == .scanning {
                        Button("停止扫描") { bluetoothPrinter.stopScan() }
                    } else {
                        Button("扫描蓝牙") { bluetoothPrinter.startScan() }
                    }
                }
                if model.bluetoothPrinter.peripherals.isEmpty {
                    Text("尚未发现蓝牙设备")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.bluetoothPrinter.peripherals) { device in
                        HStack {
                            Image(systemName: bluetoothSignalIcon(device.rssi))
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.name).lineLimit(1)
                                Text("信号 \(device.rssi) dBm")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model.bluetoothPrinter.connectedID == device.id {
                                Button("断开连接") {
                                    model.bluetoothPrinter.disconnect()
                                }
                            } else {
                                Button("连接") {
                                    model.bluetoothPrinter.connect(to: device.id)
                                }
                                .disabled(model.bluetoothPrinter.isConnecting)
                            }
                        }
                    }
                }
            }
            Section("纸张与打印") {
                Picker("纸张类型", selection: $model.paperMode) {
                    ForEach(P1PaperMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                if model.paperMode != .continuous {
                    Stepper(
                        "间隙长度：\(model.gapLengthMM) mm",
                        value: $model.gapLengthMM,
                        in: 1...10
                    )
                }
                Picker("打印浓度", selection: $model.printDarkness) {
                    Text("跟随打印机").tag(0)
                    Text("最淡 · 1").tag(1)
                    Text("正常 · 6").tag(6)
                    Text("较浓 · 10").tag(10)
                    Text("最浓 · 15").tag(15)
                }
                Picker("打印速度", selection: $model.printSpeed) {
                    Text("跟随打印机").tag(0)
                    Text("最慢 · 1").tag(1)
                    Text("正常 · 3").tag(3)
                    Text("最快 · 5").tag(5)
                }
                Stepper("打印份数：\(model.printCopies)", value: $model.printCopies, in: 1...99)
                Toggle("反色打印", isOn: $model.printInverted)
                Button("校准纸张间隙…", systemImage: "arrow.up.and.down.text.horizontal") {
                    model.preparePaperCalibration(from: .printer)
                }
                .disabled(!model.hasConnectedPrinter || model.paperMode == .continuous)
            }
            Section {
                DisclosureGroup("USB 诊断与校准") {
                    if model.usbDevices.isEmpty {
                        Text("未检测到 USB 打印机")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(model.usbDevices) { device in
                            Text(device.productName)
                        }
                    }
                    Button("验证打印通道", systemImage: "checkmark.circle") {
                        model.verifyUSBInterface()
                    }
                    .disabled(model.usbDevices.isEmpty || model.isVerifyingUSB || model.isSendingPrint)
                    Button("打印校准页…", systemImage: "printer") {
                        model.prepareTestPrint(from: .printer)
                    }
                    .disabled(!model.hasConnectedPrinter || model.isSendingPrint)
                }
                DisclosureGroup("记录与诊断") {
                    VStack(alignment: .leading, spacing: 6) {
                        Button("打印历史…", systemImage: "clock.arrow.circlepath") {
                            openWindow(id: "print-history")
                        }
                        Button("导出脱敏诊断…", systemImage: "square.and.arrow.up") {
                            model.requestExportDiagnosticReport()
                        }
                        Text("不包含标签内容、文件路径、设备标识或打印数据")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .controlSize(.small)
    }

    private var bluetoothStateText: String {
        switch model.bluetoothPrinter.state {
        case .disconnected: "未扫描"
        case .scanning: "正在扫描…"
        case .connecting(let name): "正在连接 \(name)…"
        case .connected(let name): "已连接 \(name)"
        case .failed(let reason): AppModel.normalizedPrinterStatus(reason)
        }
    }

    private func refreshConnectionAndStatus() {
        if bluetoothPrinter.isConnected {
            model.refreshPrinterStatus()
            return
        }
        model.refreshUSBDevices()
    }

    private var displayedDeviceStatus: P1DeviceStatus? {
        if bluetoothPrinter.isConnected {
            return bluetoothPrinter.latestDeviceStatus ?? model.deviceStatus
        }
        return model.deviceStatus
    }

    private var connectionStatusTitle: String {
        if let status = displayedDeviceStatus {
            return status.title
        }
        return model.hasConnectedPrinter ? "等待读取状态" : "未连接打印机"
    }

    private var connectionStatusDetail: String {
        guard model.hasConnectedPrinter else {
            return "接入 USB 后点刷新，或扫描蓝牙"
        }
        guard let status = displayedDeviceStatus else {
            return "点刷新读取设备状态"
        }
        if model.printStatus.contains("验证") {
            return model.printStatus
        }
        return AppModel.normalizedPrinterStatus(status.detail)
    }

    private var connectionStatusColor: Color {
        guard let status = displayedDeviceStatus else {
            return model.hasConnectedPrinter ? Color.accentColor : .secondary
        }
        return statusColor(status)
    }

    private func statusColor(_ status: P1DeviceStatus) -> Color {
        switch status.severity {
        case .ready: .green
        case .warning: .orange
        case .error: .red
        case .unknown: .secondary
        }
    }

    private func bluetoothSignalIcon(_ rssi: Int) -> String {
        switch rssi {
        case (-60)...: "wifi"
        case -75 ..< -60: "wifi.exclamationmark"
        default: "antenna.radiowaves.left.and.right.slash"
        }
    }
}
