import Foundation
import Testing
@testable import Cyclop

struct ScreenshotGalleryTests {
    @Test func findsOnlyRecentScreenshotNamesAndTracksRemovals() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cyclop-screens-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let screenshot = folder.appendingPathComponent("Screenshot 2026-12-05 at 12.00.00.png")
        let second = folder.appendingPathComponent("Снимок экрана 2026-12-05.png")
        let photo = folder.appendingPathComponent("holiday.png")
        for file in [screenshot, second, photo] { try Data([1]).write(to: file) }
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: screenshot.path)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2)], ofItemAtPath: second.path)
        let first = try ScreenshotGallery.findScreenshots(in: folder, customPrefix: "").get()
        #expect(first.map(\.lastPathComponent) == [second.lastPathComponent, screenshot.lastPathComponent])
        try FileManager.default.removeItem(at: second)
        #expect(try ScreenshotGallery.findScreenshots(in: folder, customPrefix: "").get().map(\.lastPathComponent) == [screenshot.lastPathComponent])
        let renamed = folder.appendingPathComponent("Screenshot renamed.png")
        try FileManager.default.moveItem(at: screenshot, to: renamed)
        #expect(try ScreenshotGallery.findScreenshots(in: folder, customPrefix: "").get().map(\.lastPathComponent) == [renamed.lastPathComponent])
    }

    @Test func recognizesCustomScreenshotPrefix() {
        #expect(ScreenshotGallery.isScreenshotName("Capture 2026.png", customPrefix: "Capture"))
        #expect(!ScreenshotGallery.isScreenshotName("photo.png", customPrefix: ""))
    }

    @Test func includesScreenRecordingsButNotUnrelatedMovies() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cyclop-recording-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["Screen Recording 2026-12-16 at 11.34.47.mov", "Запись экрана 2026.mov", "holiday.mov"] {
            try Data([1]).write(to: folder.appendingPathComponent(name))
        }
        let names = Set(try ScreenshotGallery.findScreenshots(in: folder, customPrefix: "").get().map(\.lastPathComponent))
        #expect(names == ["Screen Recording 2026-12-16 at 11.34.47.mov", "Запись экрана 2026.mov"])
    }
}
