import SwiftUI

struct SelectPhotosView: View {
    @Environment(PhotoSession.self) private var session
    let onContinue: () -> Void

    @State private var limitHits = 0
    private let columns = [GridItem(.adaptive(minimum: 105), spacing: 4)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(session.photos) { photo in
                    let order = session.selectionIndex(of: photo.id)
                    PhotoCell(photo: photo, order: order)
                        .onTapGesture { toggle(photo) }
                        .contextMenu {
                            Button(order == nil ? "Select" : "Deselect") { toggle(photo) }
                        } preview: {
                            Image(uiImage: photo.thumbnail)
                                .resizable()
                                .scaledToFit()
                        }
                }
            }
            .padding(4)
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .navigationTitle("Choose up to \(PhotoSession.maxSelection)")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.warning, trigger: limitHits)
        .sensoryFeedback(.selection, trigger: session.selectedIDs)
    }

    private func toggle(_ photo: CapturedPhoto) {
        if !session.toggleSelection(photo.id) {
            limitHits += 1
        }
    }

    private var bottomBar: some View {
        let count = session.selectedIDs.count
        let atLimit = count == PhotoSession.maxSelection
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(count) of \(PhotoSession.maxSelection) selected")
                    .font(.headline)
                    .foregroundStyle(atLimit ? .orange : .primary)
                Text("Tap to select. Press and hold to preview.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Continue", action: onContinue)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(count == 0)
        }
        .padding()
        .background(.bar)
    }
}

private struct PhotoCell: View {
    let photo: CapturedPhoto
    let order: Int?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(uiImage: photo.thumbnail)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .overlay {
                if order != nil {
                    Rectangle().stroke(Color.accentColor, lineWidth: 4)
                }
            }
            .overlay(alignment: .topTrailing) {
                ZStack {
                    if let order {
                        Circle().fill(Color.accentColor)
                        Text("\(order + 1)").font(.caption.bold()).foregroundStyle(.white)
                    } else {
                        Circle().fill(.black.opacity(0.25))
                        Circle().stroke(.white, lineWidth: 2)
                    }
                }
                .frame(width: 26, height: 26)
                .padding(6)
            }
            .contentShape(Rectangle())
            .accessibilityAddTraits(order != nil ? .isSelected : [])
    }
}
