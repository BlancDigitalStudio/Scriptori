import Foundation
import Testing
@testable import ScriptoriKit

struct ProfileDecodingTests {
    /// An account written by an older or newer build must still be read, never treated as absent.
    @Test func profileWithMissingAndUnknownFieldsStillDecodes() throws {
        let json = """
        {"id": "abc", "authProvider": "someFutureProvider", "totalChaptersRead": 12,
         "streak": {"current": 4, "longest": 9},
         "onboarding": {"intent": "notARealIntent", "bookID": "JHN"}}
        """
        let profile = try JSONDecoder().decode(UserProfile.self, from: Data(json.utf8))
        #expect(profile.id == "abc")
        #expect(profile.totalChaptersRead == 12)
        #expect(profile.streak.current == 4)
        #expect(profile.streak.longest == 9)
        #expect(profile.streak.recentDays.isEmpty)
        #expect(profile.authProvider == .email)
        #expect(profile.subscription == .free)
    }

    @Test func roundTripKeepsEveryField() throws {
        var plan = PlanProgress()
        plan.position = 3
        let original = UserProfile(id: "u1", displayName: "R", authProvider: .apple,
                                   streak: StreakState(current: 2, longest: 5), totalChaptersRead: 7,
                                   plan: plan, onboarding: OnboardingAnswers(bookID: "PHP"))
        let decoded = try JSONDecoder().decode(UserProfile.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
    }

    @Test func profileWithoutIDFails() {
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(UserProfile.self, from: Data(#"{"totalChaptersRead": 1}"#.utf8))
        }
    }
}
