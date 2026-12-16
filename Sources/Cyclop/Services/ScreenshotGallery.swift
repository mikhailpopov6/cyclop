import AppKit
import CoreServices
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// Shows screenshots already in the folder selected by the user. This is a
/// view of the original files: it never moves, copies, or deletes them.
@MainActor
final class ScreenshotGallery: ObservableObject {
    struct Item: Identifiable {
        let url: URL
        var icon: NSImage
        var id: URL { url }
        var isVideo: Bool { UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true }
    }

    @Published private(set) var items: [Item] = []
    @Published private(set) var error: String?
    private var generation = 0

    func clear() {
        generation += 1
        items = []
        error = nil
    }

    func refresh(folder: URL?) {
        guard let folder else { clear(); return }
        generation += 1
        let requestedGeneration = generation
        let prefix = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "name") ?? ""
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Self.findScreenshots(in: folder, customPrefix: prefix)
            }.value
            guard requestedGeneration == generation else { return }
            switch result {
            case .success(let urls):
                error = nil
                items = urls.map { Item(url: $0, icon: NSWorkspace.shared.icon(for: UTType(filenameExtension: $0.pathExtension)?.conforms(to: .movie) == true ? .movie : .image)) }
                for url in urls { loadThumbnail(url) }
            case .failure:
                items = []
                error = localized("Can't read the screenshots folder. Choose it again.")
            }
        }
    }

    /// Only actual screenshots: Spotlight's metadata flag or the screenshot
    /// naming convention (including the user's configured prefix). Arbitrary
    /// pictures copied into the directory are not treated as screenshots.
    nonisolated static func isScreenshotName(_ name: String, customPrefix: String) -> Bool {
        let prefixes = ["Screenshot", "Screen Shot", "Снимок экрана", "Снимок экрана ", customPrefix]
        return prefixes.filter { !$0.isEmpty }.contains {
            name.range(of: $0, options: [.anchored, .caseInsensitive]) != nil
        }
    }

    nonisolated static func isRecordingName(_ name: String) -> Bool {
        ["Screen Recording", "Запись экрана"].contains {
            name.range(of: $0, options: [.anchored, .caseInsensitive]) != nil
        }
    }

    nonisolated static func findScreenshots(in folder: URL, customPrefix: String) -> Result<[URL], Error> {
        do {
            let urls = try FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
            let matches: [(URL, Date)] = urls.compactMap { url in
                guard let type = UTType(filenameExtension: url.pathExtension),
                      type.conforms(to: .image) || type.conforms(to: .movie),
                      let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                      values.isRegularFile == true else { return nil }
                let flagged = MDItemCreateWithURL(nil, url as CFURL)
                    .flatMap { MDItemCopyAttribute($0, "kMDItemIsScreenCapture" as CFString) } as? Bool ?? false
                let namedCapture = type.conforms(to: .image)
                    ? isScreenshotName(url.lastPathComponent, customPrefix: customPrefix)
                    : isRecordingName(url.lastPathComponent)
                guard flagged || namedCapture else { return nil }
                return (url, values.contentModificationDate ?? .distantPast)
            }
            return .success(matches.sorted { $0.1 > $1.1 }.prefix(40).map(\.0))
        } catch { return .failure(error) }
    }

    private func loadThumbnail(_ url: URL) {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 96, height: 96), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { @Sendable [weak self] representation, _ in
            guard let representation else { return }
            let image = representation.cgImage
            let size = representation.nsImage.size
            Task { @MainActor in
                guard let self, let index = self.items.firstIndex(where: { $0.url == url }) else { return }
                self.items[index].icon = NSImage(cgImage: image, size: size)
            }
        }
    }

    func copy(_ url: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
        pasteboard.setData(Data(), forType: .cyclopInternal)
        if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image),
           let data = try? Data(contentsOf: url) {
            pasteboard.setData(data, forType: NSPasteboard.PasteboardType(type.identifier))
        }
    }
}
