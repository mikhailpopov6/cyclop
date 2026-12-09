import SwiftUI
import Translation

/// Text and language controls use the same layout as the currency converter.
struct TranslatePane: View {
    @ObservedObject var translator: Translator
    @Binding var wantsKeyboard: Bool

    private enum Field { case source, search }
    private enum PickerSide { case source, target }

    @FocusState private var focused: Field?
    @State private var picking: PickerSide?
    @State private var query = ""
    @State private var paneSize: CGSize = .zero
    @State private var languages: [Locale.Language] = [
        "ar", "de", "en", "es", "fr", "hi", "id", "it", "ja", "ko",
        "nl", "pl", "pt", "ru", "th", "tr", "uk", "vi", "zh-Hans", "zh-Hant"
    ].map { Locale.Language(identifier: $0) }

    private let ladder: [CGFloat] = [27, 20, 15, 11]

    var body: some View {
        Group {
            if let picking {
                picker(for: picking)
            } else {
                translatorColumns(fontSize(in: paneSize))
            }
        }
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { paneSize = proxy.size }
                    .onChange(of: proxy.size) { _, new in paneSize = new }
            }
        )
        .padding(.top, 2)
        .task(id: translator.request) { await schedule() }
        .task {
            let available = await Self.supportedLanguages()
            if !available.isEmpty {
                languages = available.sorted { Translator.name($0).localizedStandardCompare(Translator.name($1)) == .orderedAscending }
            }
        }
        .onAppear { if wantsKeyboard { focused = .source } }
        .onChange(of: wantsKeyboard) { _, wants in
            focused = wants ? (picking == nil ? .source : .search) : nil
        }
    }

    private var menuLanguages: [Locale.Language] {
        var seen = Set<String>()
        return (languages + [translator.displayedSource, translator.displayedTarget])
            .filter { seen.insert($0.minimalIdentifier).inserted }
            .sorted { Translator.name($0).localizedStandardCompare(Translator.name($1)) == .orderedAscending }
    }

    nonisolated private static func supportedLanguages() async -> [Locale.Language] {
        await LanguageAvailability().supportedLanguages
    }

    private func translatorColumns(_ font: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                languageButton(translator.displayedSource, side: .source)
                ZStack(alignment: .topTrailing) {
                    TextEditor(text: $translator.input)
                        .textEditorStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .scrollIndicators(.hidden)
                        .font(.system(size: font))
                        .foregroundStyle(.white)
                        .tint(Theme.secondary)
                        .focused($focused, equals: .source)
                        .padding(.leading, -5)
                        .padding(.trailing, translator.input.isEmpty ? 0 : 20)
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .onKeyPress(.escape) {
                            translator.reset()
                            return .handled
                        }
                    if !translator.input.isEmpty {
                        Button { translator.reset() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.secondary)
                        }
                        .buttonStyle(.plain)
                        .pointerStyle(.default)
                        .padding(9)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surface))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Button { translator.swapLanguages() } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Theme.surface))
            }
            .buttonStyle(.plain)
            .pointerStyle(.default)
            .padding(.top, 28)
            .help(localized("Swap languages"))
            .accessibilityLabel(localized("Swap languages"))

            VStack(alignment: .leading, spacing: 6) {
                languageButton(translator.displayedTarget, side: .target)
                ZStack(alignment: .topTrailing) {
                    outcome(font)
                        .padding(.trailing, translator.output.isEmpty ? 0 : 20)
                        .padding(10)
                        .padding(.bottom, 14)
                        .overlay(alignment: .bottomTrailing) {
                            Text(localized("Google Translate · online"))
                                .font(.system(size: 9))
                                .foregroundStyle(Theme.tertiary)
                                .padding(8)
                        }
                    if !translator.output.isEmpty {
                        CopyButton { translator.copyOutput() }
                            .padding(9)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surface))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func languageButton(_ language: Locale.Language, side: PickerSide) -> some View {
        Button {
            query = ""
            picking = side
            if wantsKeyboard { focused = .search }
        } label: {
            HStack(spacing: 6) {
                Text(side == .source && translator.automaticallyDetectsLanguage
                     ? localized("Auto").uppercased() : Translator.code(language))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                Text(Translator.name(language))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.tertiary)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.surface))
        }
        .buttonStyle(.plain)
        .pointerStyle(.default)
    }

    private func picker(for side: PickerSide) -> some View {
        let selected = side == .source ? translator.displayedSource : translator.displayedTarget
        let matches = menuLanguages.filter {
            query.isEmpty || Translator.name($0).localizedCaseInsensitiveContains(query)
                || $0.minimalIdentifier.localizedCaseInsensitiveContains(query)
        }
        let showAuto = side == .source && (query.isEmpty || localized("Detect language automatically").localizedCaseInsensitiveContains(query))

        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.tertiary)
                TextField(localized("Search language"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.white)
                    .tint(Theme.secondary)
                    .focused($focused, equals: .search)
                    .onKeyPress(.escape) {
                        if query.isEmpty { closePicker() } else { query = "" }
                        return .handled
                    }
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                    }
                    .buttonStyle(.plain)
                    .pointerStyle(.default)
                }
                Button(localized("Done")) { closePicker() }
                    .buttonStyle(.plain)
                    .pointerStyle(.default)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.surface))

            if matches.isEmpty && !showAuto {
                Text(localized("No languages match"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 8)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if showAuto {
                            pickerRow(code: localized("Auto").uppercased(), name: localized("Detect language automatically"), selected: translator.automaticallyDetectsLanguage) {
                                translator.useAutomaticLanguage()
                                closePicker()
                            }
                        }
                        ForEach(matches, id: \.minimalIdentifier) { language in
                            pickerRow(code: Translator.code(language), name: Translator.name(language), selected: language == selected && (side != .source || !translator.automaticallyDetectsLanguage)) {
                                if side == .source { translator.selectSource(language) } else { translator.selectTarget(language) }
                                closePicker()
                            }
                        }
                    }
                }
            }
        }
        .onAppear { if wantsKeyboard { focused = .search } }
    }

    private func pickerRow(code: String, name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(code)
                    .font(.system(size: 11, weight: .semibold).monospaced())
                    .foregroundStyle(.white)
                    .frame(width: 44, alignment: .leading)
                Text(name)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(selected ? Theme.surfaceHover : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func closePicker() {
        picking = nil
        query = ""
        if wantsKeyboard { focused = .source }
    }

    @ViewBuilder
    private func outcome(_ font: CGFloat) -> some View {
        if let failure = translator.failure {
            VStack(alignment: .leading, spacing: 6) {
                Text(failure)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Retry") { translator.retry() }
                    .buttonStyle(.plain)
                    .pointerStyle(.default)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if !translator.output.isEmpty {
            ScrollView(showsIndicators: false) {
                Text(translator.output)
                    .font(.system(size: font))
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if translator.isWorking {
            Text(localized("Translating…"))
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            Color.clear
        }
    }

    private func fontSize(in size: CGSize) -> CGFloat {
        let count = CGFloat(max(translator.trimmed.count, translator.output.count))
        guard count > 0, size.width > 0, size.height > 0 else { return ladder[0] }
        let width = max(40, (size.width - 44) / 2 - 20)
        let height = max(40, size.height - 54)
        let usable = width * height * 0.95
        return ladder.first { count <= usable / (0.76 * $0 * $0) } ?? ladder[ladder.count - 1]
    }

    private func schedule() async {
        let requested = translator.request
        guard !translator.trimmed.isEmpty else {
            translator.clear()
            return
        }
        try? await Task.sleep(for: .milliseconds(320))
        guard !Task.isCancelled else { return }
        await translator.translate(requested)
    }
}
