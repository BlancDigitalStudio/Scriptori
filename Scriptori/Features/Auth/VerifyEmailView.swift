import SwiftUI

/// Shown after creating an email account, or logging in to one whose address isn't confirmed yet.
/// Firebase emails a link; the reader opens it, then comes back here. Nothing else is loaded for
/// the account until the address is confirmed.
struct VerifyEmailView: View {
    @Environment(AppModel.self) private var model

    @State private var isWorking = false
    @State private var helper: HelperMessage?

    /// Each message gets its own `id`, so one replacing another cross-fades, even when the words
    /// are the same: tapping again visibly answers the tap.
    private struct HelperMessage: Equatable {
        let id = UUID()
        let text: String
    }

    var body: some View {
        ZStack {
            PaletteBackground(palette: .meadow)
            VStack(spacing: 14) {
                Spacer()
                Image(systemName: "envelope.badge")
                    .font(.system(size: 48))
                    .symbolEffect(.pulse, options: .repeating)
                Text("Check your inbox").font(Typography.display(34))
                Text("We sent a confirmation link to \(model.auth.session?.email ?? "your email"). Open it, then come back here.")
                    .multilineTextAlignment(.center)
                    .opacity(0.75)
                    .padding(.horizontal, 24)
                Text("Nothing in your inbox? Check your spam folder.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .opacity(0.6)
                    .padding(.horizontal, 24)
                Spacer()

                Button("I've confirmed my email", action: checkNow)
                    .buttonStyle(PrimaryButtonStyle())

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let wait = model.auth.secondsUntilResendAllowed(at: context.date)
                    Button(wait > 0 ? "Resend in \(wait)s" : "Resend email", action: resend)
                        .buttonStyle(PrimaryButtonStyle(tint: .white.opacity(0.15), foreground: .white))
                        .disabled(wait > 0)
                }

                helperText

                Button("Use a different account") { model.signOut() }
                    .font(.footnote)
                    .opacity(0.7)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .disabled(isWorking)

            if isWorking { ProgressView().tint(.white).controlSize(.large) }
        }
        .foregroundStyle(.white)
    }

    /// Room for two lines is always kept, so a message appearing, changing or going never moves
    /// the buttons around it. A new message fades in as the old one fades out.
    private var helperText: some View {
        ZStack(alignment: .top) {
            if let helper {
                Text(helper.text)
                    .font(.footnote.bold())
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .id(helper.id)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .top)
        .animation(.easeInOut(duration: 0.3), value: helper)
    }

    private func checkNow() {
        perform {
            if try await model.confirmEmailVerified() == false {
                helper = HelperMessage(text: "Not confirmed yet. Open the link in the email, then tap here again.")
            }
        }
    }

    private func resend() {
        perform {
            try await model.auth.sendEmailVerification()
            helper = HelperMessage(text: "Sent a new link.")
        }
    }

    /// The message on screen stays until the next one is ready, so it is replaced in a single
    /// fade rather than disappearing for the length of the request.
    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await action()
            } catch {
                helper = HelperMessage(text: error.localizedDescription)
            }
        }
    }
}
