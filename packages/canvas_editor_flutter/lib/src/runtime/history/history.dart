// Path: packages/canvas_editor_flutter/lib/src/runtime/history/history.dart
/// Immutable editor history with at most [limit] past states.
class History<S> {
  /// Create a new history with an initial [present] state.
  History(this.present, {this.limit = 100})
    : assert(limit >= 0),
      _past = const [],
      _future = const [];

  /// Private constructor used by transitions.
  History._internal({
    required this._past,
    required this.present,
    required this._future,
    required this.limit,
  }) : assert(limit >= 0);

  /// Maximum number of entries retained in the *past* stack.
  /// (Present is always retained; future is unbounded except by usage.)
  final int limit;

  final List<S> _past;
  final List<S> _future;

  /// The current value.
  final S present;

  /// Whether an undo is possible.
  bool get canUndo => _past.isNotEmpty;

  /// Whether a redo is possible.
  bool get canRedo => _future.isNotEmpty;

  List<S> _pushPresent() {
    if (limit <= 0) return const [];
    return [..._past.skip(_past.length == limit ? 1 : 0), present];
  }

  /// Record a new state and discard any redo branch.
  History<S> withPresent(S next) => History<S>._internal(
    past: _pushPresent(),
    present: next,
    future: const [],
    limit: limit,
  );

  /// Undo to the previous state, if available.
  History<S> undo() {
    if (!canUndo) return this;

    final previousPresent = _past.last;
    final nextPast = _past.sublist(0, _past.length - 1);
    final nextFuture = [present, ..._future];

    return History<S>._internal(
      past: nextPast,
      present: previousPresent,
      future: nextFuture,
      limit: limit,
    );
  }

  /// Redo to the next state, if available.
  History<S> redo() {
    if (!canRedo) return this;

    final nextPresent = _future.first;
    final nextFuture = _future.sublist(1);
    final nextPast = _pushPresent();

    return History<S>._internal(
      past: nextPast,
      present: nextPresent,
      future: nextFuture,
      limit: limit,
    );
  }
}
