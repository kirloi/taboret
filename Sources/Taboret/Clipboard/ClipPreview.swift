import SwiftUI
import TaboretKit

/// One clip as large as the drawer allows. Drawn inside it, because another window
/// would close the menu bar panel.
struct ClipPreview: View {
    let clip: Clip
    let close: () -> Void
    let copy: () -> Void
    @State private var picture: (image: NSImage, size: CGSize)?

    var body: some View {
        VStack(spacing: 8) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if clip.kind == .image { Button("Make a Palette") { ClipStore.shared.addPalette(from: clip) } }
                Button("Copy", action: copy)
                Button("Close", action: close)
            }
            .buttonStyle(TileButton())
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .background(Brand.card)
        .task(id: clip.id) { picture = clip.kind == .image ? ClipStore.shared.preview(clip) : nil }
    }

    @ViewBuilder private var content: some View {
        if clip.kind == .image {
            if let picture {
                Image(nsImage: picture.image).resizable().scaledToFit()
                    .frame(maxWidth: picture.size.width, maxHeight: picture.size.height)
                    .clipShape(.rect(cornerRadius: 6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Brand.tile, in: .rect(cornerRadius: 10))
            } else {
                ContentUnavailableView("The image can’t be read", systemImage: "photo")
            }
        } else {
            ScrollView {
                // A megabyte of text in one view would stall the drawer.
                Text(clip.text.prefix(20_000)).font(.callout).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }
            .background(Brand.tile, in: .rect(cornerRadius: 10))
        }
    }

    private var detail: String {
        let size = picture.map { "\(Int($0.size.width)) × \(Int($0.size.height)) px" }
        return [size, clip.app].compactMap { $0 }.joined(separator: " · ")
    }
}
