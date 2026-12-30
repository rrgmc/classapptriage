import Testing

@testable import ClassAppTriageMac

@MainActor
struct OpenAtLoginTests {
    @Test func openAtLoginShowsTheRealState() {
        let item = InventedLoginItem()
        let model = OpenAtLoginModel(item: item)
        model.refresh()
        #expect(model.state == .off)
        model.setOn(true)
        #expect(model.state == .on)
        // Somebody switches it off in the System Settings.
        item.state = .off
        model.refresh()
        #expect(model.state == .off)
        item.stateAfterRegistering = .needsApproval
        model.setOn(true)
        #expect(model.state == .needsApproval)
        #expect(!model.hasProblem)
        model.setOn(false)
        item.stateAfterRegistering = nil
        model.setOn(true)
        #expect(model.state == .off)
        #expect(model.hasProblem)
    }

    @Test func theTestsNeverUseTheSystem() {
        #expect(AppModel.shared.openAtLogin.item is InventedLoginItem)
    }
}
