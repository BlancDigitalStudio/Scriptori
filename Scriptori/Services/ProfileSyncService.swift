import Foundation
import OSLog
import ScriptoriKit

let syncLog = Logger(subsystem: "Scriptori", category: "sync")
#if canImport(FirebaseFirestore)
import FirebaseCore
import FirebaseFirestore
#endif

/// Backend sync for the profile and reflection journal. The app is offline-first:
/// everything is written to `LocalStore` immediately and pushed here best-effort.
///
/// Firestore layout:
///   users/{uid}                      -> UserProfile, plus what the reader is in the middle of:
///                                       `chapterProgress` (ChapterProgress) and
///                                       `reflectionDraft` (ReflectionEntry, an unfinished check-in)
///   users/{uid}/reflections/{id}     -> ReflectionEntry, plus `modifiedAt`: the server's time
///                                       of its last write, which is how a device asks for only
///                                       the entries that changed since it last looked
/// What the account holds about the chapter the reader is in the middle of.
struct CloudReading: Sendable {
    var progress: ChapterProgress?
    var draft: ReflectionEntry?
    /// Unfinished chapters of books the reader switched away from, by chapter ID.
    var paused: [String: ChapterProgress] = [:]
    /// Their unfinished check-ins, by chapter ID.
    var pausedDrafts: [String: ReflectionEntry] = [:]
}

/// Everything held on the account's own document, from a single read of it.
struct CloudAccount: Sendable {
    /// `nil` when the document doesn't exist or isn't a readable profile.
    var profile: UserProfile?
    var reading: CloudReading
    /// Whether the account has a document at all. One that exists without a readable
    /// `profile` is not a new account: its data must not be replaced by a blank profile.
    var exists = false
}

/// Several changes to the account's own document, sent as one write (a billed write each
/// otherwise). Anything left `nil`/`false` is not touched.
struct AccountChanges: Sendable {
    var profile: UserProfile?
    var progress: ChapterProgress?
    /// The check-in was finished: its draft goes.
    var removesDraft = false
    var paused: [String: ChapterProgress]?
    var pausedDrafts: [String: ReflectionEntry]?
}

protocol ProfileSyncing: Sendable {
    /// The account's document, read once for both the profile and the reading position.
    func fetchAccount(userID: String) async throws -> CloudAccount
    func push(profile: UserProfile) async throws
    func push(_ changes: AccountChanges, userID: String) async throws
    /// Records what the store says this account is entitled to, without touching the rest of
    /// the profile: a device that is behind on reading must not overwrite it with every renewal.
    func push(subscription: SubscriptionState, userID: String) async throws
    func push(reflection: ReflectionEntry, userID: String) async throws
    /// The journal entries written since `cursor` (see `ReflectionEntry.syncCursor(of:)`), or
    /// all of them when it is `nil`.
    func fetchReflections(userID: String, since cursor: Date?) async throws -> [ReflectionEntry]
    /// The journal entries written since `cursor`, each time another device adds to or edits
    /// one. Each yield holds only entries that changed. Ends when cancelled.
    func reflectionUpdates(userID: String, since cursor: Date?) -> AsyncStream<[ReflectionEntry]>
    /// What the account holds, each time another device changes it. Ends when cancelled.
    func accountUpdates(userID: String) -> AsyncStream<CloudAccount>
    func push(progress: ChapterProgress, userID: String) async throws
    func push(paused: [String: ChapterProgress], userID: String) async throws
    func push(pausedDrafts: [String: ReflectionEntry], userID: String) async throws
    /// `nil` removes the draft: the check-in was finished.
    func push(draft: ReflectionEntry?, userID: String) async throws
    func deleteAll(userID: String) async throws
}

struct LocalOnlySync: ProfileSyncing {
    func fetchAccount(userID: String) async throws -> CloudAccount { CloudAccount(profile: nil, reading: CloudReading()) }
    func push(profile: UserProfile) async throws {}
    func push(_ changes: AccountChanges, userID: String) async throws {}
    func push(subscription: SubscriptionState, userID: String) async throws {}
    func push(reflection: ReflectionEntry, userID: String) async throws {}
    func fetchReflections(userID: String, since cursor: Date?) async throws -> [ReflectionEntry] { [] }
    func reflectionUpdates(userID: String, since cursor: Date?) -> AsyncStream<[ReflectionEntry]> { AsyncStream { $0.finish() } }
    func accountUpdates(userID: String) -> AsyncStream<CloudAccount> { AsyncStream { $0.finish() } }
    func push(progress: ChapterProgress, userID: String) async throws {}
    func push(paused: [String: ChapterProgress], userID: String) async throws {}
    func push(pausedDrafts: [String: ReflectionEntry], userID: String) async throws {}
    func push(draft: ReflectionEntry?, userID: String) async throws {}
    func deleteAll(userID: String) async throws {}
}

#if canImport(FirebaseFirestore)
struct FirestoreSync: ProfileSyncing {
    private var db: Firestore { Firestore.firestore() }

    func fetchAccount(userID: String) async throws -> CloudAccount {
        do {
            return Self.account(from: try await db.collection("users").document(userID).getDocument())
        } catch {
            syncLog.error("Account fetch failed: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    private static func account(from snapshot: DocumentSnapshot) -> CloudAccount {
        // A profile that can't be read is treated as absent, as is one reading field that can't.
        var profile: UserProfile?
        if snapshot.exists {
            do {
                profile = try snapshot.data(as: UserProfile.self)
            } catch {
                syncLog.error("Account profile couldn't be read: \(String(describing: error), privacy: .public)")
            }
        }
        return CloudAccount(profile: profile, reading: reading(from: snapshot.data() ?? [:]), exists: snapshot.exists)
    }

    func push(profile: UserProfile) async throws {
        let fields = try Firestore.Encoder().encode(profile)
        replace(fields, in: db.collection("users").document(profile.id))
    }

    func push(_ changes: AccountChanges, userID: String) async throws {
        let encoder = Firestore.Encoder()
        var fields: [String: Any] = [:]
        if let profile = changes.profile { fields.merge(try encoder.encode(profile)) { _, new in new } }
        if let progress = changes.progress { fields.merge(try encoder.encode(ProgressField(chapterProgress: progress))) { _, new in new } }
        if let paused = changes.paused { fields.merge(try encoder.encode(PausedField(pausedChapters: paused))) { _, new in new } }
        if let drafts = changes.pausedDrafts { fields.merge(try encoder.encode(PausedDraftsField(pausedDrafts: drafts))) { _, new in new } }
        if changes.removesDraft { fields[Self.draftField] = FieldValue.delete() }
        guard !fields.isEmpty else { return }
        replace(fields, in: db.collection("users").document(userID))
    }

    func push(subscription: SubscriptionState, userID: String) async throws {
        let field = try Firestore.Encoder().encode(SubscriptionField(subscription: subscription))
        replace(field, in: db.collection("users").document(userID))
    }

    /// Writes each of `fields` whole and leaves the document's other fields alone. A field
    /// whose value is `FieldValue.delete()` is removed. A plain merge is not enough: it merges
    /// inside nested values too, so anything that is absent from the new value (a chapter's
    /// finished time, a cleared plan entry) would survive from the old one. Not `async`, so
    /// this is Firestore's queue-and-return write; from an `async` function the same call
    /// would wait for the server and hang while offline.
    private func replace(_ fields: [String: Any], in document: DocumentReference) {
        document.setData(fields, mergeFields: Array(fields.keys))
    }

    private func reflections(of userID: String) -> CollectionReference {
        db.collection("users").document(userID).collection("reflections")
    }

    private static let modifiedField = "modifiedAt"

    /// Stamped with the server's clock, not this device's: an entry written offline reaches the
    /// account hours later, and a device that already looked since then must still find it.
    func push(reflection: ReflectionEntry, userID: String) async throws {
        var synced = reflection
        synced.syncState = .synced
        var fields = try Firestore.Encoder().encode(synced)
        fields[Self.modifiedField] = FieldValue.serverTimestamp()
        write(fields, as: reflections(of: userID).document(reflection.id.uuidString))
    }

    /// The whole document, in the same queue-and-return way as `replace`.
    private func write(_ fields: [String: Any], as document: DocumentReference) {
        document.setData(fields)
    }

    /// Entries that changed after `cursor`, oldest change first. Entries are never deleted
    /// one at a time, so nothing is missed by not listing the ones that didn't change. With no
    /// cursor it is the whole journal, newest entries first, and any entry from before
    /// `modifiedAt` existed gets stamped so the next look can use a cursor.
    private func journalQuery(_ userID: String, since cursor: Date?) -> Query {
        if let cursor {
            return reflections(of: userID)
                .whereField(Self.modifiedField, isGreaterThan: Timestamp(date: cursor))
                .order(by: Self.modifiedField)
        }
        return reflections(of: userID).order(by: "createdAt", descending: true).limit(to: 500)
    }

    func fetchReflections(userID: String, since cursor: Date?) async throws -> [ReflectionEntry] {
        let snapshot = try await journalQuery(userID, since: cursor).getDocuments()
        if cursor == nil { stampUnstamped(snapshot) }
        return try snapshot.documents.map { try $0.data(as: ReflectionEntry.self) }
    }

    /// The last full fetch each device makes: entries written before `modifiedAt` existed have
    /// none, so a cursor query can never return them. Not `async`: a queue-and-return write
    /// (see `replace`). Skipped for what came from the cache, which can't tell an entry that
    /// lacks the field from one whose write hasn't reached the server.
    private func stampUnstamped(_ snapshot: QuerySnapshot) {
        guard !snapshot.metadata.isFromCache else { return }
        for document in snapshot.documents where !document.metadata.hasPendingWrites {
            guard (document.data()[Self.modifiedField] as? Timestamp) == nil else { continue }
            // `updateData`, not a merge: an entry deleted since must not come back as a stub.
            document.reference.updateData([Self.modifiedField: FieldValue.serverTimestamp()])
        }
    }

    /// Listens to the journal. As with `accountUpdates`, this device's own writes are skipped
    /// until the server has them. An entry that can't be read is left out, not fatal.
    func reflectionUpdates(userID: String, since cursor: Date?) -> AsyncStream<[ReflectionEntry]> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let registration = journalQuery(userID, since: cursor)
                .addSnapshotListener { snapshot, _ in
                    guard let snapshot, !snapshot.metadata.hasPendingWrites else { return }
                    continuation.yield(snapshot.documents.compactMap { try? $0.data(as: ReflectionEntry.self) })
                }
            let listener = Listener(registration: registration)
            continuation.onTermination = { _ in listener.registration.remove() }
        }
    }

    /// Both are kept as fields on the profile document, not documents of their own: they are
    /// covered by the same security rule and removed with the account. Profile pushes only
    /// write the profile's own fields, so they leave these alone. One that can't be read is
    /// treated as absent.
    private static func reading(from data: [String: Any]) -> CloudReading {
        let decoder = Firestore.Decoder()
        return CloudReading(
            progress: data[progressField].flatMap { try? decoder.decode(ChapterProgress.self, from: $0) },
            draft: data[draftField].flatMap { try? decoder.decode(ReflectionEntry.self, from: $0) },
            paused: data[pausedField].flatMap { try? decoder.decode([String: ChapterProgress].self, from: $0) } ?? [:],
            pausedDrafts: data[pausedDraftsField].flatMap { try? decoder.decode([String: ReflectionEntry].self, from: $0) } ?? [:]
        )
    }

    /// Listens to the profile document. This device's own writes are skipped while they are
    /// still on their way to the server; once confirmed they arrive like any other change
    /// and are ignored by the caller for not being newer than what it already has.
    func accountUpdates(userID: String) -> AsyncStream<CloudAccount> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let registration = db.collection("users").document(userID).addSnapshotListener { snapshot, _ in
                guard let snapshot, snapshot.exists, !snapshot.metadata.hasPendingWrites else { return }
                continuation.yield(Self.account(from: snapshot))
            }
            let listener = Listener(registration: registration)
            continuation.onTermination = { _ in listener.registration.remove() }
        }
    }

    /// Firestore documents `ListenerRegistration.remove()` as safe to call from any thread;
    /// the type just isn't marked `Sendable`.
    private struct Listener: @unchecked Sendable {
        let registration: ListenerRegistration
    }

    func push(progress: ChapterProgress, userID: String) async throws {
        let field = try Firestore.Encoder().encode(ProgressField(chapterProgress: progress))
        replace(field, in: db.collection("users").document(userID))
    }

    func push(paused: [String: ChapterProgress], userID: String) async throws {
        let field = try Firestore.Encoder().encode(PausedField(pausedChapters: paused))
        replace(field, in: db.collection("users").document(userID))
    }

    func push(pausedDrafts: [String: ReflectionEntry], userID: String) async throws {
        let field = try Firestore.Encoder().encode(PausedDraftsField(pausedDrafts: pausedDrafts))
        replace(field, in: db.collection("users").document(userID))
    }

    func push(draft: ReflectionEntry?, userID: String) async throws {
        let document = db.collection("users").document(userID)
        if let draft {
            replace(try Firestore.Encoder().encode(DraftField(reflectionDraft: draft)), in: document)
        } else {
            removeDraft(from: document)
        }
    }

    private func removeDraft(from document: DocumentReference) {
        document.setData([Self.draftField: FieldValue.delete()], merge: true)
    }

    private static let progressField = "chapterProgress"
    private static let draftField = "reflectionDraft"
    private static let pausedField = "pausedChapters"
    private static let pausedDraftsField = "pausedDrafts"
    private struct PausedDraftsField: Encodable {
        let pausedDrafts: [String: ReflectionEntry]
    }
    private struct PausedField: Encodable {
        let pausedChapters: [String: ChapterProgress]
    }
    private struct ProgressField: Encodable {
        let chapterProgress: ChapterProgress
    }
    private struct SubscriptionField: Encodable {
        let subscription: SubscriptionState
    }
    private struct DraftField: Encodable {
        let reflectionDraft: ReflectionEntry
    }

    func deleteAll(userID: String) async throws {
        let reflections = try await db.collection("users").document(userID).collection("reflections").getDocuments()
        let batch = db.batch()
        reflections.documents.forEach { batch.deleteDocument($0.reference) }
        batch.deleteDocument(db.collection("users").document(userID))
        try await batch.commit()
    }
}
#endif

enum SyncFactory {
    static func make() -> ProfileSyncing {
        #if canImport(FirebaseFirestore)
        if FirebaseApp.app() != nil { return FirestoreSync() }
        #endif
        return LocalOnlySync()
    }
}
