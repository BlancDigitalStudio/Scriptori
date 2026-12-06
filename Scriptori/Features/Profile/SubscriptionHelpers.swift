import ScriptoriKit
import SwiftUI

extension AppModel {
    /// Shows Apple's subscription management, calling `onFailure` if it couldn't be opened.
    func openManageSubscriptions(onFailure: @escaping @MainActor () -> Void) async {
        do {
            try await subscriptions.showManageSubscriptions()
        } catch {
            onFailure()
        }
    }
}

extension View {
    /// Explains where else to manage the subscription when Apple's sheet couldn't be opened.
    func manageSubscriptionsFailureAlert(isPresented: Binding<Bool>) -> some View {
        modifier(ManageSubscriptionsFailureAlert(isPresented: isPresented))
    }
}

private struct ManageSubscriptionsFailureAlert: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.openURL) private var openURL

    private let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    func body(content: Content) -> some View {
        content.alert("Couldn't open subscriptions", isPresented: $isPresented) {
            Button("Open App Store") { openURL(subscriptionsURL) }
            Button("OK", role: .cancel) {}
        } message: {
            Text("We couldn't open subscription management. You can also manage it in Settings › your name › Subscriptions.")
        }
    }
}
