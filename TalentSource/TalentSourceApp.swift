// TalentSourceApp.swift
import SwiftUI
import Firebase

// AppDelegate configures Firebase before SwiftUI initializes any @StateObject
class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseApp.configure()
        Task { @MainActor in
            // Session restore handled by AuthViewModel.restoreFirebaseSession() with retry UI
            // StoreKit + entitlement
            PurchaseManager.shared.start()
            await EntitlementManager.shared.refreshOnLaunch()
            await EntitlementManager.shared.fetchFromFirestore()
            // Talent profili Firestore'dan yükle
            await ProfileStore.shared.loadFromFirestore()
        }
        return true
    }
}

@main
struct TalentSourceApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    // These are lightweight — only UserDefaults reads in init
    @StateObject private var authVM      = AuthViewModel()
    @StateObject private var settings    = AppSettings()
    @StateObject private var localization = LocalizationManager.shared

    @State private var contentReady = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(hex: "0D0D0D").ignoresSafeArea()

                if contentReady {
                    ContentView()
                        .environmentObject(authVM)
                        .environmentObject(settings)
                        .environmentObject(localization)
                        .environmentObject(PaymentService.shared)
                        .environmentObject(EntitlementManager.shared)
                        .environmentObject(FollowService.shared)
                        .preferredColorScheme(settings.theme.colorScheme)
                        .environment(\.locale, settings.appLocale)
                        .id(localization.currentLanguage.rawValue)
                        .transition(.opacity)
                }

                SplashScreenView {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        contentReady = true
                    }
                }
                .zIndex(1)
            }
            .animation(.easeInOut(duration: 0.3), value: contentReady)
        }
    }
}
