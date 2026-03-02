// TalentCardView.swift
// TalentSource
// Professional Talent Card for Discovery Grid

import SwiftUI

struct TalentCardView: View {
    
    let talent: TalentProfile
    var isShortlisted: Bool = false
    var showPhoto: Bool = false  // true when ProducerPro is active
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            
            // ── Photo / Video Thumbnail Area ────────
            ZStack(alignment: .bottomLeading) {
                // Background placeholder
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [
                                talent.primaryArchetype?.color.opacity(0.3) ?? TSTheme.surfaceSecondary,
                                TSTheme.surfacePrimary
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 200)
                
                if showPhoto, let photoURL = talent.profilePhotoURL, let url = URL(string: photoURL), url.isSafe {
                    // Real photo for ProducerPro subscribers
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                                .frame(maxWidth: .infinity).frame(height: 200)
                                .clipped()
                        case .failure(_), .empty:
                            initialsPlaceholder
                        @unknown default:
                            initialsPlaceholder
                        }
                    }
                } else if showPhoto {
                    // ProducerPro but no URL - styled placeholder
                    initialsPlaceholder
                } else {
                    // Blurred / locked for non-pro
                    ZStack {
                        initialsPlaceholder.blur(radius: 8)
                        VStack(spacing: 4) {
                            Image(systemName: "lock.fill").font(.system(size: 16)).foregroundColor(.white.opacity(0.8))
                            Text("Pro").font(.system(size: 9, weight: .bold)).foregroundColor(.white.opacity(0.8))
                        }
                        .padding(8).background(.ultraThinMaterial).cornerRadius(TSTheme.Radius.full)
                    }
                }
                
                // Video play indicator
                if talent.selfTapeVideoURL != nil && showPhoto {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8))
                        Text(lz("self_tape"))
                            .font(.system(size: 9, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial)
                    .cornerRadius(TSTheme.Radius.full)
                    .padding(8)
                }
                
                // Gradient overlay
                VStack {
                    Spacer()
                    LinearGradient(
                        colors: [.clear, TSTheme.surfacePrimary],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 60)
                }
                
                // Top badges
                VStack {
                    HStack {
                        // Fame tier badge
                        HStack(spacing: 3) {
                            Image(systemName: talent.fameTier.icon)
                                .font(.system(size: 8))
                            Text(talent.fameTier.rawValue)
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(talent.fameTier.color.opacity(0.85))
                        .cornerRadius(TSTheme.Radius.full)
                        
                        Spacer()
                        
                        // Shortlist heart
                        if isShortlisted {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 12))
                                .foregroundColor(TSTheme.danger)
                                .padding(6)
                                .background(.ultraThinMaterial)
                                .clipShape(Circle())
                        }
                        
                        // Verified badge
                        if talent.isVerified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 14))
                                .foregroundColor(TSTheme.success)
                                .shadow(color: .black.opacity(0.5), radius: 2)
                        }
                    }
                    .padding(8)
                    
                    Spacer()
                }
            }
            .frame(height: 200)
            .clipped()
            
            // ── Info Section ────────────────────────
            VStack(alignment: .leading, spacing: TSTheme.Spacing.xs) {
                
                // Name & availability
                HStack(spacing: TSTheme.Spacing.xs) {
                    Text(talent.fullName)
                        .font(TSTheme.Font.headline)
                        .foregroundColor(TSTheme.textPrimary)
                        .lineLimit(1)
                    
                    Circle()
                        .fill(talent.availability.color)
                        .frame(width: 6, height: 6)
                }
                
                // Headline
                Text(talent.headline)
                    .font(TSTheme.Font.caption)
                    .foregroundColor(TSTheme.textSecondary)
                    .lineLimit(1)

                // Genre tags (reality show genres)
                HStack(spacing: 4) {
                    ForEach(talent.preferredGenres.prefix(2)) { genre in
                        HStack(spacing: 2) {
                            Image(systemName: genre.icon).font(.system(size: 7))
                            Text(genre.shortName).font(.system(size: 9))
                        }
                        .foregroundColor(genre.color)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(genre.color.opacity(0.12))
                        .cornerRadius(TSTheme.Radius.full)
                    }
                    // First archetype as persona badge
                    if let persona = talent.archetypes.first {
                        Text(persona.rawValue).font(.system(size: 9))
                            .foregroundColor(persona.color)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(persona.color.opacity(0.12))
                            .cornerRadius(TSTheme.Radius.full)
                            .lineLimit(1)
                    }
                }
                
                // Bottom row: stats
                HStack(spacing: TSTheme.Spacing.sm) {
                    // Age
                    miniStat(icon: "person.fill", value: "\(talent.age)")
                    
                    // Height
                    miniStat(icon: "ruler.fill", value: "\(talent.heightCm)cm")
                    
                    Spacer()
                    
                    // Social followers
                    if talent.socialStats.totalFollowers > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "person.2.fill")
                                .font(.system(size: 8))
                            Text(talent.socialStats.totalFollowersFormatted)
                                .font(.system(size: 9, weight: .medium))
                        }
                        .foregroundColor(TSTheme.textTertiary)
                    }
                }
                .padding(.top, 2)
                
                // Languages
                HStack(spacing: 2) {
                    ForEach(talent.topLanguages.prefix(3)) { lang in
                        Text(lang.language.flag)
                            .font(.system(size: 10))
                    }
                    
                    if talent.languages.count > 3 {
                        Text("+\(talent.languages.count - 3)")
                            .font(.system(size: 8))
                            .foregroundColor(TSTheme.textTertiary)
                    }
                    
                    Spacer()
                    
                    // Day rate
                    if let rate = talent.dayRate {
                        Text("$\(Int(rate))/day")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundColor(TSTheme.accent)
                    }
                }
            }
            .padding(TSTheme.Spacing.md)
        }
        .castHubCard()
    }
    
    @ViewBuilder
    private var initialsPlaceholder: some View {
        VStack {
            Text(String(talent.firstName.prefix(1)) + String(talent.lastName.prefix(1)))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundColor(TSTheme.textPrimary.opacity(0.3))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func miniStat(icon: String, value: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 8))
            Text(value)
                .font(.system(size: 9))
        }
        .foregroundColor(TSTheme.textTertiary)
    }
}
