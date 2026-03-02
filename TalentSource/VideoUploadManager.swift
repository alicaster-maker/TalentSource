// VideoUploadManager.swift
// TalentSource — Local video picker + compression for talent profiles
// Tüm talentlar ücretsiz fotoğraf ve video yükleyebilir.

import SwiftUI
import PhotosUI
import AVFoundation
import AVKit
import Combine

// MARK: - Upload State

enum UploadState {
    case idle
    case picking
    case compressing(progress: Double)
    case uploading(progress: Double)
    case done(url: String)
    case failed(message: String)

    var isLoading: Bool {
        switch self {
        case .compressing: return true
        case .uploading: return true
        default: return false
        }
    }
}

// MARK: - Compression Preset

enum VideoQuality: String, CaseIterable, Identifiable {
    case low    = "Low (5 MB)"
    case medium = "Medium (15 MB)"
    case high   = "High (30 MB)"

    var id: String { rawValue }

    /// AVAssetExportPreset string
    var preset: String {
        switch self {
        case .low:    return AVAssetExportPresetMediumQuality      // ~360p
        case .medium: return AVAssetExportPresetHighestQuality     // ~720p
        case .high:   return AVAssetExportPresetPassthrough        // original
        }
    }

    var icon: String {
        switch self { case .low: return "bolt.fill"; case .medium: return "bolt.badge.a.fill"; case .high: return "4k.tv.fill" }
    }
}

// MARK: - VideoUploadManager

@MainActor
final class VideoUploadManager: ObservableObject {
    @Published var state: UploadState = .idle
    @Published var quality: VideoQuality = .medium
    @Published var selectedItem: PhotosPickerItem?
    @Published var previewURL: URL?
    @Published var completedURL: String?

    init() {}

    // MARK: - Pick & Compress

    func processSelection(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        state = .compressing(progress: 0.1)

        do {
            // Load raw video data from picker
            guard let videoData = try await item.loadTransferable(type: Data.self) else {
                state = .failed(message: "Could not load video.")
                return
            }

            // Write to temp file
            let tempIn = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + ".mov")
            try videoData.write(to: tempIn)

            state = .compressing(progress: 0.3)

            // Compress
            let compressedURL = try await compressVideo(at: tempIn, quality: quality)

            state = .compressing(progress: 0.9)
            previewURL = compressedURL

            // In production: upload to Firebase Storage here
            // For now: use local file URL as the "uploaded" URL
            let simulatedRemoteURL = compressedURL.absoluteString
            state = .done(url: simulatedRemoteURL)
            completedURL = simulatedRemoteURL

            // Clean up original
            try? FileManager.default.removeItem(at: tempIn)

        } catch {
            state = .failed(message: error.localizedDescription)
        }
    }

    // MARK: - Compression Core

    private func compressVideo(at inputURL: URL, quality: VideoQuality) async throws -> URL {
        let asset = AVURLAsset(url: inputURL)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".mp4")

        guard let exportSession = AVAssetExportSession(asset: asset, presetName: quality.preset) else {
            throw NSError(domain: "VideoUpload", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Cannot create export session"])
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true

        // Progress tracking
        let progressTask = Task {
            while !Task.isCancelled {
                let p = Double(exportSession.progress)
                await MainActor.run { self.state = .compressing(progress: 0.3 + p * 0.6) }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }

        await exportSession.export()
        progressTask.cancel()

        guard exportSession.status == .completed else {
            throw exportSession.error ?? NSError(domain: "VideoUpload", code: -2,
                userInfo: [NSLocalizedDescriptionKey: "Export failed"])
        }

        return outputURL
    }

    func reset() {
        state = .idle
        selectedItem = nil
        previewURL = nil
        completedURL = nil
    }
}

// MARK: - Photo Upload Manager

@MainActor
final class PhotoUploadManager: ObservableObject {
    @Published var state: UploadState = .idle
    @Published var selectedItem: PhotosPickerItem?
    @Published var previewImage: UIImage?
    @Published var completedURL: String?

    init() {}

    func processSelection(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        state = .uploading(progress: 0.2)

        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let uiImage = UIImage(data: data) else {
                state = .failed(message: "Could not load photo.")
                return
            }

            state = .uploading(progress: 0.5)

            // Compress image — max 1200px wide, 80% JPEG
            let compressed = resizeAndCompress(uiImage, maxWidth: 1200, quality: 0.8)
            previewImage = UIImage(data: compressed) ?? uiImage

            state = .uploading(progress: 0.8)

            // In production: upload compressed data to Firebase Storage
            // For now: store locally and return a placeholder URL
            let fileName = UUID().uuidString + ".jpg"
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try compressed.write(to: tempURL)

            let urlStr = tempURL.absoluteString
            state = .done(url: urlStr)
            completedURL = urlStr

        } catch {
            state = .failed(message: error.localizedDescription)
        }
    }

    private func resizeAndCompress(_ image: UIImage, maxWidth: CGFloat, quality: CGFloat) -> Data {
        let scale = min(maxWidth / image.size.width, 1.0)
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)

        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }

        return resized.jpegData(compressionQuality: quality) ?? Data()
    }

    func reset() {
        state = .idle
        selectedItem = nil
        previewImage = nil
        completedURL = nil
    }
}

// MARK: - Video Picker Button (reusable component)

struct VideoPickerButton: View {
    let label: String
    let icon: String
    @Binding var videoURL: String?
    @State private var showPicker = false
    @State private var showPlayer = false
    @StateObject private var vm = VideoUploadManager()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).foregroundColor(TSTheme.accent).frame(width: 20)

                if let url = videoURL, !url.isEmpty {
                    Button { showPlayer = true } label: {
                        HStack(spacing: 6) {
                            Text(label).foregroundColor(TSTheme.textPrimary)
                            Spacer()
                            Image(systemName: "play.circle.fill").foregroundColor(TSTheme.accent)
                            Text(lz("view")).font(TSTheme.Font.caption).foregroundColor(TSTheme.accent)
                        }
                    }
                    // Replace button
                    Button { showPicker = true } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundColor(TSTheme.textTertiary).font(.caption)
                    }
                } else {
                    Text(label).foregroundColor(TSTheme.textTertiary)
                    Spacer()
                    if vm.state.isLoading {
                        ProgressView().scaleEffect(0.8)
                    } else {
                        Button { showPicker = true } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.circle.fill")
                                Text(lz("upload")).font(TSTheme.Font.caption)
                            }
                            .foregroundColor(TSTheme.accent)
                        }
                    }
                }
            }

            // Progress bar
            if case .compressing(let p) = vm.state {
                VStack(alignment: .leading, spacing: 3) {
                    ProgressView(value: p)
                        .tint(TSTheme.accent)
                        .background(TSTheme.border.opacity(0.3))
                        .cornerRadius(2)
                    Text(String(format: lz("compressing_pct"), Int(p * 100)))
                        .font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                }
            }
            if case .uploading(let p) = vm.state {
                ProgressView(value: p).tint(TSTheme.accent)
            }
            if case .failed(let msg) = vm.state {
                Text(msg).font(TSTheme.Font.caption).foregroundColor(TSTheme.danger)
            }

            // Quality picker (only shown when no video yet)
            if videoURL == nil || videoURL!.isEmpty {
                Picker("Quality", selection: $vm.quality) {
                    ForEach(VideoQuality.allCases) { q in
                        Label(q.rawValue, systemImage: q.icon).tag(q)
                    }
                }
                .pickerStyle(.segmented)
                .scaleEffect(0.85, anchor: .leading)
            }
        }
        .photosPicker(isPresented: $showPicker, selection: $vm.selectedItem,
                      matching: .videos, photoLibrary: .shared())
        .onChange(of: vm.selectedItem) { (_, item: PhotosPickerItem?) in
            Task { await vm.processSelection(item) }
        }
        .onChange(of: vm.completedURL) { (_, url: String?) in
            if let url { videoURL = url }
        }
        .sheet(isPresented: $showPlayer) {
            if let urlStr = videoURL, let url = URL(string: urlStr) {
                VideoPlayerSheet(url: url)
            }
        }
    }
}

// MARK: - Video Player Sheet

struct VideoPlayerSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VideoPlayer(player: AVPlayer(url: url))
                .ignoresSafeArea(edges: .bottom)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

// MARK: - Photo Picker Button (reusable)

struct PhotoPickerButton: View {
    @Binding var imageURL: String?
    let placeholder: String
    @State private var showPicker = false
    @StateObject private var vm = PhotoUploadManager()

    var body: some View {
        PhotosPicker(selection: $vm.selectedItem, matching: .images, photoLibrary: .shared()) {
            HStack {
                if let img = vm.previewImage {
                    Image(uiImage: img)
                        .resizable().scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "photo.badge.plus")
                        .foregroundColor(TSTheme.accent)
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(imageURL != nil ? "Change Photo" : placeholder)
                        .font(TSTheme.Font.body).foregroundColor(TSTheme.textPrimary)
                    if vm.state.isLoading {
                        Text(lz("processing")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    } else if imageURL != nil {
                        Text(lz("tap_replace")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                    }
                }
                Spacer()
                if vm.state.isLoading { ProgressView().scaleEffect(0.8) }
            }
        }
        .onChange(of: vm.selectedItem) { (_, item: PhotosPickerItem?) in
            Task { await vm.processSelection(item) }
        }
        .onChange(of: vm.completedURL) { (_, url: String?) in
            if let url { imageURL = url }
        }
    }
}
