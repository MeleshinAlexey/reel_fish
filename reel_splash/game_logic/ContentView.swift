//
//  ContentView.swift
//  reel_splash
//
//  Created by Alexey Meleshin on 11/19/25.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var playerStats = PlayerStats()
    @State private var isLoading = true

    var body: some View {
        ZStack {
            if isLoading {
                LoadingView()
            } else {
                MainMenuView()
            }
        }
        .environmentObject(playerStats)
        .onAppear {
            // При первом запуске приложения — переводим всё в ландшафт
            OrientationManager.shared.forceLandscape()

            // Логика "фейковой" загрузки
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                isLoading = false
            }
        }
    }
}
