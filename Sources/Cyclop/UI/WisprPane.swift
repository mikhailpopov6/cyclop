import AppKit
import SwiftUI

/// Recent Wispr dictations are fetched only while this pane is opened.
struct WisprPane: View {
    @ObservedObject var privacy: PrivacyMode
    @StateObject private var store = WisprDictationStore()

    var body: some View {
        VStack(spacing: 0) {
            if store.unavailable {
                Text(localized("Couldn't read Wispr Flow history."))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.items.isEmpty {
                Text(localized("No dictations yet."))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 3) {
                        ForEach(store.items) { item in
                            WisprRow(item: item, privacy: privacy)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            HStack {
                Spacer()
                PrivacySwitch(privacy: privacy, section: .clipboard)
                Button(localized("Refresh")) { store.reload() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.top, 2)
        }
        .padding(.top, 2)
        .onAppear { store.reload() }
    }
}

private struct WisprRow: View {
    let item: WisprDictation
    @ObservedObject var privacy: PrivacyMode
    @State private var hovering = false
    @State private var copied = false

    private var key: String { "wispr.\(item.id)" }
    private var hidden: Bool { privacy.hides(.clipboard, key) }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: copied ? "checkmark" : "waveform")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(copied ? Color.green : Theme.tertiary)
                .frame(width: 14)
            SpoilerText(text: item.text.replacingOccurrences(of: "\n", with: " "),
                        hidden: hidden,
                        seed: UInt64(bitPattern: Int64(item.id.hashValue)))
            Spacer(minLength: 6)
            if hovering && privacy.covers(.clipboard) {
                RevealEye(hidden: hidden) { privacy.toggle(key) }
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(hovering ? Theme.surfaceHover : Theme.surface))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(item.text, forType: .string)
            flash($copied)
        }
    }
}
