import '../models/community_comment.dart';
import '../models/entry.dart';
import '../models/published_entry.dart';
import '../models/story.dart';
import '../models/todo.dart';

/// Contract every cloud backend adapter must satisfy.
///
/// PenHaven is offline-first: SQLite (see `lib/data/`) is the single source of
/// truth and everything in this interface is an *optional* enhancement. The
/// rules for implementations are therefore strict:
///
///   * **Never throw for network/credential problems.** Return `[]`, `false` or
///     `null` and `debugPrint` the reason instead. Users are frequently offline
///     and must never be blocked or shown a crash.
///   * **Never be required to boot.** The app must start and be fully usable
///     with no backend configured at all.
///   * **Be idempotent where the schema allows it** (`upsert*` methods) so a
///     later sync can safely replay the same row.
///
/// The active implementation is resolved through `lib/services/backend.dart`,
/// which reads `Env.backend`. UI code should depend on that seam only — never
/// on a concrete adapter — so switching providers never touches a screen.
abstract class BackendService {
  // ───────────────────────────────────────────────────────────────────────────
  // AVAILABILITY & IDENTITY
  // ───────────────────────────────────────────────────────────────────────────

  /// True when this adapter has enough configuration to talk to its backend.
  bool get isConfigured;

  /// True when a user session is active.
  bool get isAuthenticated;

  /// Stable backend user id, or null when signed out.
  String? get userId;

  /// Email of the signed-in user, or null when anonymous/signed out.
  String? get userEmail;

  // ───────────────────────────────────────────────────────────────────────────
  // AUTH
  // Each sign-in returns null on success, or a human-readable error message.
  // ───────────────────────────────────────────────────────────────────────────

  Future<String?> signInWithEmail(String email, String password);
  Future<String?> signUpWithEmail(String email, String password);
  Future<String?> signInWithGoogle();
  Future<String?> signInWithApple();
  Future<String?> signInWithFacebook();
  Future<String?> signInWithGitHub();
  Future<String?> signInWithDiscord();
  Future<String?> signInWithTwitter();

  /// Clears the local session. Must not throw.
  Future<void> signOut();

  // ───────────────────────────────────────────────────────────────────────────
  // LOCAL CONTENT MIRROR
  // Optional push-through of the local SQLite rows so a user can restore a
  // journal on a new device after signing in.
  // ───────────────────────────────────────────────────────────────────────────

  Future<void> upsertStory(Story story);
  Future<void> deleteStory(String id);
  Future<List<Map<String, dynamic>>> fetchStories();

  Future<void> upsertEntry(Entry entry);
  Future<List<Map<String, dynamic>>> fetchEntries(String storyId);

  Future<void> upsertTodo(Todo todo);
  Future<void> archiveTodo(String id);

  // ───────────────────────────────────────────────────────────────────────────
  // SANCTUARY — PUBLISHED ENTRIES
  // ───────────────────────────────────────────────────────────────────────────

  Future<void> publishEntry({
    required Entry entry,
    bool isAnonymous = false,
    String? displayName,
    String? category,
    String? profileImageUrl,
  });

  Future<List<PublishedEntry>> getPublishedEntries({
    int page = 0,
    int limit = 20,
  });

  Future<List<PublishedEntry>> getMyPublishedEntries();

  Future<PublishedEntry?> getPublishedEntry(String entryId);

  Future<List<PublishedEntry>> getPublicEntriesByUser(String targetUserId,
      {int limit = 12});

  Future<void> deletePublishedEntry(String entryId);

  /// Hides (or restores) every entry and reflection owned by the user without
  /// deleting anything — backs Settings → Sanctuary off/on.
  Future<void> setSanctuaryVisibility(bool visible);

  // ───────────────────────────────────────────────────────────────────────────
  // SANCTUARY — APPRECIATIONS, COMMENTS, VIEWS
  // ───────────────────────────────────────────────────────────────────────────

  Future<void> clapEntry(String entryId);
  Future<void> removeClap(String entryId);
  Future<Set<String>> getClappedEntryIds(List<String> entryIds);

  Future<List<CommunityComment>> getCommunityComments(String entryId);

  Future<bool> addCommunityComment({
    required String entryId,
    required String body,
    bool isAnonymous = false,
    String? displayName,
    String? profileImageUrl,
  });

  Future<bool> deleteComment(String commentId);

  Future<void> recordView(String entryId);

  /// Unique (entry, user) view pairs attributed to [publisherUserId].
  Future<int> getTotalUniqueViewsByUser(String publisherUserId);

  Future<Map<String, dynamic>?> getActiveFeatured();
  Future<void> setFeaturedEntry(String entryId, Duration duration);

  // ───────────────────────────────────────────────────────────────────────────
  // SANCTUARY — IMAGES
  // ───────────────────────────────────────────────────────────────────────────

  /// Uploads a local image and returns its public URL, or null on failure.
  Future<String?> uploadProfileImage(String localPath);

  Future<String?> uploadShareCard(String localPath, String entryId);

  /// Rewrites the denormalised author avatar on rows the user already created.
  Future<void> backfillProfileImageUrl(String url);

  // ───────────────────────────────────────────────────────────────────────────
  // WRITE BACKS / REFLECTIONS
  // ───────────────────────────────────────────────────────────────────────────

  Future<bool> submitWriteBack(Map<String, dynamic> map);
  Future<bool> submitWriteBackMap(Map<String, dynamic> map);
  Future<bool> updateWriteBack(String id, Map<String, dynamic> updates);
  Future<bool> deleteWriteBack(String id);
  Future<bool> publishWriteBack(String id);

  Future<List<Map<String, dynamic>>> getReflectionsForEntry(
      String originEntryId);

  Future<List<Map<String, dynamic>>> getMyWriteBacks();
  Future<List<Map<String, dynamic>>> getReceivedWriteBacks();

  Future<Map<String, dynamic>?> getWriteBackById(String id);

  Future<void> clapReflection(String reflectionId);
  Future<void> removereflectionClap(String reflectionId);
  Future<Set<String>> getClappedReflectionIds(List<String> ids);

  Future<List<CommunityComment>> getReflectionReplies(String reflectionId);

  Future<bool> addReflectionReply({
    required String reflectionId,
    required String body,
    bool isAnonymous = false,
    String? displayName,
    String? profileImageUrl,
  });
}
