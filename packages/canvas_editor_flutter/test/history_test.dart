// Path: packages/canvas_editor_flutter/test/history_test.dart
import 'package:flutter_test/flutter_test.dart';

import 'package:canvas_editor_flutter/src/runtime/history/history.dart';

void main() {
  group('History', () {
    test('starts with the supplied present and empty stacks', () {
      final history = History<int>(1);

      expect(history.present, 1);
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isFalse);
    });

    test('a new edit after undo clears the redo branch', () {
      var history = History<int>(1);

      history = history.withPresent(2);
      history = history.withPresent(3);

      expect(history.present, 3);
      expect(history.canUndo, isTrue);
      expect(history.canRedo, isFalse);

      history = history.undo();

      expect(history.present, 2);
      expect(history.canRedo, isTrue);

      history = history.withPresent(12);

      expect(history.present, 12);
      expect(history.canRedo, isFalse);
      expect(history.undo().present, 2);
    });

    test('undo and redo move between past, present, and future', () {
      var history = History<int>(1);

      history = history.withPresent(2);
      history = history.withPresent(3);

      history = history.undo();

      expect(history.present, 2);
      expect(history.canUndo, isTrue);
      expect(history.canRedo, isTrue);

      history = history.undo();

      expect(history.present, 1);
      expect(history.canUndo, isFalse);
      expect(history.canRedo, isTrue);

      history = history.redo();

      expect(history.present, 2);

      history = history.redo();

      expect(history.present, 3);
      expect(history.canRedo, isFalse);
    });

    test('limit retains only the most recent past entries', () {
      var history = History<int>(0, limit: 2);

      history = history.withPresent(1);
      history = history.withPresent(2);
      history = history.withPresent(3);

      expect(history.present, 3);

      history = history.undo();
      expect(history.present, 2);

      history = history.undo();
      expect(history.present, 1);

      expect(history.canUndo, isFalse);
    });

    test('limit one preserves the latest edit across redo and branching', () {
      var history = History<int>(0, limit: 1).withPresent(1).withPresent(2);

      history = history.undo();
      expect(history.present, 1);
      expect(history.canUndo, isFalse);

      history = history.redo();
      expect(history.present, 2);
      expect(history.canRedo, isFalse);

      history = history.undo().withPresent(3);
      expect(history.present, 3);
      expect(history.canRedo, isFalse);
      history = history.undo();
      expect(history.present, 1);
      expect(history.canUndo, isFalse);
    });

    test('zero limit retains no undo history', () {
      var history = History<int>(1, limit: 0);

      history = history.withPresent(2);

      expect(history.present, 2);
      expect(history.canUndo, isFalse);
    });
  });
}
