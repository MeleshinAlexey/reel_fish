import SwiftUI

@main
struct reel_splashApp: App {
    @StateObject private var playerStats = PlayerStats()
    @State private var isLoading = true      // ← состояние загрузки

    var body: some Scene {
        WindowGroup {
            ZStack {
                if isLoading {
                    LoadingView()            // ← твой экран загрузки
                } else {
                    MainMenuView()           // ← твое главное меню
                }
            }
            .environmentObject(playerStats)  // один общий объект на всё приложение
            .onAppear {
                // Имитация короткой загрузки (можешь убрать или изменить время)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    isLoading = false
                }
            }
        }
    }
}
