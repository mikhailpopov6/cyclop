import Foundation
import Testing
@testable import Cyclop

@MainActor
struct ConfigStoreTests {
    @Test func closeDelayMigratesAndPersists() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("config.json")
        try Data(#"{"openDelay":0.25,"showOnAllDisplays":false}"#.utf8).write(to: file)

        let original = ConfigStore(file: file)
        #expect(!original.fileBroken)
        #expect(original.closeDelay == 0.35)
        #expect(original.openDelay == 0.25)
        original.closeDelay = 1.25

        let reloaded = ConfigStore(file: file)
        #expect(reloaded.closeDelay == 1.25)
        #expect(reloaded.openDelay == 0.25)
        #expect(!reloaded.showOnAllDisplays)
    }

    @Test func closeDelayIsClampedForHandEditedConfig() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("config.json")
        try Data(#"{"closeDelay":10}"#.utf8).write(to: file)
        #expect(ConfigStore(file: file).closeDelay == ConfigStore.closeDelayRange.upperBound)
        try Data(#"{"closeDelay":-1}"#.utf8).write(to: file)
        #expect(ConfigStore(file: file).closeDelay == ConfigStore.closeDelayRange.lowerBound)
    }
}
