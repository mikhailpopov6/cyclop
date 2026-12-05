import Foundation
import Testing
import Translation
@testable import Cyclop

@MainActor
struct TranslatorTests {
    @Test func missingPackShowsActionAndRetryCanProceed() async {
        let translator = Translator()
        translator.input = "hello"
        let first = translator.request
        let missing = await translator.prepare(first) { _ in .supported }
        #expect(missing == nil)
        #expect(translator.needsDownload)
        #expect(translator.failure != nil)
        #expect(!translator.isWorking)

        translator.retry()
        #expect(translator.request != first)
        let ready = await translator.prepare(translator.request) { _ in .installed }
        #expect(ready == Translator.Route(source: Translator.english, target: Translator.russian))
        #expect(translator.failure == nil)
        #expect(!translator.needsDownload)
    }

    @Test func stalePreflightDoesNotOverwriteNewInput() async {
        let translator = Translator()
        translator.input = "hello"
        let old = translator.request
        let result = await translator.prepare(old) { _ in
            translator.input = "привет"
            return .supported
        }
        #expect(result == nil)
        #expect(translator.failure == nil)
        #expect(!translator.needsDownload)
        #expect(translator.isWorking)
        #expect(translator.route.source == Translator.russian)
    }

    @Test func unsupportedPairShowsErrorWithoutDownloadAction() async {
        let translator = Translator()
        translator.input = "hello"
        let route = await translator.prepare(translator.request) { _ in .unsupported }
        #expect(route == nil)
        #expect(translator.failure != nil)
        #expect(!translator.needsDownload)
    }
}
