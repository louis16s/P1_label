import Foundation
import Testing
@testable import P1Label

struct BatchPrintPlanTests {
    @Test func selectedRowsKeepSourceOrderAndDeduplicate() throws {
        let plan = try BatchPrintPlan(scope: .rows("８， ２–５、4, 1"), totalRows: 10)
        #expect(Array(plan.rows) == [1, 2, 3, 4, 5, 8])
        #expect(plan.rows.count == 6)
        #expect(plan.summary == "第 1–8 行中的 6 行")
    }

    @Test(arguments: ["", "0", "11", "4-2", "1-", "1,,2", "1.5", "1,2,", "1-2-3", "99999999999999999999"])
    func rejectsInvalidSelections(_ input: String) {
        #expect(throws: BatchPrintPlan.SelectionError.self) {
            try BatchPrintPlan(scope: .rows(input), totalRows: 10)
        }
    }

    @MainActor
    @Test func selectedCSVRowsPreserveOriginalValuesAndTrialIgnoresCopies() async throws {
        let name = "P1Label.batch.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = AppModel(preferences: defaults)
        model.addTextLayer()
        model.document.layers[0].text = "{{序号}} {{编号}}"
        model.serialStart = 81
        model.printCopies = 3
        model.batchRecords = [["编号": "AX"], ["编号": "BY"], ["编号": "CZ"], ["编号": "DW"]]
        let plan = try BatchPrintPlan(scope: .rows("4,2"), totalRows: model.batchRowCount)
        let label2 = try await expectedData(model, text: "82 BY", copies: 1)
        let rows2And4 = try await expectedData(model, text: "82 BY", copies: 3)
            + expectedData(model, text: "84 DW", copies: 3)

        model.prepareBatchPrint(plan: plan, trial: true)
        await model.waitForPrintPreparation()
        let trial = try #require(model.pendingPrint)
        #expect(trial.settings?.copies == 1)
        #expect(trial.name == "批量试打 · 第 2 行（1 张）")
        #expect(trial.data == label2)
        #expect(model.printCopies == 3)

        model.prepareBatchPrint(plan: plan)
        await model.waitForPrintPreparation()
        let batch = try #require(model.pendingPrint)
        #expect(batch.name == "批量标签 · 第 2–4 行中的 2 行（6 张）")
        #expect(batch.data == rows2And4)
        #expect(model.document.layers[0].text == "{{序号}} {{编号}}")
    }

    @MainActor
    @Test func rangeErrorsUseOriginalRowAndStalePlanNeverPrints() async throws {
        let name = "P1Label.batch.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = AppModel(preferences: defaults)
        model.addTextLayer()
        model.document.layers[0].text = "{{编号}}"
        model.batchRecords = [["编号": "1"], ["编号": "2"], ["ID": "3"]]
        let plan = try BatchPrintPlan(scope: .rows("3"), totalRows: model.batchRowCount)

        model.prepareBatchPrint(plan: plan)
        await model.waitForPrintPreparation()
        #expect(model.pendingPrint == nil)
        #expect(model.printStatus.contains("第 3 条批量记录缺少字段：编号"))

        let beforeReplacement = model.batchDataRevision
        model.batchRecords = [["编号": "6"], ["编号": "7"], ["编号": "8"]]
        model.prepareBatchPrint(plan: plan, expectedRevision: beforeReplacement)
        #expect(model.pendingPrint == nil)
        #expect(model.printStatus.contains("批量数据已变更"))

        model.batchRecords.removeLast()
        model.prepareBatchPrint(plan: plan)
        #expect(model.pendingPrint == nil)
        #expect(model.printStatus.contains("批量数据已变更"))
    }

    @MainActor
    @Test func changingCopiesDuringConfirmationCannotPrepareTheWrongQuantity() async throws {
        let name = "P1Label.batch.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = AppModel(preferences: defaults)
        model.addTextLayer()
        model.printCopies = 3
        let plan = try BatchPrintPlan(scope: .rows("1–2"), totalRows: model.batchRowCount)
        model.prepareBatchPrint(plan: plan, expectedCopies: 2)
        #expect(model.pendingPrint == nil)
        #expect(model.printStatus.contains("打印份数已变更"))
        model.prepareBatchPrint(plan: plan, trial: true, expectedCopies: 2)
        await model.waitForPrintPreparation()
        #expect(model.pendingPrint?.settings?.copies == 1)
    }

    @MainActor
    private func expectedData(_ model: AppModel, text: String, copies: Int) async throws -> Data {
        var document = model.document
        document.layers[0].text = text
        document.layers[0].fitTextToPaper(document.paper)
        return try await PrintJobBuilder.documentData(
            document: document, settings: model.currentPrintJobSettings.withCopies(copies)
        )
    }
}
