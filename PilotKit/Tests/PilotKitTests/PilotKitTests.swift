import Testing
@testable import PilotKit

@Test func versionExists() {
    #expect(!PilotKit.version.isEmpty)
}
