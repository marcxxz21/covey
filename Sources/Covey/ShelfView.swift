import SwiftUI

/// The row of held files in the open player, or the place to drop new ones.
struct ShelfView: View {
    @ObservedObject var shelf: FileShelf
    var isDropping: Bool

    var body: some View {
        if isDropping {
            HStack(spacing: 8) {
                Image(systemName: "tray.and.arrow.down").font(.system(size: 16, weight: .medium))
                Text("Drop to Hold").font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.85))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 12)
        } else {
            let files = shelf.files
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    if files.count > 1 { AllFilesTile(files: files, clear: shelf.removeAll) }
                    if shelf.arriving > 0 {
                        ProgressView().controlSize(.small).frame(width: 64, height: 66)
                            .accessibilityLabel("Receiving files")
                    }
                    ForEach(files) { file in
                        FileTile(file: file) { shelf.remove(file.id) }
                    }
                }
                .padding(.horizontal, 4)
            }
            .frame(height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 14)   // so a long row ends before the edge
            .padding(.bottom, 8)
        }
    }
}

private struct FileTile: View {
    var file: HeldFile
    var remove: () -> Void

    var body: some View {
        Tile(name: file.name, help: file.name, urls: [file.url].compactMap { $0 }, dragImages: [file.image],
             removeLabel: "Remove \(file.name)", remove: remove) {
            Image(nsImage: file.image).resizable().aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        }
    }
}

/// Drags everything at once.
private struct AllFilesTile: View {
    var files: [HeldFile]
    var clear: () -> Void

    var body: some View {
        Tile(name: "All \(files.count)", help: "Drag all \(files.count) files", urls: files.compactMap(\.url),
             dragImages: files.map(\.image), removeLabel: "Remove all files", remove: clear) {
            Image(systemName: "square.stack").font(.system(size: 26, weight: .light)).foregroundStyle(.white.opacity(0.85))
        }
    }
}

private struct Tile<Icon: View>: View {
    var name: String
    var help: String
    var urls: [URL]
    var dragImages: [NSImage]
    var removeLabel: String
    var remove: () -> Void
    @ViewBuilder var icon: Icon
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 4) {
            icon.frame(width: 40, height: 40)
            Text(name).font(.system(size: 10)).foregroundStyle(.white.opacity(0.65))
                .lineLimit(1).truncationMode(.middle).frame(width: 58)
        }
        .frame(width: 64, height: 66)
        .background(.white.opacity(hovering ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay { DragSource(urls: urls, images: dragImages) }
        .overlay(alignment: .topTrailing) {
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                    .symbolRenderingMode(.palette).foregroundStyle(.white, Color(white: 0.35))
                    .frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
        }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(help)
        .accessibilityAction(named: removeLabel, remove)
    }
}

/// Lets files be dragged out, always as a copy, so the original stays put. A double-click opens them.
private struct DragSource: NSViewRepresentable {
    var urls: [URL]
    var images: [NSImage]

    func makeNSView(context: Context) -> DragSourceView { DragSourceView() }
    func updateNSView(_ view: DragSourceView, context: Context) {
        view.urls = urls
        view.images = images
    }
}

final class DragSourceView: NSView, NSDraggingSource {
    var urls: [URL] = []
    var images: [NSImage] = []
    private var isDragging = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        isDragging = false
        if event.clickCount == 2 { urls.forEach { NSWorkspace.shared.open($0) } }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isDragging, !urls.isEmpty else { return }
        isDragging = true
        beginDraggingSession(with: dragItems(), event: event, source: self)
    }

    func dragItems() -> [NSDraggingItem] {
        zip(urls, images).enumerated().map { index, file in
            let item = NSDraggingItem(pasteboardWriter: file.0 as NSURL)
            let size = file.1.size
            let scale = 40 / max(size.width, size.height, 1)
            let shown = CGSize(width: size.width * scale, height: size.height * scale)
            let offset = CGFloat(min(index, 3)) * 4
            item.setDraggingFrame(NSRect(x: bounds.midX - shown.width / 2 + offset, y: bounds.midY - shown.height / 2 - offset,
                                         width: shown.width, height: shown.height), contents: file.1)
            return item
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
}
