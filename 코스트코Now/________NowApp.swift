//
//  ________NowApp.swift
//  코스트코Now
//
//  Created by margarine on 6/27/26.
//

import SwiftUI

@main
struct ________NowApp: App {
    @StateObject private var estimator = CrowdEstimator()
    @State private var showOnboarding = false

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(estimator)
                .onAppear {
                    showOnboarding = estimator.needsOnboarding
                }
                .fullScreenCover(isPresented: $showOnboarding) {
                    OnboardingView(estimator: estimator)
                }
                .onChange(of: estimator.selectedStore?.id) { _, id in
                    showOnboarding = id == nil
                    if id != nil {
                        estimator.refresh()
                    }
                }
        }
    }
}
