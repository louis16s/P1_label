import SwiftUI

struct ContentView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var model: AppModel
    @State private var showsPrintPreview = false
    @State private var printsAfterPreview = false
    @State private var pendingTemplate: DocumentTemplate?

    var body: some View {
        EditorView(model: model)
            .toolbar {
                MainToolbar(model: model, showPrintPreview: { showsPrintPreview = true })
            }
            .toolbarBackground(colorScheme == .light ? Color.white : Color(nsColor: .windowBackgroundColor),
                               for: .windowToolbar)
            .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
            .sheet(isPresented: $model.showsTemplateGallery, onDismiss: {
                if let template = pendingTemplate {
                    pendingTemplate = nil
                    model.requestTemplate(template)
                }
            }) {
                TemplateGalleryView { template in
                    pendingTemplate = template
                    model.showsTemplateGallery = false
                }
            }
            .sheet(isPresented: $showsPrintPreview, onDismiss: {
                if printsAfterPreview {
                    printsAfterPreview = false
                    model.prepareDocumentPrint()
                }
            }) {
                PrintPreviewSheet(document: model.document, settings: model.currentPrintJobSettings) {
                    printsAfterPreview = true
                    showsPrintPreview = false
                }
            }
            .task {
                await model.discoverPrinterAutomatically()
            }
            .printConfirmation(model, at: .editor)
            .alert("保存更改？", isPresented: Binding(
                get: { model.pendingDocumentAction != nil },
                set: { presented in
                    if !presented, model.pendingDocumentAction != nil {
                        model.resolveUnsavedChanges(.cancel)
                    }
                }
            )) {
                Button("不保存", role: .destructive) {
                    model.resolveUnsavedChanges(.discard)
                }
                Button("取消", role: .cancel) {
                    model.resolveUnsavedChanges(.cancel)
                }
                Button("保存") {
                    model.resolveUnsavedChanges(.save)
                }
            } message: {
                Text(
                    "“\(model.document.name)”包含未保存的更改；要在\(model.pendingDocumentAction?.confirmationName ?? "继续")前保存吗？"
                )
            }
    }

}

extension View {
    func printConfirmation(_ model: AppModel, at location: PrintConfirmationLocation) -> some View {
        modifier(PrintConfirmation(model: model, location: location))
    }
}

private struct PrintConfirmation: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    let model: AppModel
    let location: PrintConfirmationLocation

    @State private var isPresented = false

    private var presentationID: UUID? {
        model.presentsPrintConfirmation(in: location) ? model.pendingPrint?.id : nil
    }

    func body(content: Content) -> some View {
        // The alert owns its animation state; only its explicitly chosen
        // action cancels, sends or hands off the pending job.
        content
            .onChange(of: presentationID, initial: true) { _, id in
                isPresented = id != nil
            }
            .alert("确认打印", isPresented: $isPresented) {
            Button("取消", role: .cancel) { model.cancelPendingPrint() }
            if model.hasConnectedPrinter {
                Button("确认打印") { model.confirmPendingPrint() }
                    .disabled(model.isSendingPrint)
            } else {
                Button("打开打印机设置") {
                    model.movePrintConfirmationToPrinter()
                    if location != .editor { openWindow(id: "main") }
                }
            }
        } message: {
            Text(model.pendingPrintConfirmationMessage)
        }
    }
}
