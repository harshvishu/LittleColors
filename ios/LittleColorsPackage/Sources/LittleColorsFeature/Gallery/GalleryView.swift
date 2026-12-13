import SwiftUI
import ImageIO
import UIKit

@MainActor
struct GalleryView: View {
    let store: GalleryStore
    let dark: Bool
    @Binding var autoSave: Bool
    let onExport: (GalleryItem, Bool) -> Void
    let onError: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var items: [GalleryItem] = []
    @State private var filter: GalleryFilter = .all
    @State private var selected: GalleryItem?
    @State private var pendingDelete: GalleryItem?
    @State private var loading = true
    @State private var deleting = false
    @State private var loadError: String?
    @State private var revision = UUID()
    @State private var cache = GalleryThumbnailCache()

    private var ink: Color { dark ? Color(red: 0.94, green: 0.92, blue: 0.97) : Color(red: 0.19, green: 0.16, blue: 0.25) }
    private var paper: Color { dark ? Color(red: 0.15, green: 0.13, blue: 0.21) : Color(red: 1, green: 0.99, blue: 0.97) }
    private var background: Color { dark ? Color(red: 0.11, green: 0.09, blue: 0.15) : Color(red: 0.96, green: 0.93, blue: 0.98) }
    private var visibleItems: [GalleryItem] { items.filter(filter.accepts) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Little moments, kept here")
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                    Text("Private keepsakes on this device. Share or save a PNG only when you choose.")
                        .font(.subheadline)
                    Toggle("Auto-save keepsakes", isOn: $autoSave)
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .padding().background(paper, in: RoundedRectangle(cornerRadius: 20))
                        .accessibilityHint("Saves finished pictures, learning reveals, and Freehand drawings privately.")
                        .accessibilityIdentifier("gallery.autoSave")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                        ForEach(GalleryFilter.allCases) { choice in
                            Button { filter = choice } label: {
                                Text(choice.label)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(filter == choice ? Color.purple.opacity(dark ? 0.5 : 0.18) : paper,
                                                in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(filter == choice ? [.isSelected] : [])
                            .accessibilityIdentifier("gallery.filter.\(choice.rawValue)")
                        }
                    }
                    if loading && items.isEmpty {
                        ProgressView("Opening Gallery…").frame(maxWidth: .infinity).padding(24)
                    } else if let loadError {
                        ContentUnavailableView {
                            Label("Gallery unavailable", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(loadError)
                        } actions: {
                            Button("Try again") { Task { await reload() } }.frame(minHeight: 44)
                        }
                    } else if visibleItems.isEmpty {
                        ContentUnavailableView(
                            filter == .all ? "No keepsakes yet" : "No \(filter.label.lowercased()) keepsakes",
                            systemImage: "photo.on.rectangle.angled",
                            description: Text("Use the snapshot button while playing, or leave Auto-save on."))
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 14)], spacing: 14) {
                            ForEach(visibleItems) { item in
                                Button { selected = item } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        GalleryImage(store: store, item: item, revision: revision,
                                                     maximum: 360, cache: cache, onError: onError)
                                            .aspectRatio(1080.0 / 960, contentMode: .fit)
                                            .clipShape(RoundedRectangle(cornerRadius: 14))
                                        Text(item.title).font(.system(.headline, design: .rounded))
                                            .lineLimit(2).multilineTextAlignment(.leading)
                                        Text(item.modeLabel).font(.caption).lineLimit(2)
                                        Text(item.updatedAt, style: .date).font(.caption2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10).background(paper, in: RoundedRectangle(cornerRadius: 22))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(item.title), \(item.modeLabel), \(item.timestampLabel)")
                                .accessibilityHint("Opens keepsake details")
                                .accessibilityIdentifier("gallery.item.\(item.id.uuidString.lowercased())")
                            }
                        }
                    }
                }.padding(20)
            }
            .background(background)
            .foregroundStyle(ink)
            .navigationTitle("Gallery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.frame(minHeight: 44)
                        .accessibilityIdentifier("gallery.done")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await reload() } } label: {
                        Label("Refresh Gallery", systemImage: "arrow.clockwise").frame(minHeight: 44)
                    }.disabled(loading).accessibilityIdentifier("gallery.refresh")
                }
            }
            .navigationDestination(item: $selected) { original in
                detail(items.first(where: { $0.id == original.id }) ?? original)
            }
        }
        .tint(dark ? Color(red: 0.77, green: 0.67, blue: 1) : .purple)
        .preferredColorScheme(dark ? .dark : .light)
        .task { await reload() }
        .onReceive(NotificationCenter.default.publisher(for: .galleryStoreDidChange)) { _ in
            Task { await reload() }
        }
        .alert("Delete keepsake?", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { item in
            Button("Cancel", role: .cancel) { pendingDelete = nil }
                .accessibilityIdentifier("gallery.delete.cancel")
            Button("Delete", role: .destructive) {
                pendingDelete = nil
                Task { await delete(item) }
            }.accessibilityIdentifier("gallery.delete.confirm")
        } message: { _ in
            Text("This removes the private copy from this device. Exported copies are not affected.")
        }
    }

    private func detail(_ item: GalleryItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GalleryImage(store: store, item: item, revision: revision, maximum: 1080,
                             cache: cache, onError: onError)
                    .aspectRatio(1080.0 / 960, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                Text(item.title).font(.system(.title, design: .rounded, weight: .heavy))
                Text(item.modeLabel).font(.headline)
                Text(item.timestampLabel).font(.subheadline)
                Text(item.autoSaved ? "Auto-saved privately" : "Snapshot saved privately")
                    .font(.caption)
                ViewThatFits(in: .horizontal) {
                    HStack { exportButtons(item) }
                    VStack { exportButtons(item) }
                }
                Button(role: .destructive) { pendingDelete = item } label: {
                    Label("Delete keepsake", systemImage: "trash")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.bordered).disabled(deleting).accessibilityIdentifier("gallery.delete")
            }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
        }
        .background(background).foregroundStyle(ink)
        .navigationTitle("Keepsake").navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func exportButtons(_ item: GalleryItem) -> some View {
        Button { onExport(item, true) } label: {
            Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.borderedProminent).accessibilityIdentifier("gallery.share")
        Button { onExport(item, false) } label: {
            Label("Save to Files", systemImage: "folder").frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.bordered).accessibilityIdentifier("gallery.files")
    }

    private func reload() async {
        loading = true
        defer { loading = false }
        do {
            let fresh = try await store.list()
            items = fresh
            loadError = nil
            cache.clear()
            revision = UUID()
            if let selected, !fresh.contains(where: { $0.id == selected.id }) { self.selected = nil }
        } catch {
            loadError = error.localizedDescription
            onError(error.localizedDescription)
        }
    }

    private func delete(_ item: GalleryItem) async {
        deleting = true
        defer { deleting = false }
        do {
            try await store.delete(item.id)
            selected = nil
            await reload()
        } catch {
            onError(error.localizedDescription)
        }
    }
}

@MainActor
private final class GalleryThumbnailCache {
    private let images = NSCache<NSString, UIImage>()

    init() {
        images.countLimit = 48
        images.totalCostLimit = 12 * 1024 * 1024
    }

    func image(_ key: String) -> UIImage? { images.object(forKey: key as NSString) }
    func insert(_ image: UIImage, key: String) {
        images.setObject(image, forKey: key as NSString,
                         cost: (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0))
    }
    func clear() { images.removeAllObjects() }
}

@MainActor
private struct GalleryImage: View {
    let store: GalleryStore
    let item: GalleryItem
    let revision: UUID
    let maximum: Int
    let cache: GalleryThumbnailCache
    let onError: (String) -> Void
    @State private var image: UIImage?
    @State private var failed = false
    private var key: String { "\(item.id)-\(revision)-\(maximum)" }

    var body: some View {
        ZStack {
            Color.secondary.opacity(0.08)
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else if failed {
                Label("Image unavailable", systemImage: "exclamationmark.triangle")
                    .font(.caption).padding()
            } else {
                ProgressView()
            }
        }
        .accessibilityHidden(true)
        .onDisappear { image = nil }
        .task(id: key) {
            image = nil
            failed = false
            if let cached = cache.image(key) {
                image = cached
                return
            }
            do {
                let png = try await store.imageData(item.id)
                let maximum = maximum
                let decoded = try await Task.detached(priority: .utility) {
                    guard let source = CGImageSourceCreateWithData(png as CFData, nil),
                          let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceThumbnailMaxPixelSize: maximum,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceShouldCacheImmediately: true
                          ] as CFDictionary) else { throw GalleryError.invalidImage }
                    return thumbnail
                }.value
                try Task.checkCancellation()
                let result = UIImage(cgImage: decoded)
                cache.insert(result, key: key)
                image = result
            } catch is CancellationError {
                return
            } catch {
                failed = true
                onError(error.localizedDescription)
            }
        }
    }
}
