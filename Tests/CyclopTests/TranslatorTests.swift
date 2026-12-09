import Foundation
import Testing
@testable import Cyclop

@MainActor
struct TranslatorTests {
    @Test func automaticDetectionAndManualOverride() {
        let translator = Translator()
        translator.input = "привет"
        #expect(translator.route == Translator.Route(source: Translator.russian, target: Translator.english))
        translator.input = "Bonjour tout le monde"
        #expect(translator.route == Translator.Route(source: Locale.Language(identifier: "fr"), target: Translator.russian))
        translator.input = "привіт, як справи"
        #expect(translator.route == Translator.Route(source: Locale.Language(identifier: "uk"), target: Translator.russian))
        translator.selectTarget(Translator.english)
        translator.input = "bonjour"
        #expect(translator.route == Translator.Route(source: Locale.Language(identifier: "uk"), target: Translator.english))
        #expect(!translator.automaticallyDetectsLanguage)
        translator.useAutomaticLanguage()
        #expect(translator.route == Translator.Route(source: Locale.Language(identifier: "fr"), target: Translator.russian))
    }

    @Test func onlineDetectionCorrectsDirection() async {
        let translator = Translator()
        translator.input = "hello"
        let requested = translator.request
        var targets: [String] = []
        await translator.translate(requested) { _, source, target in
            #expect(source == "auto")
            targets.append(target)
            return .init(text: target == "en" ? "Hello" : "привет", sourceCode: "ru")
        }
        #expect(targets == ["ru", "en"])
        #expect(translator.output == "Hello")
        #expect(translator.displayedSource == Translator.russian)
        #expect(translator.displayedTarget == Translator.english)
        #expect(!translator.isWorking)
    }

    @Test func staleResponseCannotOverwriteNewInput() async {
        let translator = Translator()
        translator.input = "hello"
        let old = translator.request
        await translator.translate(old) { _, _, _ in
            translator.input = "bonjour"
            return .init(text: "устарело", sourceCode: "en")
        }
        #expect(translator.output.isEmpty)
        #expect(translator.failure == nil)
        #expect(translator.isWorking)
    }

    @Test func manualDirectionAndSwap() async {
        let translator = Translator()
        translator.input = "bonjour"
        translator.selectTarget(Translator.english)
        await translator.translate(translator.request) { _, source, target in
            #expect(source == "fr")
            #expect(target == "en")
            return .init(text: "hello", sourceCode: "fr")
        }
        translator.swapLanguages()
        #expect(translator.route == Translator.Route(source: Translator.english, target: Locale.Language(identifier: "fr")))
        #expect(translator.input == "hello")
        #expect(!translator.automaticallyDetectsLanguage)
    }

    @Test func failedRequestCanRetry() async {
        let translator = Translator()
        translator.input = "hello"
        let old = translator.request
        await translator.translate(old) { _, _, _ in throw URLError(.notConnectedToInternet) }
        #expect(translator.failure != nil)
        #expect(!translator.isWorking)
        translator.retry()
        #expect(translator.request != old)
        await translator.translate(translator.request) { _, _, _ in .init(text: "привет", sourceCode: "en") }
        #expect(translator.output == "привет")
        #expect(translator.failure == nil)
    }

    @Test func liveGoogleTranslationWhenRequested() async throws {
        guard ProcessInfo.processInfo.environment["CYCLOP_LIVE_TRANSLATION_TEST"] == "1" else { return }
        let english = try await Translator.fetchOnline("привет", "auto", "en")
        #expect(english.sourceCode == "ru")
        #expect(!english.text.isEmpty)
        let russian = try await Translator.fetchOnline("Hello, how are you?", "auto", "ru")
        #expect(russian.sourceCode == "en")
        #expect(russian.text.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) })
        let translator = Translator()
        translator.input = "привет"
        await translator.translate(translator.request)
        #expect(!translator.output.isEmpty)
        #expect(translator.displayedSource == Translator.russian)
        #expect(translator.displayedTarget == Translator.english)
        translator.input = "Hello, how are you?"
        await translator.translate(translator.request)
        #expect(translator.output.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) })
        #expect(translator.displayedSource == Translator.english)
        #expect(translator.displayedTarget == Translator.russian)
    }
}
