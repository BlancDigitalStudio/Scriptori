import SwiftUI
import UIKit
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

@main
struct ScriptoriApp: App {
    @State private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if canImport(FirebaseCore)
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
        #endif
        _model = State(initialValue: AppModel())
        Self.useJourneyTypefaceInBars()
    }

    /// The navigation and tab bars are UIKit's, out of reach of SwiftUI's `fontDesign`: set them
    /// in the same serif as the rest of the app.
    private static func useJourneyTypefaceInBars() {
        func serif(_ style: UIFont.TextStyle, bold: Bool) -> UIFont {
            var descriptor = UIFont.preferredFont(forTextStyle: style).fontDescriptor
            descriptor = descriptor.withDesign(.serif) ?? descriptor
            if bold { descriptor = descriptor.withSymbolicTraits(.traitBold) ?? descriptor }
            return UIFont(descriptor: descriptor, size: 0)
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: serif(.largeTitle, bold: true)]
        bar.titleTextAttributes = [.font: serif(.headline, bold: true)]
        UITabBarItem.appearance().setTitleTextAttributes([.font: serif(.caption2, bold: false)], for: .normal)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await model.bootstrap() }
                #if canImport(GoogleSignIn)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
                #endif
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await model.handleBecameActive() }
            case .background: Task { await model.handleEnteredBackground() }
            default: break
            }
        }
    }
}
