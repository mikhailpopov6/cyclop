import AppKit
import Translation

/// Apple's on-device translator, driven from the panel.
///
/// The session is not ours to create: `translationTask` hands one over and owns
/// its lifetime, so everything here is about deciding *what* to translate and
/// holding the result. `TranslatePane` supplies the session.
@MainActor
final class Translator: ObservableObject {
    static let russian = Locale.Language(identifier: "ru")
    static let english = Locale.Language(identifier: "en")

    /// Both ends are always named. Leaving the source to the framework looks
    /// tempting, but its identifier is a separate asset that is not installed
    /// either — auto-detection fails with `unableToIdentifyLanguage`, and the
    /// translation that follows hangs instead of returning an error.
    struct Route: Equatable {
        var source: Locale.Language
        var target: Locale.Language
    }

    /// Keyed by the pane's debounced task. The counter is what makes a retry of
    /// unchanged text a new request rather than a no-op.
    struct Request: Equatable {
        var text: String
        var attempt: Int
    }

    @Published var input = "" {
        didSet {
            guard input != oldValue else { return }
            activeRequest = nil
            output = ""
            failure = nil
            needsDownload = false
            isWorking = !trimmed.isEmpty
        }
    }
    @Published private(set) var output = ""
    @Published private(set) var failure: String?
    /// The failure is a missing language pack, which is a thing the user can
    /// go and fix — so the pane offers the button that takes them there.
    @Published private(set) var needsDownload = false
    @Published private(set) var isWorking = false

    @Published private var attempt = 0
    private var activeRequest: Request?

    var request: Request { Request(text: input, attempt: attempt) }
    var trimmed: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    var route: Route { Self.route(for: trimmed) }

    /// Russian goes out to English, everything else comes in to Russian.
    ///
    /// Decided by script rather than by language detection: a single word is
    /// far too short to identify reliably, and "привет" comes back as Bulgarian
    /// often enough to matter.
    static func route(for text: String) -> Route {
        let cyrillic = text.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }
        return cyrillic
            ? Route(source: russian, target: english)
            : Route(source: english, target: russian)
    }

    func retry() {
        activeRequest = nil
        failure = nil
        needsDownload = false
        isWorking = !trimmed.isEmpty
        attempt += 1
    }

    func clear() {
        output = ""
        failure = nil
        needsDownload = false
        isWorking = false
        activeRequest = nil
    }

    func reset() {
        input = ""
        clear()
    }

    /// Check before creating the SwiftUI translation task: macOS may defer the
    /// task itself until its language assets exist. A failed preflight must not
    /// silently wait behind a system prompt hidden by the notch panel.
    func prepare(
        _ requested: Request,
        check: (Route) async -> LanguageAvailability.Status = { route in
            await LanguageAvailability().status(from: route.source, to: route.target)
        }
    ) async -> Route? {
        let text = requested.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, requested == request else { return nil }
        let route = Self.route(for: text)
        let status = await check(route)
        guard !Task.isCancelled, requested == request else { return nil }
        guard status == .installed else {
            output = ""
            activeRequest = nil
            isWorking = false
            needsDownload = status == .supported
            failure = needsDownload
                ? localized("The %@ → %@ language pack is not installed.", Self.name(route.source), Self.name(route.target))
                : localized("macOS does not translate this pair of languages.")
            return nil
        }
        failure = nil
        needsDownload = false
        activeRequest = requested
        return route
    }

    func run(_ session: sending TranslationSession) async {
        guard let requested = activeRequest, requested == request else { return }
        let route = Self.route(for: requested.text)
        guard session.sourceLanguage == route.source, session.targetLanguage == route.target else { return }

        do {
            let response = try await session.translate(requested.text.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !Task.isCancelled, requested == request, activeRequest == requested else { return }
            output = response.targetText
            failure = nil
            needsDownload = false
            isWorking = false
        } catch {
            guard !Task.isCancelled, requested == request, activeRequest == requested else { return }
            output = ""
            needsDownload = false
            failure = error.localizedDescription
            isWorking = false
        }
    }

    func copyOutput() {
        guard !output.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(output, forType: .string)
    }

    /// "Русский", "English" — for the column headers. Named in the language the
    /// panel itself is in, not in the system's: those two can differ, and a
    /// column headed in one language above a button worded in another reads as
    /// a mistake.
    static func name(_ language: Locale.Language) -> String {
        guard let code = language.languageCode?.identifier,
              let name = Locale(identifier: appLanguage).localizedString(forLanguageCode: code) else {
            return language.languageCode?.identifier.uppercased() ?? "?"
        }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Short code for the header badge — "EN → RU" reads at a glance where a
    /// spelled-out name would not fit in the strip.
    static func code(_ language: Locale.Language) -> String {
        language.languageCode?.identifier.uppercased() ?? "?"
    }

    /// System Settings → General → Language & Region, which is where the
    /// "Translation Languages…" button lives.
    static func openLanguageSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
