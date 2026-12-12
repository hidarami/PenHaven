// ─────────────────────────────────────────────────────────────────────────────
// LABELS
// The words the app uses for its own ideas, in one place. Change a word here
// and it changes everywhere it is used through this file.
//
//   piece       one thing you wrote: a poem, a diary day, an essay, a chapter
//   collection  an optional group of pieces (a book, a notebook, a series)
//   Shelf       where your collections live
//   Read        the optional community tab (appears once you publish or
//               choose to read others)
//   Replies     pieces written in answer to someone else's piece
// ─────────────────────────────────────────────────────────────────────────────

class Labels {
  Labels._();

  // Tabs
  static const String tabWrite = 'Write';
  static const String tabShelf = 'Shelf';
  static const String tabRead = 'Read';
  static const String tabYou = 'You';
  static const String actionNew = 'New';

  // Things
  static const String piece = 'piece';
  static const String pieces = 'pieces';
  static const String collection = 'Collection';
  static const String collections = 'Collections';
  static const String replies = 'Replies';
  static const String appreciate = 'Appreciate';

  // One line that says what Cadmus is for.
  static const String tagline = 'write anything.';

  static String pieceCount(int n) => '$n ${n == 1 ? piece : pieces}';
}
