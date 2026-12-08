# Scriptori — Architecture & Implementation Plan

Scriptori turns doomscrolling into **bloomscrolling**: a full-screen vertical feed that walks the
reader through one Bible chapter per day, ending with a short guided reflection that completes the
day and grows a streak.

## 1. Repository layout

```
Scriptori.xcodeproj          iOS app project (Swift 6, iOS 17+, iPhone)
Scriptori/                   App target (folder-synchronized: new files are picked up automatically)
  App/                       ScriptoriApp entry, AppModel (routing + orchestration), RootView
  DesignSystem/              Palettes, typography, shared components (Chip, FlowLayout, StreakBadge)
  Features/
    Feed/                    ScriptoriFeedView, VerseCardView, intro/themes/main ideas/checkpoint/reflection cards, version menu, 1–3 picker
    Reflection/              ReflectionView (feeling + takeaway, both required → one question; new or edit), CompletionCelebrationView
    Library/                 BookCard, BookLibraryView, BookPreviewView, book-choice screens
    Onboarding/              Intent quiz → recommended books + library → plan → reading cue → pace
    Paywall/                 PaywallView (trial, Monthly/Annual toggle, Save 20% badge)
    Auth/                    SignInView (Apple, Google, email)
    Journal/ Profile/ Share/
  Services/                  Platform services: StoreKit 2, Auth, Firestore sync, notifications,
                             ambient audio, haptics
ScriptoriKit/                Swift package with all platform-independent logic + unit tests
  Sources/ScriptoriKit/
    Models/                  BibleBook, BibleChapter, ChapterTheme, ReflectionEntry, UserProfile, OnboardingAnswers…
    Services/                StreakEngine, VersePaginator, ChapterSession, ChapterCompletionService
    Persistence/             LocalStore (offline-first JSON store)
    Content/                 BundledContentLibrary (per-book loading, guide or fallback reflection)
    Resources/               Books.json (catalog), Bible/{KJV,ASV,WEB,YLT}/<BOOK>.json (text), Guides/<BOOK>.json (study guides)
scripts/build_bible_from_pdf.py  Regenerates Bible/* word for word from bible_versions/public_domain/*.pdf
scripts/build_guides.py      Regenerates Guides/* from study_guide/*.json (finds each theme's verse number)
scripts/build_bible.py       Regenerates Books.json (the catalog)
Config/                      Info.plist additions, entitlements, Scriptori.storekit (local IAP testing)
```

Why a package? Streaks, pagination and completion rules are the heart of the product and must be
correct across time zones, month boundaries and edge cases. Keeping them in a UI-free package makes
them testable in milliseconds (`swift test`) and portable to a server or a Kotlin port.

## 2. Architecture

MVVM with the Observation framework (`@Observable`, `@MainActor`):

| Layer | Types | Responsibility |
| --- | --- | --- |
| Views | `ScriptoriFeedView`, `ReflectionView`, `PaywallView`… | Render state, forward intents |
| App model | `AppModel` | Routing (`launching → signIn → onboarding → subscriptionLocked/paywall → main`), wiring services, completion transaction |
| Feature model | `ChapterSession` | Feed items, 1–3 regrouping, focus/anchor, marked verses and checkpoint notes, progress persistence |
| Domain services (pure) | `StreakEngine`, `VersePaginator`, `ChapterCompletionService`, `DailyReadingResolver`, `BookRecommender` | Business rules; no side effects |
| Platform services | `SubscriptionService`, `AuthService`, `ProfileSyncing`, `NotificationScheduler`, `AmbientAudioService`, `Haptics` | Talk to Apple frameworks / backend |
| Persistence | `LocalStore` actor | Offline-first JSON files per user (file protection: complete) |

Data flow for completing a day:

1. The feed's last card shows a one-tap feeling check-in (the chapter's `feelingOptions`), which opens `ReflectionView`.
2. On submit, `AppModel.submitReflection` calls `ChapterCompletionService.complete(...)`. It checks that
   every verse card was seen and the reflection passes (feeling selected and at least one question
   answered), then returns an updated `UserProfile` with the new streak, totals and plan position.
3. `AppModel` saves the result locally, re-plans reminders, plays haptics, shows the celebration, and
   pushes to Firestore in the background. If the push fails, the entry stays `pending` and is retried on
   the next sign-in.

## 3. Core rules

**Sign-in first.** Anyone signed out (first launch or after signing out) sees Create account / Log in.
An email/password account must confirm its address first: Firebase emails a link (`sendEmailVerification`),
and until `isEmailVerified` is true the app shows `VerifyEmailView` and loads nothing for the account.
Apple and Google accounts arrive already verified by the provider.
Onboarding follows the account, not the device: a profile with no `onboarding` answers and no
`plan.bookID` goes through it right after sign-in, and an account that already onboarded goes straight
to the app on any device.

**Onboarding.** Two intent questions (why you're here, how familiar you are with the Bible) feed
`BookRecommender`, which ranks books from `Books.json` by matching `intents` and comfort `level`.
The reader picks a recommended book or browses all 66, sees a "Your plan" summary, ties reading to an
everyday cue (which the daily reminder quotes), and chooses verses per card. Answers are stored on
the profile as `onboarding`.

**Daily chapter.** The reader reads one book, one chapter a day, in order. `DailyReadingResolver`
serves chapter `position + 1` of `plan.bookID`. After completion, the same chapter stays on screen
(as "completed") until the next local day, then the next chapter is served. When the book is finished
the Today tab offers the next book. Readers switch books by tapping the chapter title on the Today tab
or from Profile → Your book; the chosen book opens on the Today tab ready to read right away, resuming
where they left off if they'd started it before (`plan.savedPositions`). Finishing a chapter of the
new book on a day that's already complete counts toward chapters read but doesn't grow the streak
twice. Profiles without a `bookID` (including ones from the old fixed plan) are sent to the book picker.

**Progress comes from check-ins.** Every completed chapter produces one journal entry, so
`ReadingHistory` (built from the reflections) is the source of truth for what's been read. On sign-in
`PlanProgress.reconcile(with:books:)` corrects the counters against it: each book resumes on its first
chapter without a check-in, and the current book is the one with the most recent check-in unless the
reader picked a book after it (`plan.bookChosenAt`). The Chapters tab and Profile → Your books read the
same history.

**Reading a book again.** Choosing a finished book (including the one just finished) restarts it at
chapter 1. A chapter can then have several check-ins: the Chapters tab shows its latest date and sorts
newest-read first, and the Journal tab groups a chapter's entries under one row. History splits a book's
check-ins into rounds (a repeat after every chapter was done starts a new round), so Profile → Your books
counts the current round and `reconcile` keeps a reread's place across relaunches.

**Quitting mid check-in.** The check-in sheet records that it is open (`scriptori.openCheckIn.<user>`);
closing it clears the record, quitting doesn't. On launch Today reopens the sheet from the saved draft,
on the first unanswered question.

**Themes and guides.** Each chapter with a study guide (every book except Genesis, Exodus and
Leviticus) shows three cards before the verses: an *intro* card (the guide's `intro` sentence, a chip
per theme title, testament, number of chapters, verse count, version and a sample verse), a *themes*
card (each theme's title and description, with the verse it is about; a theme without a description
shows no text and no verse, and a theme about a verse an earlier theme already covers shows only
"v. N") and a *main ideas* card (`mainIdeas`). The reflection copies the guide too: "How do you
feel?" lists `feelingOptions`, "Key takeaway" lists `keyTakeaways` (pick up to 2), Continue stays
disabled until both are chosen, and the single question is `reflectionQuestion`. Chapters without a
guide get the book's blurb and themes on the intro card and a general fallback reflection.

**Bible versions.** The reader picks KJV, ASV, WEB or YLT during onboarding, and can change it from
the pill in the Today header or in Settings. The choice is `ReadingPreferences.translation`; switching
re-renders the open chapter in place (`ChapterSession.replaceText`), keeping the card, marks and notes.
Verses a version leaves out of its main text are skipped and keep their numbers.

**Long chapters.** Readers can mark verses (bookmark button or double-tap). Chapters over 40 verses get
a checkpoint card roughly every 30 verses with a recap of marked verses and an optional note. While
reflecting, marked verses and notes are shown as tappable quotes, a Re-read sheet shows the whole
chapter, and verses cited by a question ("Verse 8…") appear inline.

**Verse notes.** Every verse card has an "Add a note…" field under it. Notes are stored in
`ChapterProgress.verseNotes` (keyed by verse, so they survive regrouping) and copied into
`ReflectionEntry.verseNotes`. While reflecting they appear in a **Notes** section above the
highlights, together with checkpoint notes, and the Journal entry lists them under "Your notes".

**Bookmarks.** The Bookmarks tab lists books, then the chapters with saved verses (opening one
lists its verses, with "Read chapter" to reread it), like Chapters
(`Bookmarks` unions journal highlights with the live marks on today's chapter). Saved verses also
show a bookmark icon in the Chapters reader, in both single-card and all-verses modes.

**Quoting into an answer.** A tapped verse or note goes on its own line at the cursor in the answer
box (`AnswerInsertion`; the cursor comes from `TextEditor`'s selection on iOS 18+, older systems append
at the end), and anything after the cursor moves to the next line.

**Weekly recap.** The first time the app opens on a Saturday, the last day of the Sunday-to-Saturday
week, `WeeklyRecapView` shows the week's days read, chapters, streak, saved verses, most common feeling,
top takeaways and one verse the reader saved. It ends on a reason to read today ("Read Philippians 3
today to make it 5 of 7 days"). It is skipped while a check-in is being resumed, shown at most once a
day (`scriptori.weeklyRecapShown.<userID>`), and can be reopened from Profile → This week.

**Editing reflections.** Entries can be edited from the Journal, or from the Today tab while it's still
the same day. Edits set `updatedAt` and re-sync; they never change the streak or plan. When local and
remote copies differ, the most recently modified one wins.

**Verse grouping (1–3).** `VersePaginator` splits a chapter into cards whose id is their first verse.
`ChapterSession` stores the reader's *anchor verse* (the first verse of the card they last swiped to).
Regrouping re-paginates around that anchor, so going 1 → 3 → 1 lands back on the exact verse. The
choice is saved as the user's default; values saved under the old 1–5 range are clamped to 3.

**Streaks + Streak Repair.** `StreakEngine` is keyed on local `DayKey`s:
- Completing on consecutive days extends the streak; completing twice in a day is a no-op.
- If exactly one day was missed, the streak is *repairable* until `graceHours` (default 24) after the
  missed day ended, i.e. through the end of the following day. There is no limit on how often this
  can be used.
- Milestones at 3, 7, 14, 30, 50, 100, 200, 365 days trigger confetti and a triple haptic.

**Subscriptions.** StoreKit 2: one group, `com.scriptori.premium.monthly` and
`com.scriptori.premium.annual`, each with a 3-day free introductory offer. The annual price is set at
~20% below 12 × monthly (sample: $4.99/mo and $47.99/yr). The "Save N%" badge is computed from live
prices. Access is decided from `Transaction.currentEntitlements`. A hard paywall appears after
sign-in and onboarding, and again whenever entitlement lapses (for example, when a trial expires
without converting). A local notification goes out 24 hours before a trial ends.

**One account per subscription.** A subscription is bought by an Apple ID but locked to the Scriptori
account that bought it (`SubscriptionOwnership`), identified by the transaction's `appAccountToken`.
The purchase carries that token, so every device on the Apple ID reaches the same answer with no
backend. If someone signs out and signs in with a different account on the same Apple ID, that account
sees `SubscriptionLockedView` straight after sign-in (before onboarding, the paywall or the app) and
can only sign out. Sign-up is closed the same way: tapping Create account first checks
`AppModel.subscriptionBlocksNewAccounts()` and creates nothing while a locked plan exists. If its
owner is still renewing, it shows that screen (with Log In / Back). If they have cancelled, the plan
only has paid time left, so it opens a waiting screen straight away (`PaywallView(blockedUntil:)`):
the headline says the Apple ID already has Scriptori on another account and until when, the benefits
stay, and the only actions are "Log in to that account" and "Remind me when it ends" (a one-off
local notification, `scriptori.plan.available`, a timer set for 10 seconds after the plan's real end,
because calendar triggers only fire at the start of a minute; presented even while the app is open). No prices, trial or purchase button. A second account that logs in
while the plan is cancelled gets the same screen (the red banner paywall is gone): its first button
has Sign Out at the top left and an X at the top right, both of which sign out to the start of
the sign-in screen, and the reminder says the reader can subscribe rather than
create an account, and when the plan ends the screen turns into the regular paywall by itself. Apple and Google only
reveal that an account is new after Firebase has created it, so on either button a brand-new account
is deleted again on the spot (`AuthError.newAccountBlocked`) and the same screen is shown. Two exceptions are open to whichever account
is signed in: purchases with no token
(offer codes redeemed in the App Store, Family Sharing), and purchases by an account that was deleted
on this device (`scriptori.releasedSubscriptionPurchasers`), so a subscription that is still billing
isn't stranded. The release is device-local: on other devices a deleted account's subscription stays
locked until it lapses. The token is derived from the account ID, so account IDs must stay stable.

## 3a. Backend & billing decisions

- **Backend: Firebase** (Auth, Firestore, Cloud Functions; later Cloud Messaging, Crashlytics,
  Analytics, Remote Config). Chosen over Supabase for built-in offline sync in the native SDKs and
  the all-in-one mobile tooling.
- **No RevenueCat.** Users are expected to stay on one platform, so a shared cross-store entitlement
  isn't needed.
- **iOS billing:**
  - *At launch:* StoreKit 2 with on-device verification only, as built. No server is required to
    unlock the app.
  - *With the Android work:* add a Cloud Function that receives **App Store Server Notifications v2**.
    It verifies Apple's signed payload with `@apple/app-store-server-library`, maps the purchase to
    the user via `appAccountToken`, and writes `users/{uid}.subscription`. This gives records and
    analytics only. The app keeps deciding access from StoreKit on the device, so a backend outage
    never locks out paying users.
  - Once the function owns `subscription`, stop the app from writing that field and deny client
    writes to it in Firestore security rules.
- **Android billing:** native Google Play Billing Library plus a Cloud Function. The function
  verifies purchases with the Play Developer API, acknowledges them within 3 days, consumes Real-time
  Developer Notifications (via Pub/Sub), and writes the same `users/{uid}.subscription` shape.

## 4. Data schema (Firestore)

```
users/{uid}                         UserProfile
  streak { current, longest, lastCompletedDay "YYYY-MM-DD", lastRepairDay, recentDays[] }
  totalChaptersRead, reflectionCount
  subscription { tier, isInTrial, expiresAt, willAutoRenew }   // mirrored; the store is source of truth, written by Cloud Functions once added (see 3a)
  preferences { versesPerCard, typeface, ambientSound, narration, remindersEnabled, reminderHour, reminderMinute }
  plan { planID, bookID, position, lastCompletedDay, lastCompletedChapterID, savedPositions{bookID: position} }
  onboarding { intent, familiarity, bookID, cue }
  chapterProgress { chapterID, day, anchorVerse, furthestVerse, reachedReflection, completedAt,
                    markedVerses[], notes{verse: text}, updatedAt }   // position and bookmarks in the current chapter; newest `updatedAt` wins across devices
  reflectionDraft { ...ReflectionEntry }                         // an unfinished check-in for that chapter; removed once it is submitted
users/{uid}/reflections/{uuid}      ReflectionEntry
  chapterID, chapterReference, day, createdAt, updatedAt, mood, takeaways[], highlights[],
  answers[{questionID, prompt, choice, text}],
  modifiedAt                                                     // server timestamp of the last write; see "Keeping Firestore reads and writes down"
```

**Keeping Firestore reads and writes down.** Firestore bills a read per document a query returns and a write
per write call, so the sync is built around not repeating either:

- *Journal reads.* Each entry is stamped with `modifiedAt` by the server (`FieldValue.serverTimestamp()`),
  not the device's clock, so an entry written offline hours ago still lands after every other device's
  cursor. A device keeps the latest `modifiedAt` it holds (`ReflectionEntry.syncCursor(of:)`) and both its
  launch fetch and its listener ask only for entries after it. Entries are never deleted one at a time, so
  nothing is missed. Entries from before the field existed have none: a device with no cursor makes one
  full fetch, which also stamps those entries (`FirestoreSync.stampUnstamped`). An older build that rewrites
  an entry drops the field, hiding it from cursor queries until a device with no cursor runs a full fetch.
- *No fetch on returning to the app.* The listeners stay attached and catch up on their own.
- *One read of `users/{uid}`* at launch gives the profile and the reading position (`fetchAccount`); a
  change from another device (`accountUpdates`) carries both too.
- *Writes.* The reading position and an unfinished check-in are sent at most every 30 seconds
  (`PushThrottle`) and at once when the app goes to the background. The local copy is saved on every
  change. Finishing a chapter sends the profile, position, draft removal and set-aside chapters as one
  write (`AccountChanges`), and launch only sends the profile when it differs from the account's copy.

Suggested security rules: `allow read, write: if request.auth.uid == uid;` on both paths. Once
Cloud Functions write `subscription`, add a rule that rejects client writes touching that field.
Completion validation can move to a Cloud Function later if streak tampering becomes a concern.

## 5. Setup

1. Open `Scriptori.xcodeproj` and set your Team and bundle id (default `com.scriptori.app`).
2. Run the **Scriptori** scheme. It is preconfigured with `Config/Scriptori.storekit`, so purchases
   and the 3-day trial work in the simulator without App Store Connect. (If Xcode doesn't pick up the
   file, choose it under *Edit Scheme → Run → Options → StoreKit Configuration*.)
3. Debug shortcuts: launch arguments `-demo` (go straight to the feed as a guest) and `-demo-paywall`.
   The paywall and sign-in screens also show debug-only skip/guest buttons.
   `-day-offset N` moves the app's calendar day N days ahead (negative goes back) to test the next
   chapter, streaks and Streak Repair without changing the Mac's clock; it's listed, unticked, under
   *Edit Scheme → Run → Arguments*. A run from Xcode without it uses the real date; only a launch
   from the home screen remembers the last offset. Subscriptions and sync timestamps stay on the real clock.
4. Run logic tests with `cd ScriptoriKit && swift test`, or the ScriptoriKit scheme in Xcode.

### Enabling Firebase (Google + email sign-in, cloud sync)

The Firebase integration is compiled only when the SDKs are linked (`#if canImport(...)`). Without
it, the app runs fully local: Sign in with Apple works natively, and email/guest sign-in work in
Debug.

1. File → Add Package Dependencies: `https://github.com/firebase/firebase-ios-sdk` (add
   `FirebaseAuth`, `FirebaseFirestore`) and `https://github.com/google/GoogleSignIn-iOS` (`GoogleSignIn`).
2. Add `GoogleService-Info.plist` to `Scriptori/` (it's git-ignored).
3. Add the `REVERSED_CLIENT_ID` URL scheme for Google Sign-In.
4. Enable Apple, Google and Email/Password providers in the Firebase console.

### App Store Connect

Create the subscription group and both products with the same ids, attach a 3-day free-trial
introductory offer to each, enable Sign in with Apple, and replace the Terms/Privacy URLs in
`PaywallView`.

### Optional assets and IDs

- No audio assets are needed: the soft rain, waves and wind ambient modes are generated
  procedurally, and a verse card's Listen button reads it aloud with `AVSpeechSynthesizer`
  (tap again to stop).
- Set `facebookAppID` in `ShareCardSheet` to enable direct "Share to Instagram Stories". The system
  share sheet works without it.

## 6. Content

Four public-domain Bibles (KJV, ASV, WEB, YLT; 66 books each) are bundled as one JSON file per book in
`Resources/Bible/<VERSION>/`, extracted word for word from `bible_versions/public_domain/*.pdf` by
`scripts/build_bible_from_pdf.py`. `Books.json` holds the catalog (category, blurb, themes,
onboarding intents, reading level, minutes per day).

Study guides live in `Resources/Guides/<BOOK>.json`, keyed by chapter id, generated by
`scripts/build_guides.py` from `study_guide/*.json`. Each has `intro`, `themes` (`title`, `summary`,
`keyVerse`), `mainIdeas`, `feelingOptions`, `keyTakeaways` and `reflectionQuestion`, copied
verbatim. The study guide doesn't record which verse a theme is about, so `keyVerse` is found by
matching the description against the verse text (a heuristic; a few weak matches are left without
a verse: run `build_guides.py --report`). Genesis, Exodus and Leviticus have no study guide yet.
To scale:
- Replace `BundledContentLibrary` with a remote `BibleContentProviding` (for example, API.Bible for
  licensed translations such as NIV/ESV).
- Author reflections in a CMS (or Firestore `chapters/{id}`) so they can be updated without a release.
- Please proofread the bundled verses against your chosen source edition before shipping.

## 7. Android (planned)

Mirror the same architecture in Kotlin + Jetpack Compose: `VerticalPager` for the feed, a Kotlin port
of `ScriptoriKit` (the rules are deliberately pure and small), Firebase Auth/Firestore with the same
schema, native Google Play Billing with a verification Cloud Function (see 3a), WorkManager plus
notifications for reminders, and `VibrationEffect` for haptics. Keeping the Firestore schema and
product ids identical means a user who switches platforms keeps their streak and reflections; they
would need to subscribe again in the new store.

## 8. Roadmap

1. **MVP (this codebase):** feed, regrouping, reflections, streaks + repair, StoreKit 2 paywall,
   Apple sign-in, reminders, ambient mode, share cards, journal.
2. **Firebase on:** add the SDKs and config, enable Google and email sign-in, turn on cloud sync, and
   add analytics (paywall views, trial starts, D1/D7 retention).
3. **Android + billing backend:** the Kotlin app with Play Billing; Cloud Functions for Play
   verification/RTDN and App Store Server Notifications v2; make `subscription` server-owned.
4. **Growth:** home-screen and lock-screen widgets (today's verse plus streak), Live Activity for
   Streak Repair, referral share links on Scriptori Cards, multiple reading plans, paywall A/B
   tests via Firebase Remote Config.
