import Testing
import TriageKit

@testable import ClassAppTriageMac

@MainActor
struct UpdatesTests {
    @Test func theTestsNeverAskGitHub() {
        #expect(!AppModel.shared.services.updates.canCheck)
        #expect(!TestApp().model.services.updates.canCheck)
    }
}
