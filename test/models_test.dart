import 'package:flutter_test/flutter_test.dart';

import 'package:flow/models/community_comment.dart';
import 'package:flow/models/entry.dart';
import 'package:flow/models/published_entry.dart';
import 'package:flow/models/story.dart';
import 'package:flow/models/todo.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Model + pure-logic tests.
//
// These deliberately avoid plugins (sqflite, local_auth, notifications) so they
// run headless in CI with no device, no credentials and no network.
// ─────────────────────────────────────────────────────────────────────────────

void main() {
  group('Story', () {
    test('round-trips through toMap/fromMap', () {
      final story = Story(
        id: 's1',
        title: 'Morning Pages',
        description: 'Daily notes',
        themeLock: 'dark',
        coverImage: 'cover.png',
      );

      final restored = Story.fromMap(story.toMap());

      expect(restored.id, 's1');
      expect(restored.title, 'Morning Pages');
      expect(restored.description, 'Daily notes');
      expect(restored.themeLock, 'dark');
      expect(restored.coverImage, 'cover.png');
      expect(restored.isDeleted, isFalse);
      expect(restored.isLocked, isFalse);
    });

    test('boolean flags serialise as 0/1 integers', () {
      final map = Story(id: 's2', title: 'T', isLocked: true).toMap();

      expect(map['isLocked'], 1);
      expect(map['isDeleted'], 0);
    });

    test('fromMap tolerates a missing description', () {
      final restored = Story.fromMap({
        'id': 's3',
        'title': 'T',
        'createdAt': DateTime(2026, 1, 1).toIso8601String(),
        'updatedAt': DateTime(2026, 1, 1).toIso8601String(),
        'isLocked': 0,
        'isDeleted': 0,
      });

      expect(restored.description, '');
    });

    test('copyWith clear* flags reset nullable fields', () {
      final story = Story(
        id: 's4',
        title: 'T',
        themeLock: 'dark',
        coverImage: 'c.png',
      );

      expect(story.copyWith(clearThemeLock: true).themeLock, isNull);
      expect(story.copyWith(clearCoverImage: true).coverImage, isNull);
      // Omitting the flag must preserve the existing value.
      expect(story.copyWith(title: 'New').themeLock, 'dark');
      expect(story.copyWith(title: 'New').coverImage, 'c.png');
    });

    test('fromMap tolerates boolean flags and bad dates', () {
      final restored = Story.fromMap({
        'id': 's9',
        'title': 'T',
        'isLocked': true,
        'isDeleted': 1,
        'createdAt': 'garbage',
      });

      expect(restored.isLocked, isTrue);
      expect(restored.isDeleted, isTrue);
      expect(restored.description, '');
    });
  });

  group('Entry', () {
    test('preview strips markdown syntax', () {
      final entry = Entry(
        storyId: 's1',
        content: '# Heading\n**bold** and _italic_',
      );

      expect(entry.preview(), 'Heading\nbold and italic');
    });

    test('preview truncates and appends an ellipsis', () {
      final entry = Entry(
        storyId: 's1',
        content: List<String>.filled(200, 'x').join(),
      );

      final preview = entry.preview(10);

      expect(preview.length, 11, reason: '10 chars + one ellipsis');
      expect(preview.startsWith('xxxxxxxxxx'), isTrue);
      expect(preview.endsWith('\u2026'), isTrue);
    });

    test('preview leaves short content untouched', () {
      final entry = Entry(storyId: 's1', content: 'short');

      expect(entry.preview(), 'short');
    });

    test('formattedTimeSpent renders s / m / h', () {
      final entry = Entry(storyId: 's1');

      expect(entry.formattedTimeSpent, '', reason: 'nothing logged yet');

      entry.timeSpentSeconds = 45;
      expect(entry.formattedTimeSpent, '45s');

      entry.timeSpentSeconds = 180;
      expect(entry.formattedTimeSpent, '3m');

      entry.timeSpentSeconds = 3660;
      expect(entry.formattedTimeSpent, '1h 1m');
    });

    test('isSameDayAs requires the same year, month and day', () {
      final entry = Entry(storyId: 's1', createdAt: DateTime(2024, 3, 9, 8));

      expect(entry.isSameDayAs(DateTime(2024, 3, 9, 22)), isTrue);
      expect(entry.isSameDayAs(DateTime(2026, 3, 9, 22)), isFalse);
      expect(entry.isSameDayAs(DateTime(2024, 3, 10)), isFalse);
      expect(entry.isSameDayAs(DateTime(2024, 4, 9)), isFalse);
    });

    test('isSameMonthDayAs matches anniversaries in any year', () {
      final entry = Entry(storyId: 's1', createdAt: DateTime(2024, 3, 9, 8));

      expect(entry.isSameMonthDayAs(DateTime(2026, 3, 9, 22)), isTrue);
      expect(entry.isSameMonthDayAs(DateTime(2024, 3, 10)), isFalse);
      expect(entry.isSameMonthDayAs(DateTime(2024, 4, 9)), isFalse);
    });

    test('fromMap tolerates sparse and corrupt stored data', () {
      final sparse = Entry.fromMap(<String, dynamic>{});
      expect(sparse.title, '');
      expect(sparse.storyId, '');
      expect(sparse.images, isEmpty);

      final corrupt = Entry.fromMap({
        'id': 'e1',
        'storyId': 's1',
        'title': 'T',
        'content': 'C',
        'createdAt': 'not-a-date',
        'updatedAt': 42,
        'images': 'not json',
        'isDeleted': true,
      });
      expect(corrupt.images, isEmpty);
      expect(corrupt.isDeleted, isTrue);
      expect(corrupt.timeSpentSeconds, 0);
    });

    test('hasImages / hasHeaderImage reflect their fields', () {
      final entry = Entry(storyId: 's1');

      expect(entry.hasImages, isFalse);
      expect(entry.hasHeaderImage, isFalse);

      entry.images = const [EntryImage(path: 'a.png', position: 3)];
      entry.headerImage = 'banner.png';

      expect(entry.hasImages, isTrue);
      expect(entry.hasHeaderImage, isTrue);
    });

    test('EntryImage round-trips through toMap/fromMap', () {
      const image = EntryImage(path: 'a.png', position: 7);
      final restored = EntryImage.fromMap(image.toMap());

      expect(restored.path, 'a.png');
      expect(restored.position, 7);
    });
  });

  group('Todo mercy rule', () {
    test('no deadline: fades after 48h', () {
      final stale = Todo(
        title: 'T',
        createdAt: DateTime.now().subtract(const Duration(hours: 49)),
      );
      final fresh = Todo(
        title: 'T',
        createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      );

      expect(stale.shouldAutoArchive, isTrue);
      expect(fresh.shouldAutoArchive, isFalse);
    });

    test('with deadline: 24h grace period', () {
      final overdue = Todo(
        title: 'T',
        deadline: DateTime.now().subtract(const Duration(hours: 25)),
      );
      final nearlyDue = Todo(
        title: 'T',
        deadline: DateTime.now().subtract(const Duration(hours: 23)),
      );

      expect(overdue.shouldAutoArchive, isTrue);
      expect(nearlyDue.shouldAutoArchive, isFalse);
    });

    test('completed or already-archived todos are never re-archived', () {
      final completed = Todo(
        title: 'T',
        isCompleted: true,
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
      );
      final archived = Todo(
        title: 'T',
        isArchived: true,
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
      );

      expect(completed.shouldAutoArchive, isFalse);
      expect(archived.shouldAutoArchive, isFalse);
    });

    test('copyWith clearDeadline removes the deadline', () {
      final todo = Todo(title: 'T', deadline: DateTime(2026, 5, 1));

      expect(todo.copyWith(clearDeadline: true).deadline, isNull);
      expect(todo.copyWith(title: 'New').deadline, DateTime(2026, 5, 1));
    });

    test('fromMap tolerates sparse maps and boolean flags', () {
      final sparse = Todo.fromMap(<String, dynamic>{});
      expect(sparse.title, '');
      expect(sparse.isCompleted, isFalse);
      expect(sparse.deadline, isNull);

      final restored = Todo.fromMap({
        'id': 't1',
        'title': 'T',
        'isCompleted': true,
        'createdAt': 'garbage',
        'deadline': 'also-garbage',
        'isArchived': 1,
      });
      expect(restored.isCompleted, isTrue);
      expect(restored.isArchived, isTrue);
      expect(restored.deadline, isNull);
    });
  });

  group('PublishedEntry', () {
    test('fromMap applies sane defaults', () {
      final entry = PublishedEntry.fromMap({'id': 'p1', 'user_id': 'u1'});

      expect(entry.title, '');
      expect(entry.content, '');
      expect(entry.clapCount, 0);
      expect(entry.commentCount, 0);
      expect(entry.isAnonymous, isFalse);
      expect(entry.authorLabel, 'A Writer');
    });

    test('authorLabel honours anonymity and blank names', () {
      final anonymous = PublishedEntry(
        userId: 'u1',
        title: 't',
        content: 'c',
        isAnonymous: true,
        displayName: 'Ada',
      );
      final named = PublishedEntry(
        userId: 'u1',
        title: 't',
        content: 'c',
        displayName: 'Ada',
      );
      final blank = PublishedEntry(
        userId: 'u1',
        title: 't',
        content: 'c',
        displayName: '   ',
      );

      expect(anonymous.authorLabel, 'Anonymous');
      expect(named.authorLabel, 'Ada');
      expect(blank.authorLabel, 'A Writer');
    });

    test('anonymous entries never leak a display name on the wire', () {
      final anonymous = PublishedEntry(
        userId: 'u1',
        title: 't',
        content: 'c',
        isAnonymous: true,
        displayName: 'Ada',
      );

      expect(anonymous.toMap()['display_name'], isNull);
      expect(anonymous.toMap()['is_anonymous'], isTrue);
    });

    test('preview strips markdown and respects the length limit', () {
      final long = PublishedEntry(
        userId: 'u1',
        title: 't',
        content: '## ${List<String>.filled(300, 'y').join()}',
      );

      final preview = long.preview();

      expect(preview.length, 141, reason: '140 chars + ellipsis');
      expect(preview.startsWith('yyy'), isTrue);
    });
  });

  group('CommunityComment', () {
    test('fromMap reads snake_case columns and defaults', () {
      final comment = CommunityComment.fromMap({
        'id': 'c1',
        'entry_id': 'e1',
        'user_id': 'u1',
        'body': 'A quiet resonance.',
      });

      expect(comment.entryId, 'e1');
      expect(comment.body, 'A quiet resonance.');
      expect(comment.isAnonymous, isFalse);
      expect(comment.authorLabel, 'A Writer');
    });

    test('authorLabel honours anonymity', () {
      final comment = CommunityComment(
        id: 'c2',
        entryId: 'e1',
        userId: 'u1',
        body: 'b',
        isAnonymous: true,
        displayName: 'Ada',
      );

      expect(comment.authorLabel, 'Anonymous');
    });
  });
}
