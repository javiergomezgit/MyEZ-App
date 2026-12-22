//
//  AppDelegate.swift
//  My EZ
//
//  Created by Javier Gomez on 8/9/17.
//  Copyright © 2017 JDev. All rights reserved.
//

import UIKit
import SwiftUI
import Firebase
import FirebaseAuth
//import FirebaseInstanceID
import FirebaseMessaging
import UserNotifications

import IQKeyboardManagerSwift

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    lazy var appState = AppState()
    var window: UIWindow?
    static var deviceIDToken = String()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        FirebaseApp.configure()
        // Set delegates once
        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self

        // Request notification permission — single code path
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, error in
            if let error = error {
                print("Notification auth error: \(error)")
                return
            }
            guard granted else {
                print("Notification permission not granted")
                return
            }
            DispatchQueue.main.async {
                application.registerForRemoteNotifications()
            }
        }

        setColorBars()
        IQKeyboardManager.shared.isEnabled = true

        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { _ in
            guard let uid = UserDefaults.standard.string(forKey: "firebaseUID"), !uid.isEmpty else { return }
            Database.database().reference()
                .child("users").child(uid).child("activeAt")
                .setValue(Int(Date().timeIntervalSince1970))
        }

        return true
    }

    func setColorBars() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(AppColors.surfacePrimary)
        appearance.shadowColor = UIColor(AppColors.borderSubtle)

        let normalColor = UIColor(AppColors.textMuted)
        let selectedColor = UIColor(AppColors.buttonBlueEnd)
        appearance.stackedLayoutAppearance.normal.iconColor = normalColor
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: normalColor]
        appearance.stackedLayoutAppearance.selected.iconColor = selectedColor
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: selectedColor]

        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        UITabBar.appearance().tintColor = selectedColor
        UITabBar.appearance().unselectedItemTintColor = normalColor
        UITabBar.appearance().layer.borderColor = UIColor.clear.cgColor
        UITabBar.appearance().layer.borderWidth = 0.5
        UITabBar.appearance().clipsToBounds = true
    }

    func application(_ application: UIApplication,
                     didReceiveRemoteNotification notification: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        // Let Firebase Auth handle silent push notifications first
        if Auth.auth().canHandleNotification(notification) {
            completionHandler(.noData)
            return
        }
        // Handle app-specific notifications
        if let payload = notification as? [String: Any] {
            print("Remote notification payload: \(payload)")
            if let identifier = payload["identifier"] as? String {
                print("Notification identifier: \(identifier)")
            }
        }
        completionHandler(.newData)
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // Pass APNs token to FCM
        Messaging.messaging().apnsToken = deviceToken

        #if DEBUG
        Auth.auth().setAPNSToken(deviceToken, type: .sandbox)
        #else
        Auth.auth().setAPNSToken(deviceToken, type: .prod)
        #endif
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        print("Firebase registration token: \(fcmToken)")
        AppDelegate.deviceIDToken = fcmToken
        NotificationCenter.default.post(
            name: Notification.Name("FCMToken"),
            object: nil,
            userInfo: ["token": fcmToken]
        )
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("Failed to register for remote notifications: \(error)")
    }
}

@main
struct MyEZApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView(appState: appDelegate.appState)
        }
    }
}

struct RootTabView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        ZStack(alignment: .bottom) {
            tabContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppColors.backgroundBottom.ignoresSafeArea())

            CustomTabBar(selectedTab: $appState.selectedTab)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .environmentObject(appState)
    }

    @ViewBuilder
    private var tabContent: some View {
        // Every tab here is Firebase-backed and gated on a real session; a guest gets a
        // sign-in prompt rather than "Permission Denied". Contact used to be the exception
        // and lives behind a button on Profile now — see the Contact floating-button work.
        //
        // No tab is padded here: every screen sets its own 20pt gutter, so cards are the same
        // width throughout. Padding a tab here as well double-padded it to 40.
        switch appState.selectedTab {
        case .browse:
            if appState.hasFirebaseSession {
                NavigationStack { BrowseView() }
            } else {
                guestPrompt(for: "the shop")
            }
        case .deals:
            if appState.hasFirebaseSession {
                NavigationStack { DealsView() }
            } else {
                guestPrompt(for: "deals and points")
            }
        case .myez:
            if appState.hasFirebaseSession {
                NavigationStack { MyEZView() }
            } else {
                guestPrompt(for: "your equipment")
            }
        case .game:
            if appState.hasFirebaseSession {
                NavigationStack { GameHubView() }
            } else {
                guestPrompt(for: "the game")
            }
        case .profile:
            if appState.hasFirebaseSession {
                NavigationStack { ProfileView(appState: appState) }
            } else {
                guestPrompt(for: "your profile")
            }
        }
    }

    private func guestPrompt(for feature: String) -> some View {
        SignInRequiredView(feature: feature) { appState.leaveGuestMode() }
    }
}

struct PlaceholderView: View {
    let title: String

    var body: some View {
        ZStack {
            AppColors.dark.ignoresSafeArea()
            Text(title)
                .font(.title2)
                .foregroundColor(AppColors.light)
        }
        .navigationTitle(title)
    }
}

enum RootTab: String {
    case browse
    case deals
    case myez
    case game
    case profile
}

struct CustomTabBar: View {
    /// Shared so the browser can reserve the same amount of scrollable space beneath its page.
    static let barHeight: CGFloat = 75

    @Binding var selectedTab: RootTab
    @Environment(\.colorSchemeContrast) private var contrast
    private var barHeight: CGFloat { Self.barHeight }

    var body: some View {
        ZStack {
            AppColors.surfacePrimary
                .ignoresSafeArea(edges: .bottom)
                .overlay(
                    Rectangle()
                        .frame(height: contrast == .increased ? 1 : 0.5)
                        .foregroundColor(AppColors.borderSubtle),
                    alignment: .top
                )

            HStack(spacing: 22) {
                TabBarButton(systemImage: "bag", tab: .browse, selectedTab: $selectedTab)
                TabBarButton(systemImage: "tag", tab: .deals, selectedTab: $selectedTab)
                MyEZTabButton(selectedTab: $selectedTab)
                TabBarButton(systemImage: "gamecontroller", tab: .game, selectedTab: $selectedTab)
                TabBarButton(systemImage: "person", tab: .profile, selectedTab: $selectedTab)
            }
            .padding(.horizontal, 10)
            .frame(height: barHeight)
        }
        .frame(height: barHeight)
    }
}

struct TabBarButton: View {
    let systemImage: String
    let tab: RootTab
    @Binding var selectedTab: RootTab
    private var isSelected: Bool { selectedTab == tab }

    var body: some View {
        Button {
            selectedTab = tab
        } label: {
            ZStack {
                if isSelected {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [AppColors.sceneBlueGlow.opacity(0.95), AppColors.secondary.opacity(0.8)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 54, height: 40)
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )
                        .highContrastEdge(Capsule())
                }
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundColor(isSelected ? .white : AppColors.textSecondary)
            }
            .frame(width: 58, height: 50)
        }
        .buttonStyle(.plain)
    }
}

struct MyEZTabButton: View {
    @Binding var selectedTab: RootTab
    private var isSelected: Bool { selectedTab == .myez }
    private let baseSize: CGFloat = 54

    var body: some View {
        Button {
            selectedTab = .myez
        } label: {
            ZStack {
                if isSelected {
                    Circle()
                        .fill(AppColors.accentRed)
                        .frame(width: baseSize, height: baseSize)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )
                        .highContrastEdge(Circle())
                } else {
                    Circle()
                        .fill(AppColors.surfacePrimary)
                        .overlay(
                            Circle()
                                .stroke(AppColors.borderSubtle, lineWidth: 1)
                        )
                        .frame(width: baseSize, height: baseSize)
                }
                Image("logo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 29, height: 29)
                    .foregroundColor(isSelected ? .white : AppColors.logoTint)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("MyEZ")
    }
}
