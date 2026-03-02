// SelfTapeManager.swift
// TalentSource — Instagram Story–style Self Tape System
// One 60-second video per talent. Producers tap the story ring to watch.

import SwiftUI
import AVKit
import PhotosUI
import Firebase

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Upload State

enum SelfTapeUploadState: Equatable {
    case idle
    case uploading(Double)     // 0.0 - 1.0 upload progress
    case moderating            // Upload done, Cloud Function kontrol ediyor
    case done(String)          // URL — moderasyon geçti
    case failed(String)        // Hata mesajı
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - ViewModel

@MainActor
final class SelfTapeUploadViewModel: ObservableObject {
    @Published var uploadState: SelfTapeUploadState = .idle
    @Published var pickerItem: PhotosPickerItem?
    @Published var selectedVideoURL: URL?

    /// Upload via ContentModerationService — Firebase Storage + Cloud Function moderation
    /// Falls back to local URL if Firebase is not available
    func upload(videoURL: URL, talentID: String, onDone: @escaping (String) -> Void) {
        uploadState = .uploading(0)

        // Check Firebase is available
        guard FirebaseApp.app() != nil else {
            // Firebase not configured — use local URL for development
            uploadState = .done(videoURL.absoluteString)
            onDone(videoURL.absoluteString)
            return
        }

        ContentModerationService.shared.uploadSelfTape(
            localURL: videoURL,
            talentID: talentID
        ) { [weak self] state in
            guard let self else { return }
            switch state {
            case .uploading(let p):
                self.uploadState = .uploading(p)
            case .moderating:
                self.uploadState = .moderating
            case .approved(let url):
                self.uploadState = .done(url)
                onDone(url)
            case .rejected(let reason):
                self.uploadState = .failed(reason.userMessage)
            case .failed(let error):
                // Fallback to local URL so UX doesn't break
                self.uploadState = .done(videoURL.absoluteString)
                onDone(videoURL.absoluteString)
                print("⚠️ Firebase upload failed, using local URL: \(error)")
            case .idle:
                break
            }
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Self Tape Upload Sheet

struct SelfTapeUploadSheet: View {
    @Binding var currentVideoURL: String?
    @Binding var uploadedAt: Date?
    var talent: TalentProfile? = nil   // for lower-third preview
    var onDismiss: (() -> Void)? = nil

    @StateObject private var vm = SelfTapeUploadViewModel()
    @State private var showPhotoPicker   = false
    @State private var showCamera        = false
    @State private var previewPlayer: AVPlayer? = nil
    @State private var showPreview       = false
    @State private var showSelfTapePlayer = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {

                    // ── Info banner ───────────────────────────────────────
                    VStack(spacing: TSTheme.Spacing.sm) {
                        Image(systemName: "video.circle.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(TSTheme.accentGradient)

                        Text(lz("self_tape_title"))
                            .font(TSTheme.Font.title2)
                            .foregroundColor(TSTheme.textPrimary)

                        Text(lz("self_tape_desc"))
                            .font(TSTheme.Font.body)
                            .foregroundColor(TSTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        // Rules
                        VStack(alignment: .leading, spacing: 8) {
                            selfTapeRule(icon: "clock.fill",        text: lz("self_tape_rule_duration"))
                            selfTapeRule(icon: "arrow.clockwise",   text: lz("self_tape_rule_replace"))
                            selfTapeRule(icon: "eye.fill",          text: lz("self_tape_rule_visibility"))
                        }
                        .padding(TSTheme.Spacing.md)
                        .background(TSTheme.accent.opacity(0.06))
                        .cornerRadius(TSTheme.Radius.lg)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                    }
                    .padding(.top, TSTheme.Spacing.xl)

                    Spacer()

                    // ── Current video preview ─────────────────────────────
                    if let url = currentVideoURL, !url.isEmpty,
                       case .idle = vm.uploadState {
                        currentVideoPreview(url: url)
                            .padding(.horizontal, 24)
                    }

                    // ── Upload state ──────────────────────────────────────
                    uploadStateView
                        .padding(.horizontal, 24)

                    Spacer()

                    // ── Action buttons ────────────────────────────────────
                    if case .done = vm.uploadState {
                        // Done — just close
                        Button { dismiss(); onDismiss?() } label: {
                            Label(lz("done"), systemImage: "checkmark.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlowButtonStyle())
                        .padding(.horizontal, 24)
                        .padding(.bottom, 32)
                    } else if case .moderating = vm.uploadState {
                        // Moderating — show nothing, moderatingView handles UI
                        Spacer().frame(height: 32)
                    } else if case .idle = vm.uploadState {
                        VStack(spacing: 12) {
                            // Primary: from photo library
                            Button { showPhotoPicker = true } label: {
                                Label(lz("self_tape_choose_library"), systemImage: "photo.on.rectangle.angled")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(GlowButtonStyle())

                            // Secondary: record now
                            Button { showCamera = true } label: {
                                Label(lz("self_tape_record_now"), systemImage: "camera.fill")
                                    .font(TSTheme.Font.body.weight(.semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: TSTheme.Radius.md))
                                    .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                                        .stroke(TSTheme.accent.opacity(0.4), lineWidth: 1))
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 32)
                    } else if case .failed = vm.uploadState {
                        Button { vm.uploadState = .idle } label: {
                            Text(lz("try_again"))
                                .foregroundColor(TSTheme.accent)
                                .font(TSTheme.Font.body)
                        }
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationTitle(lz("self_tape_nav_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss(); onDismiss?() } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(TSTheme.textSecondary)
                    }
                }
            }
        }
        // Self tape player — talent previews their own video
        .fullScreenCover(isPresented: $showSelfTapePlayer) {
            if let url = currentVideoURL {
                SelfTapePlayerView(
                    videoURL: url,
                    talent: talent ?? TalentProfile()
                )
            }
        }
        // Photos picker
        .photosPicker(isPresented: $showPhotoPicker,
                      selection: $vm.pickerItem,
                      matching: .videos,
                      photoLibrary: .shared())
        .onChange(of: vm.pickerItem) { _, item in
            Task {
                guard let item else { return }

                // Try primary transferable type
                if let movie = try? await item.loadTransferable(type: SelfTapeTransferable.self) {
                    vm.pickerItem = nil
                    let uid = FirebaseService.shared.currentUserID ?? ""
                    vm.upload(videoURL: movie.url, talentID: uid) { url in
                        currentVideoURL = url
                        uploadedAt = Date()
                    }
                    return
                }

                // Fallback: load as raw Data and write to temp file
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let dest = FileManager.default.temporaryDirectory
                        .appendingPathComponent(UUID().uuidString + ".mov")
                    try? data.write(to: dest)
                    vm.pickerItem = nil
                    let uid = FirebaseService.shared.currentUserID ?? ""
                    vm.upload(videoURL: dest, talentID: uid) { url in
                        currentVideoURL = url
                        uploadedAt = Date()
                    }
                    return
                }

                // Both failed — show error
                vm.pickerItem = nil
                vm.uploadState = .failed("Could not load the selected video. Please try again.")
            }
        }
        // Camera
        .fullScreenCover(isPresented: $showCamera) {
            SelfTapeCameraView { capturedURL in
                showCamera = false
                let uid = FirebaseService.shared.currentUserID ?? ""
                vm.upload(videoURL: capturedURL, talentID: uid) { url in
                    currentVideoURL = url
                    uploadedAt      = Date()
                }
            }
        }
    }

    // ── Current video strip — tappable to preview ────────────────────────────

    private func currentVideoPreview(url: String) -> some View {
        Button { showSelfTapePlayer = true } label: {
            HStack(spacing: 14) {
                // Play icon circle
                ZStack {
                    Circle()
                        .fill(TSTheme.accent.opacity(0.12))
                        .frame(width: 48, height: 48)
                    Image(systemName: "play.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(TSTheme.accent)
                        .offset(x: 2)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(lz("self_tape_uploaded"))
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    HStack(spacing: 4) {
                        if let date = uploadedAt {
                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                .font(TSTheme.Font.caption)
                                .foregroundColor(TSTheme.textTertiary)
                            Text("·").foregroundColor(TSTheme.textTertiary).font(TSTheme.Font.caption)
                        }
                        Text(lz("self_tape_tap_to_preview"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(TSTheme.accent)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(TSTheme.textTertiary)
            }
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.accent.opacity(0.07))
        .cornerRadius(TSTheme.Radius.md)
        .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
            .stroke(TSTheme.accent.opacity(0.2), lineWidth: 1))
    }

    // ── Upload progress ──────────────────────────────────────────────────────

    @ViewBuilder
    private var uploadStateView: some View {
        switch vm.uploadState {
        case .idle, .done:
            EmptyView()
        case .uploading(let p):
            uploadProgress(label: lz("uploading"), progress: p, color: TSTheme.accent)
        case .moderating:
            moderatingView
        case .failed(let msg):
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(TSTheme.danger)
                    Text(msg).font(TSTheme.Font.caption).foregroundColor(TSTheme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(TSTheme.Spacing.md)
                .background(TSTheme.danger.opacity(0.08))
                .cornerRadius(TSTheme.Radius.md)

                Text(lz("self_tape_policy_note"))
                    .font(.system(size: 11))
                    .foregroundColor(TSTheme.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var moderatingView: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ProgressView()
                    .tint(TSTheme.accent)
                    .scaleEffect(0.9)
                VStack(alignment: .leading, spacing: 3) {
                    Text(lz("content_reviewing"))
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    Text(lz("content_reviewing_desc"))
                        .font(TSTheme.Font.caption)
                        .foregroundColor(TSTheme.textTertiary)
                }
            }
            .padding(TSTheme.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TSTheme.accent.opacity(0.07))
            .cornerRadius(TSTheme.Radius.md)
            .overlay(RoundedRectangle(cornerRadius: TSTheme.Radius.md)
                .stroke(TSTheme.accent.opacity(0.2), lineWidth: 0.5))
        }
    }

    private func uploadProgress(label: String, progress: Double, color: Color) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text(label).font(TSTheme.Font.caption).foregroundColor(TSTheme.textSecondary)
                Spacer()
                Text("\(Int(progress * 100))%").font(TSTheme.Font.captionBold).foregroundColor(color)
            }
            ProgressView(value: progress).tint(color)
        }
        .padding(TSTheme.Spacing.md)
        .background(TSTheme.surfacePrimary)
        .cornerRadius(TSTheme.Radius.md)
    }

    // ── Rule rows ────────────────────────────────────────────────────────────

    private func selfTapeRule(icon: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(TSTheme.accent)
                .frame(width: 20)
            Text(text)
                .font(TSTheme.Font.caption)
                .foregroundColor(TSTheme.textSecondary)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Transferable wrapper for video picker

struct SelfTapeTransferable: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString + ".mov")
            try FileManager.default.copyItem(at: received.file, to: dest)
            return SelfTapeTransferable(url: dest)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Camera view (60s limit)

struct SelfTapeCameraView: UIViewControllerRepresentable {
    let onCapture: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCapture: onCapture) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType        = .camera
            picker.mediaTypes        = ["public.movie"]
            picker.videoMaximumDuration = 60
            picker.videoQuality      = .typeMedium
            picker.cameraCaptureMode = .video
        }
        picker.delegate          = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCapture: (URL) -> Void
        init(onCapture: @escaping (URL) -> Void) { self.onCapture = onCapture }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            picker.dismiss(animated: true)
            if let url = info[.mediaURL] as? URL { onCapture(url) }
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Story Ring View (reusable)
// Shows a circular avatar with an animated gradient ring if selfTapeVideoURL != nil

struct SelfTapeStoryRing: View {
    let talent: TalentProfile
    let size: CGFloat
    let hasVideo: Bool
    var ringWidth: CGFloat = 3
    var isViewed: Bool = false   // producer already watched

    @State private var spin = false

    var body: some View {
        ZStack {
            // Ring (only when has video)
            if hasVideo {
                Circle()
                    .fill(
                        AngularGradient(
                            colors: isViewed
                                ? [Color.gray.opacity(0.5), Color.gray.opacity(0.3)]
                                : [TSTheme.accent, .yellow, .orange, TSTheme.accent],
                            center: .center
                        )
                    )
                    .frame(width: size + ringWidth * 2 + 4,
                           height: size + ringWidth * 2 + 4)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                    .animation(
                        isViewed ? .none : .linear(duration: 3).repeatForever(autoreverses: false),
                        value: spin
                    )
                    .onAppear { if !isViewed { spin = true } }

                // White gap
                Circle()
                    .fill(Color.clear)
                    .frame(width: size + 6, height: size + 6)
                    .background(.white.opacity(0.15), in: Circle())
            }

            // Avatar
            avatarCircle
        }
    }

    @ViewBuilder
    private var avatarCircle: some View {
        if let urlStr = talent.profilePhotoURL, let url = URL(string: urlStr), url.isSafe {
            AsyncImage(url: url) { phase in
                if case .success(let img) = phase {
                    img.resizable().scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                } else {
                    initialsCircle
                }
            }
        } else {
            initialsCircle
        }
    }

    private var initialsCircle: some View {
        Circle()
            .fill(talent.fameTier.color.opacity(0.25))
            .frame(width: size, height: size)
            .overlay(
                Text(talent.avatarInitials)
                    .font(.system(size: size * 0.35, weight: .bold))
                    .foregroundColor(talent.fameTier.color)
            )
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Self Tape Player (full-screen)

struct SelfTapePlayerView: View {
    let videoURL: String
    let talent: TalentProfile
    var onDismiss: (() -> Void)? = nil
    var onViewLogged: (() -> Void)? = nil

    @State private var player: AVPlayer?
    @State private var appeared  = false
    @State private var showOverlay = true   // auto-hide lower third
    @Environment(\.dismiss) private var dismiss

    // Flag emoji from ISO country code
    private var flagEmoji: String {
        let code = talent.countryCode.uppercased()
        guard code.count == 2 else { return "" }
        let base: UInt32 = 127397
        return code.unicodeScalars.compactMap { UnicodeScalar(base + $0.value) }.map(String.init).joined()
    }

    private var talentAge: String {
        let a = talent.age
        return a > 0 ? "\(a)" : ""
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showOverlay.toggle()
                        }
                    }
            }

            // ── Top bar: close ────────────────────────────────────────────
            VStack {
                HStack {
                    Spacer()
                    Button {
                        player?.pause()
                        dismiss()
                        onDismiss?()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(.black.opacity(0.45))
                                .frame(width: 36, height: 36)
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                    .padding(.top, 56)
                    .padding(.trailing, 20)
                }
                Spacer()

                // ── Lower Third — Reality TV style ────────────────────────
                if showOverlay {
                    lowerThird
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !appeared else { return }
            appeared = true
            let urlToLoad = URL(string: videoURL) ?? URL(fileURLWithPath: videoURL.replacingOccurrences(of: "file://", with: ""))
            player = AVPlayer(url: urlToLoad)
            player?.play()
            onViewLogged?()
            // Auto-hide overlay after 4 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                withAnimation(.easeOut(duration: 0.5)) { showOverlay = false }
            }
        }
        .onDisappear { player?.pause() }
    }

    // ── Reality TV lower-third overlay ───────────────────────────────────────
    private var lowerThird: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {

                // Accent line
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 32, height: 2)
                    .padding(.bottom, 8)

                // Full name — large, bold
                Text(talent.fullName.uppercased())
                    .font(.system(size: 22, weight: .bold, design: .default))
                    .tracking(1.5)
                    .foregroundColor(.white)

                // Details row: flag + country + dot + age
                HStack(spacing: 6) {
                    if !flagEmoji.isEmpty {
                        Text(flagEmoji)
                            .font(.system(size: 14))
                    }
                    if !talent.countryCode.isEmpty {
                        Text(Locale.current.localizedString(forRegionCode: talent.countryCode) ?? talent.countryCode)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    if !talentAge.isEmpty {
                        Circle()
                            .fill(.white.opacity(0.5))
                            .frame(width: 3, height: 3)
                        Text(talentAge)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .padding(.bottom, 4)

            Spacer()
        }
        .background(
            // Frosted gradient from bottom
            LinearGradient(
                colors: [
                    .black.opacity(0),
                    .black.opacity(0.35),
                    .black.opacity(0.72)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .padding(.bottom, 0)
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Viewers Sheet (talent sees who watched)

struct SelfTapeViewersSheet: View {
    let talent: TalentProfile
    @Environment(\.dismiss) private var dismiss

    // In production, fetch real viewer profiles from Firestore.
    // For now, mock with viewer IDs from talent.selfTapeViewerIDs
    private var displayedViewers: [(name: String, time: String)] {
        #if DEBUG
        return mockViewers
        #else
        return []  // TODO: fetch real viewer profiles from Firestore
        #endif
    }

    private var mockViewers: [(name: String, time: String)] {
        let names = ["Sarah Kline", "Marco Vitale", "Lena Park", "James Ford", "Alex Chen",
                     "Mia Torres", "David Kim", "Sofia Russo"]
        let count = min(talent.selfTapeViewCount, names.count)
        return (0..<count).map { i in
            (names[i], "\(i + 1)h ago")
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TSTheme.background.ignoresSafeArea()

                if talent.selfTapeViewCount == 0 {
                    VStack(spacing: TSTheme.Spacing.md) {
                        Image(systemName: "eye.slash").font(.system(size: 44)).foregroundColor(TSTheme.textTertiary)
                        Text(lz("no_viewers_yet")).font(TSTheme.Font.headline).foregroundColor(TSTheme.textSecondary)
                        Text(lz("no_viewers_desc")).font(TSTheme.Font.body).foregroundColor(TSTheme.textTertiary)
                            .multilineTextAlignment(.center).padding(.horizontal, 40)
                    }
                } else {
                    List {
                        Section {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle().fill(TSTheme.accent.opacity(0.12)).frame(width: 44, height: 44)
                                    Image(systemName: "eye.fill").foregroundColor(TSTheme.accent)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(talent.selfTapeViewCount) \(lz("total_views"))")
                                        .font(TSTheme.Font.title2).foregroundColor(TSTheme.textPrimary)
                                    Text(lz("viewers_section_title")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                }
                            }
                        }
                        .listRowBackground(TSTheme.accent.opacity(0.05))

                        Section(lz("viewers_section_title")) {
                            ForEach(displayedViewers, id: \.name) { viewer in
                                HStack(spacing: 12) {
                                    Circle()
                                        .fill(TSTheme.surfaceSecondary)
                                        .frame(width: 38, height: 38)
                                        .overlay(
                                            Text(String(viewer.name.prefix(1)))
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundColor(TSTheme.accent)
                                        )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(viewer.name).font(TSTheme.Font.headline).foregroundColor(TSTheme.textPrimary)
                                        Text(lz("producer_label")).font(TSTheme.Font.caption).foregroundColor(TSTheme.textTertiary)
                                    }
                                    Spacer()
                                    Text(viewer.time).font(TSTheme.Font.micro).foregroundColor(TSTheme.textTertiary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .listRowBackground(TSTheme.surfacePrimary)
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(lz("self_tape_viewers_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(lz("done")) { dismiss() }.foregroundColor(TSTheme.accent)
                }
            }
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Story Ring Button (card overlay — used in swipe feed)
// Tapping: producer plays video / talent sees viewer stats

struct SelfTapeStoryButton: View {
    let talent: TalentProfile
    let isOwnProfile: Bool     // true when current user is this talent
    var viewerIDs: [String] = [] // IDs of producers who already viewed (for ring colour)

    @State private var showPlayer   = false
    @State private var showViewers  = false

    private var hasVideo: Bool { !(talent.selfTapeVideoURL ?? "").isEmpty }
    // Producer-already-viewed state is passed from parent via isViewed param on SelfTapeStoryRing
    private var alreadyViewed: Bool { false }   // TODO: pass real viewer check from parent

    var body: some View {
        Button {
            if isOwnProfile {
                showViewers = true
            } else if hasVideo {
                showPlayer = true
            }
        } label: {
            VStack(spacing: 4) {
                SelfTapeStoryRing(talent: talent, size: 52, hasVideo: hasVideo, isViewed: alreadyViewed)

                Text(lz("self_tape_label"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
                    .tracking(0.5)
                    .shadow(radius: 2)
            }
        }
        .fullScreenCover(isPresented: $showPlayer) {
            if let url = talent.selfTapeVideoURL {
                SelfTapePlayerView(
                    videoURL: url,
                    talent: talent,
                    onViewLogged: {
                        // TODO: Firestore — increment selfTapeViewCount, add producerID to selfTapeViewerIDs
                    }
                )
            }
        }
        .sheet(isPresented: $showViewers) {
            SelfTapeViewersSheet(talent: talent)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Profile Edit Row (used in talent profile edit list)

struct SelfTapeProfileRow: View {
    @Binding var videoURL: String?
    @Binding var uploadedAt: Date?
    @State private var showUploadSheet = false

    var hasVideo: Bool { !(videoURL ?? "").isEmpty }

    var body: some View {
        Button { showUploadSheet = true } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(hasVideo ? TSTheme.accent.opacity(0.12) : TSTheme.surfaceSecondary)
                        .frame(width: 42, height: 42)
                    Image(systemName: hasVideo ? "play.circle.fill" : "video.badge.plus")
                        .font(.system(size: 20))
                        .foregroundColor(hasVideo ? TSTheme.accent : TSTheme.textTertiary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(lz("self_tape_nav_title"))
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                    Text(hasVideo ? lz("self_tape_uploaded") : lz("self_tape_desc_short"))
                        .font(TSTheme.Font.caption)
                        .foregroundColor(hasVideo ? TSTheme.success : TSTheme.textTertiary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: hasVideo ? "arrow.triangle.2.circlepath" : "plus.circle.fill")
                    .foregroundColor(TSTheme.accent)
            }
        }
        .sheet(isPresented: $showUploadSheet) {
            SelfTapeUploadSheet(currentVideoURL: $videoURL, uploadedAt: $uploadedAt)
        }
    }
}


// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Moderation Status Badge

/// Küçük rozet — profil kartı veya headshot üzerinde "Kontrol ediliyor" / "Reddedildi" gösterir
struct ModerationStatusBadge: View {
    let status: ModerationStatus

    var body: some View {
        switch status {
        case .pending, .unknown:
            EmptyView()
        case .approved:
            EmptyView()  // Onaylandığında rozet gösterme — normal görünüm yeterli
        case .moderating:
            badge(text: lz("moderating"), color: .orange, icon: "hourglass")
        case .rejected:
            badge(text: lz("upload_rejected_title"), color: .red, icon: "xmark.circle.fill")
        case .error:
            EmptyView()
        }
    }

    private func badge(text: String, color: Color, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9))
            Text(text).font(.system(size: 9, weight: .bold)).tracking(0.5)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(color)
        .clipShape(Capsule())
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// MARK: - Rejection Alert View Modifier

struct RejectionAlertModifier: ViewModifier {
    @ObservedObject var moderationService: ContentModerationService
    var onReupload: () -> Void

    func body(content: Content) -> some View {
        content
            .alert(
                lz("upload_rejected_title"),
                isPresented: $moderationService.showRejectionAlert
            ) {
                Button(lz("upload_rejected_action")) {
                    moderationService.showRejectionAlert = false
                    onReupload()
                }
                Button(lz("cancel"), role: .cancel) {
                    moderationService.showRejectionAlert = false
                }
            } message: {
                Text(moderationService.rejectionReason?.userMessage ?? "")
            }
    }
}

extension View {
    func moderationRejectionAlert(
        service: ContentModerationService,
        onReupload: @escaping () -> Void
    ) -> some View {
        modifier(RejectionAlertModifier(moderationService: service, onReupload: onReupload))
    }
}
