// SplashScreenView.swift
// TalentSource — Animated Launch / Splash Screen

import SwiftUI

struct SplashScreenView: View {

    var onFinished: () -> Void

    // Logo animasyonu
    @State private var logoScale: CGFloat    = 0.6
    @State private var logoOpacity: Double   = 0.0
    @State private var logoGlow: CGFloat     = 0

    // Alt metin
    @State private var textOpacity: Double   = 0.0
    @State private var textOffset: CGFloat   = 12

    // Yükleniyor noktaları
    @State private var dotPhase: Int         = 0

    // Çıkış
    @State private var exitOpacity: Double   = 1.0

    private let dotCount = 3
    private let dotTimer = Timer.publish(every: 0.35, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            // Arka plan — tam siyah (launch screen ile aynı)
            Color(hex: "0D0D0D").ignoresSafeArea()

            // Hafif radyal parlama
            RadialGradient(
                colors: [Color(hex: "E85D04").opacity(0.08), Color.clear],
                center: .center,
                startRadius: 40,
                endRadius: 260
            )
            .ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                // ── Logo ───────────────────────────────────
                ZStack {
                    // Glow halkası
                    Circle()
                        .fill(Color(hex: "E85D04").opacity(0.12))
                        .frame(width: 140, height: 140)
                        .scaleEffect(1 + logoGlow * 0.15)
                        .blur(radius: 20)

                    // App icon rounded rect
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Color.black)
                        .frame(width: 110, height: 110)
                        .shadow(color: Color(hex: "E85D04").opacity(0.25 + logoGlow * 0.15),
                                radius: 20 + logoGlow * 8)

                    // Logo içeriği — "TS" + yüz silueti
                    TSLogoMark()
                        .frame(width: 110, height: 110)
                }
                .scaleEffect(logoScale)
                .opacity(logoOpacity)

                // ── Uygulama adı ────────────────────────────
                VStack(spacing: 6) {
                    Text(lz("talent_source"))
                        .font(.system(size: 26, weight: .bold, design: .default))
                        .foregroundColor(.white)
                        .tracking(1)

                    Text(lz("casting_platform"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Color(hex: "E85D04"))
                        .tracking(3)
                        .textCase(.uppercase)
                }
                .opacity(textOpacity)
                .offset(y: textOffset)

                Spacer()

                // ── Yükleniyor noktaları ───────────────────
                HStack(spacing: 8) {
                    ForEach(0..<dotCount, id: \.self) { i in
                        Circle()
                            .fill(Color(hex: "E85D04").opacity(dotPhase == i ? 1.0 : 0.25))
                            .frame(width: 7, height: 7)
                            .scaleEffect(dotPhase == i ? 1.3 : 1.0)
                            .animation(.easeInOut(duration: 0.3), value: dotPhase)
                    }
                }
                .opacity(textOpacity)
                .padding(.bottom, 52)
            }
        }
        .opacity(exitOpacity)
        .onAppear { startAnimations() }
        .onReceive(dotTimer) { _ in
            dotPhase = (dotPhase + 1) % dotCount
        }
    }

    // MARK: - Animasyon sekansı

    private func startAnimations() {
        // 1. Logo içeri gelir (scale + fade)
        withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
            logoScale   = 1.0
            logoOpacity = 1.0
        }

        // 2. Glow pulsu
        withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
            logoGlow = 1.0
        }

        // 3. Metin + noktalar yukarı gelir
        withAnimation(.easeOut(duration: 0.5).delay(0.45)) {
            textOpacity = 1.0
            textOffset  = 0
        }

        // 4. Toplam süre: ~2.2s sonra çıkış
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            dotTimer.upstream.connect().cancel()
            withAnimation(.easeInOut(duration: 0.45)) {
                exitOpacity = 0.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                onFinished()
            }
        }
    }
}

// MARK: - TS Logo Mark (app icon'u SwiftUI ile yeniden çizer)

private struct TSLogoMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.black)

            // T harfi
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 58, height: 11)
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 13, height: 34)
            }
            .offset(x: -14, y: -4)

            // S + yüz silueti (basitleştirilmiş)
            Text("S")
                .font(.system(size: 64, weight: .black, design: .rounded))
                .foregroundColor(.white)
                .offset(x: 14, y: 4)

            // Yüz silueti maskesi
            FaceSilhouette()
                .fill(Color.black)
                .frame(width: 26, height: 38)
                .offset(x: 10, y: 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - Yüz silueti şekli (S içindeki negatif alan)

private struct FaceSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        // Basit bir profil silueti
        p.move(to:    CGPoint(x: w * 0.55, y: 0))
        p.addCurve(to: CGPoint(x: w * 0.85, y: h * 0.30),
                   control1: CGPoint(x: w * 0.90, y: 0),
                   control2: CGPoint(x: w * 0.90, y: h * 0.15))
        p.addCurve(to: CGPoint(x: w * 0.70, y: h * 0.55),
                   control1: CGPoint(x: w * 0.80, y: h * 0.42),
                   control2: CGPoint(x: w * 0.78, y: h * 0.50))
        p.addCurve(to: CGPoint(x: w * 0.60, y: h * 0.85),
                   control1: CGPoint(x: w * 0.62, y: h * 0.62),
                   control2: CGPoint(x: w * 0.60, y: h * 0.72))
        p.addLine(to: CGPoint(x: w * 0.20, y: h))
        p.addLine(to: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: 0))
        p.closeSubpath()
        return p
    }
}

// MARK: - Preview

#Preview {
    SplashScreenView { }
}
