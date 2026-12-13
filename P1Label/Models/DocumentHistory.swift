import Foundation

struct DocumentHistory {
    private static let maximumUndoCount = 100
    private static let coalescingInterval = 0.45

    private var undoStack: [LabelDocument] = []
    private var redoStack: [LabelDocument] = []
    private var lastEditDate = Date.distantPast
    private var savedDocument: LabelDocument
    private var transactionActive = false
    private var transactionRecorded = false

    init(savedDocument: LabelDocument) {
        self.savedDocument = savedDocument
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    func isDirty(_ document: LabelDocument) -> Bool {
        document != savedDocument
    }

    mutating func recordChange(
        from previous: LabelDocument,
        at date: Date = Date()
    ) {
        if transactionActive, transactionRecorded {
            lastEditDate = date
            redoStack.removeAll()
            return
        }
        if undoStack.isEmpty || date.timeIntervalSince(lastEditDate) > Self.coalescingInterval {
            undoStack.append(previous)
            if undoStack.count > Self.maximumUndoCount {
                undoStack.removeFirst(undoStack.count - Self.maximumUndoCount)
            }
        }
        lastEditDate = date
        transactionRecorded = transactionActive
        redoStack.removeAll()
    }

    mutating func beginTransaction() {
        if !transactionActive {
            transactionActive = true
            transactionRecorded = false
            lastEditDate = .distantPast
        }
    }

    mutating func endTransaction() {
        // Canvas mouse-up ends a drag on every click, including clicks that
        // never began a transaction. Resetting the coalescing clock without an
        // active transaction would split the next rapid edit into a separate
        // undo step, so an inactive end is a no-op.
        guard transactionActive else { return }
        transactionActive = false
        transactionRecorded = false
        lastEditDate = .distantPast
    }

    mutating func undo(current: LabelDocument) -> LabelDocument? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        transactionActive = false
        transactionRecorded = false
        lastEditDate = .distantPast
        return previous
    }

    mutating func redo(current: LabelDocument) -> LabelDocument? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        transactionActive = false
        transactionRecorded = false
        lastEditDate = .distantPast
        return next
    }

    mutating func reset(savedDocument: LabelDocument) {
        undoStack.removeAll()
        redoStack.removeAll()
        lastEditDate = .distantPast
        transactionActive = false
        transactionRecorded = false
        self.savedDocument = savedDocument
    }

    mutating func markSaved(_ document: LabelDocument) {
        savedDocument = document
    }
}
