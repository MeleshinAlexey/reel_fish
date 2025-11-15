//
//  LoadingView.swift
//  reel_splash
//
//  Created by Alexey Meleshin on 11/14/25.
//

import SwiftUI

struct LoadingView: View {
    var body: some View {
        ZStack {
            Image("LaunchScreenImage")
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()
        }
    }
}

#Preview {
    LoadingView()
}
