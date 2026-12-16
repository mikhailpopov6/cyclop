import SwiftUI

struct ScreenshotsPane: View {
    @ObservedObject var gallery: ScreenshotGallery
    let watcher: ScreenshotFolderWatcher
    @State private var hasAccess = false

    var body: some View {
        VStack(spacing: 8) {
            if !hasAccess {
                VStack(spacing: 8) {
                    Image(systemName: "camera.viewfinder")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.tertiary)
                    Text(localized("Choose the folder where macOS saves screenshots."))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                    Button(localized("Choose Folder")) {
                        watcher.requestAccess { granted in
                            hasAccess = granted
                            if granted { gallery.refresh(folder: selectedFolder) }
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = gallery.error {
                VStack(spacing: 8) {
                    Text(error).font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    Button(localized("Choose Folder")) {
                        watcher.requestAccess { granted in
                            hasAccess = granted || watcher.isEnabled
                            if granted { gallery.refresh(folder: selectedFolder) }
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if gallery.items.isEmpty {
                VStack(spacing: 8) {
                    Text(localized("No screenshots found in this folder."))
                        .font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    Button(localized("Choose Folder")) {
                        watcher.requestAccess { granted in
                            hasAccess = granted || watcher.isEnabled
                            if granted { gallery.refresh(folder: selectedFolder) }
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(gallery.items) { item in
                            VStack(spacing: 5) {
                                Image(nsImage: item.icon).resizable().aspectRatio(contentMode: .fit)
                                    .frame(width: 90, height: 65)
                                    .overlay(alignment: .bottomTrailing) {
                                        if item.isVideo {
                                            Image(systemName: "play.circle.fill")
                                                .foregroundStyle(.white)
                                                .shadow(radius: 3)
                                                .padding(3)
                                        }
                                    }
                                Text(item.url.lastPathComponent).font(.system(size: 9))
                                    .lineLimit(2).foregroundStyle(Theme.secondary)
                                    .frame(height: 24, alignment: .top)
                            }
                            .padding(6).frame(width: 102, height: 108)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface))
                            .overlay(ShelfDragSource(
                                urls: { [item.url] },
                                onClick: { _ in gallery.copy(item.url) },
                                onDoubleClick: { NSWorkspace.shared.open(item.url) }
                            ))
                            .contextMenu {
                                Button("Copy") { gallery.copy(item.url) }
                                Button("Open") { NSWorkspace.shared.open(item.url) }
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                            }
                        }
                    }.padding(.vertical, 4)
                }
                HStack {
                    Text(localized("Click to copy · Drag to another app"))
                        .font(.system(size: 9)).foregroundStyle(Theme.tertiary)
                    Spacer()
                    Button(localized("Choose Folder")) {
                        watcher.requestAccess { granted in
                            hasAccess = granted || watcher.isEnabled
                            if granted { gallery.refresh(folder: selectedFolder) }
                        }
                    }.buttonStyle(.plain).font(.system(size: 9)).foregroundStyle(Theme.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            hasAccess = watcher.isEnabled && watcher.folderPath != nil
            if hasAccess { gallery.refresh(folder: selectedFolder) }
        }
    }

    private var selectedFolder: URL? {
        watcher.folderPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }
}
