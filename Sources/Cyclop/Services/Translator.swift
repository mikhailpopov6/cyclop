import AppKit
import NaturalLanguage

/// Online translation, driven by the panel's debounced task.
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
        var route: Route
        var automatic: Bool
    }

    @Published var input = "" {
        didSet {
            guard input != oldValue else { return }
            detectedSource = nil
            detectedTarget = nil
            if automaticallyDetectsLanguage, let detected = Self.automaticRoute(for: input) {
                route = detected
            }
            activeRequest = nil
            output = ""
            failure = nil
            isWorking = !trimmed.isEmpty
        }
    }
    @Published private(set) var output = ""
    @Published private(set) var failure: String?
    @Published private(set) var isWorking = false
    @Published private(set) var automaticallyDetectsLanguage = true
    @Published private(set) var detectedSource: Locale.Language?
    @Published private(set) var detectedTarget: Locale.Language?

    @Published private(set) var route = Route(source: english, target: russian) {
        didSet {
            guard route != oldValue else { return }
            attempt += 1
            activeRequest = nil
            output = ""
            failure = nil
            isWorking = !trimmed.isEmpty
        }
    }

    @Published private var attempt = 0
    private var activeRequest: Request?

    var request: Request { Request(text: input, attempt: attempt, route: route, automatic: automaticallyDetectsLanguage) }
    var trimmed: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    var displayedSource: Locale.Language { automaticallyDetectsLanguage ? (detectedSource ?? route.source) : route.source }
    var displayedTarget: Locale.Language { automaticallyDetectsLanguage ? (detectedTarget ?? route.target) : route.target }

    /// Keep a concrete source for Translation.framework: its automatic source
    /// requires a separate asset and can stall when that asset is missing.
    static func automaticRoute(for text: String) -> Route? {
        guard text.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) }) else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let detected = recognizer.dominantLanguage else { return nil }
        let scores = recognizer.languageHypotheses(withMaximum: 5)
        // The system can rate the short Russian greeting «привет» as Bulgarian.
        // Prefer Russian only where it is a close, substantial alternative.
        let russianScore = scores[.russian] ?? 0
        let detectedScore = scores[detected] ?? 0
        let isRussian = detected == .russian || (russianScore >= 0.35 && detectedScore - russianScore < 0.15)
        let source = isRussian ? russian : Locale.Language(identifier: detected.rawValue)
        return Route(source: source, target: isRussian ? english : russian)
    }

    func useAutomaticLanguage() {
        automaticallyDetectsLanguage = true
        detectedSource = nil
        detectedTarget = nil
        if let detected = Self.automaticRoute(for: input) { route = detected }
    }

    func selectSource(_ language: Locale.Language) {
        let currentTarget = displayedTarget
        if language == currentTarget {
            swapLanguages()
        } else {
            automaticallyDetectsLanguage = false
            route = Route(source: language, target: currentTarget)
        }
    }

    func selectTarget(_ language: Locale.Language) {
        let currentSource = displayedSource
        if language == currentSource {
            swapLanguages()
        } else {
            automaticallyDetectsLanguage = false
            route = Route(source: currentSource, target: language)
        }
    }

    func swapLanguages() {
        let currentSource = displayedSource
        let currentTarget = displayedTarget
        automaticallyDetectsLanguage = false
        let translated = output
        route = Route(source: currentTarget, target: currentSource)
        if !translated.isEmpty { input = translated }
    }

    func retry() {
        activeRequest = nil
        failure = nil
        isWorking = !trimmed.isEmpty
        attempt += 1
    }

    func clear() {
        output = ""
        failure = nil
        isWorking = false
        activeRequest = nil
    }

    func reset() {
        input = ""
        clear()
    }

    func translate(_ requested: Request, fetch: (String, String, String) async throws -> OnlineResult = Translator.fetchOnline) async {
        guard !requested.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, requested == request else { return }
        activeRequest = requested
        do {
            let source = requested.automatic ? "auto" : Self.onlineCode(requested.route.source)
            var target = Self.onlineCode(requested.route.target)
            let text = requested.text.trimmingCharacters(in: .whitespacesAndNewlines)
            var response = try await fetch(text, source, target)
            guard !Task.isCancelled, requested == request, activeRequest == requested else { return }
            if requested.automatic {
                let expectedTarget = Locale.Language(identifier: response.sourceCode).languageCode?.identifier == "ru" ? "en" : "ru"
                if expectedTarget != target {
                    target = expectedTarget
                    response = try await fetch(text, source, target)
                }
            }
            guard !Task.isCancelled, requested == request, activeRequest == requested else { return }
            detectedSource = requested.automatic ? Locale.Language(identifier: response.sourceCode) : nil
            detectedTarget = requested.automatic ? Locale.Language(identifier: target) : nil
            output = response.text
            failure = nil
            isWorking = false
        } catch {
            guard !Task.isCancelled, requested == request, activeRequest == requested else { return }
            output = ""
            failure = localized("Online translation failed. Check your internet connection and try again.")
            isWorking = false
        }
    }

    struct OnlineResult {
        let text: String
        let sourceCode: String
    }

    private static func onlineCode(_ language: Locale.Language) -> String {
        switch language.minimalIdentifier {
        case "zh-Hans": return "zh-CN"
        case "zh-Hant": return "zh-TW"
        default: return language.minimalIdentifier
        }
    }

    private static let onlineSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    static func fetchOnline(_ text: String, _ source: String, _ target: String) async throws -> OnlineResult {
        var parts = URLComponents()
        parts.queryItems = [URLQueryItem(name: "client", value: "gtx"), URLQueryItem(name: "sl", value: source),
                            URLQueryItem(name: "tl", value: target), URLQueryItem(name: "dt", value: "t"),
                            URLQueryItem(name: "q", value: text)]
        var request = URLRequest(url: URL(string: "https://translate.googleapis.com/translate_a/single")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        request.timeoutInterval = 20
        let (data, response) = try await onlineSession.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let root = try JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [[Any]], root.count > 2, let detected = root[2] as? String else {
            throw URLError(.cannotParseResponse)
        }
        let result = segments.compactMap { $0.first as? String }.joined()
        guard !result.isEmpty else { throw URLError(.cannotParseResponse) }
        return OnlineResult(text: result, sourceCode: detected)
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
        let identifier = language.minimalIdentifier
        guard let name = Locale(identifier: appLanguage).localizedString(forIdentifier: identifier) else {
            return identifier.uppercased()
        }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Short code for the header badge — "EN → RU" reads at a glance where a
    /// spelled-out name would not fit in the strip.
    static func code(_ language: Locale.Language) -> String {
        language.languageCode?.identifier.uppercased() ?? "?"
    }

}
