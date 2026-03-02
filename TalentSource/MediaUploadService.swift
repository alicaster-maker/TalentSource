// MediaUploadService.swift
// TalentSource — Unified media upload pipeline
//
// PRODUCTION ACTIVATION (3 steps):
//   1. Confirm FirebaseStorage is linked via SPM
//   2. Uncomment `import FirebaseStorage` + `import FirebaseCore` below
//   3. Uncomment the PRODUCTION block inside uploadData()
//   → Everything else auto-activates via `firebaseReady` flag.
//
// Dev mode: writes to FileManager.temporaryDirectory → returns file:// URL
// TSAsyncImage handles file://, https://, and nil gracefully.

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// Uncomment when Firebase SPM packages are active:
import FirebaseStorage
import FirebaseCore

// MARK: - Upload Progress

struct UploadProgress: Equatable, Sendable {
    var fraction: Double  // 0.0 – 1.0
    var label: String

    static let idle    = UploadProgress(fraction: 0,    label: "")
    static let loading = UploadProgress(fraction: 0.1,  label: "Loading…")
    static let done    = UploadProgress(fraction: 1.0,  label: "Done")
}

// MARK: - Upload Errors

enum UploadError: LocalizedError {
    case imageConversionFailed
    case downloadURLFailed
    case uploadCancelled
    case emptyURL
    case invalidURL
    case fileTooLarge(maxMB: Int)
    case alreadyUploading
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .imageConversionFailed: return "Could not process the selected image."
        case .downloadURLFailed:     return "Upload succeeded but URL retrieval failed."
        case .uploadCancelled:       return "Upload was cancelled."
        case .emptyURL:              return "Please enter a URL."
        case .invalidURL:            return "Please enter a valid https:// link (YouTube, Vimeo, etc.)."
        case .fileTooLarge(let mb):  return "File exceeds the \(mb) MB limit."
        case .alreadyUploading:      return "Upload already in progress."
        case .unknown(let msg):      return msg.isEmpty ? "Upload failed. Please try again." : msg
        }
    }
}

// MARK: - MediaUploadService

@MainActor
final class MediaUploadService {

    static let shared = MediaUploadService()
    private init() {}

    // ── In-flight deduplication (prevents rapid double-tap uploads) ────────
    private var inFlight: Set<String> = []

    // ── Limits ────────────────────────────────────────────────────────────
    private let maxPhotoMB  = 10
    private let maxVideoMB  = 200
    private let maxResumeMB = 5

    // ── Firebase availability ─────────────────────────────────────────────
    nonisolated var firebaseReady: Bool { return FirebaseApp.app() != nil }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Profile Photo
    // ─────────────────────────────────────────────────────────────────────

    func uploadProfilePhoto(
        userId: String,
        image: UIImage,
        progress: (@Sendable (UploadProgress) -> Void)? = nil
    ) async throws -> String {
        guard let data = image.jpegData(compressionQuality: 0.82) else {
            throw UploadError.imageConversionFailed
        }
        try assertSize(data, maxMB: maxPhotoMB)
        // Timestamp in path avoids stale CDN cache after photo change
        let path = "profilephotos/\(userId)/profile_photo_\(Int(Date().timeIntervalSince1970)).jpg"
        return try await upload(data, path: path, mimeType: "image/jpeg", progress: progress)
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Headshots
    // ─────────────────────────────────────────────────────────────────────

    func uploadHeadshots(
        userId: String,
        images: [UIImage],
        progress: (@Sendable (UploadProgress) -> Void)? = nil
    ) async throws -> [String] {
        var urls: [String] = []
        let total = Double(max(images.count, 1))

        for (i, image) in images.enumerated() {
            guard let data = image.jpegData(compressionQuality: 0.85) else { continue }
            try assertSize(data, maxMB: maxPhotoMB)

            let path = "headshots/\(userId)/hs_\(Int(Date().timeIntervalSince1970))_\(i).jpg"
            let subProg: (@Sendable (UploadProgress) -> Void)? = progress.map { cb in
                { p in
                    cb(UploadProgress(
                        fraction: (Double(i) + p.fraction) / total,
                        label: "Photo \(i + 1) of \(images.count)…"
                    ))
                }
            }
            let url = try await upload(data, path: path, mimeType: "image/jpeg", progress: subProg)
            urls.append(url)
        }
        return urls
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Resume (PDF)
    // ─────────────────────────────────────────────────────────────────────

    func uploadResume(
        userId: String,
        pdfData: Data,
        progress: (@Sendable (UploadProgress) -> Void)? = nil
    ) async throws -> String {
        try assertSize(pdfData, maxMB: maxResumeMB)
        let path = "resumes/\(userId)/resume_\(Int(Date().timeIntervalSince1970)).pdf"
        return try await upload(pdfData, path: path, mimeType: "application/pdf", progress: progress)
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Demo Reel URL (validate only — no binary upload)
    // ─────────────────────────────────────────────────────────────────────

    nonisolated func validateReelURL(_ raw: String) throws -> String {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { throw UploadError.emptyURL }
        guard s.lowercased().hasPrefix("http://") || s.lowercased().hasPrefix("https://") else {
            throw UploadError.invalidURL
        }
        guard URL(string: s) != nil else { throw UploadError.invalidURL }
        return s
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Message Media (chat photo / video)
    // ─────────────────────────────────────────────────────────────────────

    func uploadMessageMedia(
        senderId: String,
        data: Data,
        mimeType: String,
        progress: (@Sendable (UploadProgress) -> Void)? = nil
    ) async throws -> String {
        let isVideo = mimeType.contains("video")
        try assertSize(data, maxMB: isVideo ? maxVideoMB : maxPhotoMB)
        let ext   = isVideo ? "mp4" : "jpg"
        let stamp = Int(Date().timeIntervalSince1970)
        let path  = "messages/\(senderId)/\(stamp).\(ext)"
        return try await upload(data, path: path, mimeType: mimeType, progress: progress)
    }

    // ─────────────────────────────────────────────────────────────────────
    // MARK: Core upload
    // ─────────────────────────────────────────────────────────────────────

    private func upload(
        _ data: Data,
        path: String,
        mimeType: String,
        progress: (@Sendable (UploadProgress) -> Void)?
    ) async throws -> String {

        guard !inFlight.contains(path) else { throw UploadError.alreadyUploading }
        inFlight.insert(path)
        defer { inFlight.remove(path) }

        progress?(UploadProgress(fraction: 0.05, label: "Starting…"))

        // ── DEV / Simulator fallback ──────────────────────────────────────
        guard firebaseReady else {
            return try devFallback(data: data, path: path, progress: progress)
        }

        // ── PRODUCTION: Firebase Storage ─────────────────────────────────
        let metadata = StorageMetadata()
        metadata.contentType = mimeType
        let ref = Storage.storage().reference().child(path)

        return try await withCheckedThrowingContinuation { cont in
            var didResume = false

            // Ensures continuation is resumed exactly once
            func finish(_ result: Result<String, Error>) {
                guard !didResume else { return }
                didResume = true
                switch result {
                case .success(let url): cont.resume(returning: url)
                case .failure(let err): cont.resume(throwing: err)
                }
            }

            let task = ref.putData(data, metadata: metadata)

            task.observe(.progress) { snapshot in
                let frac = (snapshot.progress?.fractionCompleted ?? 0.05) * 0.9
                Task { @MainActor in
                    progress?(UploadProgress(fraction: frac, label: "Uploading…"))
                }
            }

            task.observe(.success) { _ in
                ref.downloadURL { url, error in
                    if let url {
                        Task { @MainActor in progress?(.done) }
                        finish(.success(url.absoluteString))
                    } else {
                        finish(.failure(error ?? UploadError.downloadURLFailed))
                    }
                }
            }

            task.observe(.failure) { snap in
                finish(.failure(snap.error ?? UploadError.unknown("")))
            }
        }
    }

    // ── Dev fallback: writes to temp dir, returns file:// URL ─────────────
    // TSAsyncImage handles file:// natively so UI shows image immediately.

    private func devFallback(
        data: Data,
        path: String,
        progress: (@Sendable (UploadProgress) -> Void)?
    ) throws -> String {
        let filename = path.replacingOccurrences(of: "/", with: "_")
        let fileURL  = FileManager.default.temporaryDirectory
            .appendingPathComponent(filename)
        try data.write(to: fileURL, options: .atomic)
        progress?(.done)
        let result = fileURL.absoluteString
        print("📦 [MediaUpload] Dev → \(result)")
        return result
    }

    // ── Size guard ─────────────────────────────────────────────────────────

    private func assertSize(_ data: Data, maxMB: Int) throws {
        if data.count / (1024 * 1024) > maxMB {
            throw UploadError.fileTooLarge(maxMB: maxMB)
        }
    }
}

// MARK: - TSAsyncImage
// Renders any URL safely: https://, http://, file://, nil.
// "local://" placeholder scheme is explicitly rejected.

struct TSAsyncImage: View {
    let url: String?
    var size: CGFloat = 52
    var isCircle: Bool = true
    var cornerRadius: CGFloat = 8
    var placeholderIcon: String = "person.fill"

    private var parsedURL: URL? {
        guard let s = url, !s.isEmpty, !s.hasPrefix("local://") else { return nil }
        guard let u = URL(string: s) else { return nil }
        guard let scheme = u.scheme,
              ["https", "http", "file"].contains(scheme) else { return nil }
        return u
    }

    var body: some View {
        Group {
            if let u = parsedURL {
                AsyncImage(url: u) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFill()
                    case .failure:
                        placeholder
                    case .empty:
                        placeholder.overlay(ProgressView().tint(TSTheme.textTertiary))
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .applyClipShape(isCircle: isCircle, radius: cornerRadius)
    }

    private var placeholder: some View {
        ZStack {
            TSTheme.surfaceSecondary
            Image(systemName: placeholderIcon)
                .font(.system(size: size * 0.38))
                .foregroundColor(TSTheme.textTertiary)
        }
    }
}

private extension View {
    @ViewBuilder
    func applyClipShape(isCircle: Bool, radius: CGFloat) -> some View {
        if isCircle {
            self.clipShape(Circle())
        } else {
            self.clipShape(RoundedRectangle(cornerRadius: radius))
        }
    }
}
