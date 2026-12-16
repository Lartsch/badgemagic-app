class TransferCancellation {
  static TransferCancellation? _active;

  bool _isCancelled = false;
  bool _superseded = false;

  bool get isCancelled => _isCancelled || _superseded;

  /// True once a newer transfer called [startNew] and replaced this token.
  ///
  /// The stale chain must stop (its retry loop used to keep firing after the
  /// user had moved on), but it should also stay quiet: the dialog now
  /// belongs to the new transfer, so the old chain backs off silently
  /// instead of overwriting it.
  bool get superseded => _superseded;

  void cancel() {
    _isCancelled = true;
  }

  static TransferCancellation startNew() {
    // A token that is no longer active is part of a stale chain; mark it so
    // the old chain observes cancellation even though nobody explicitly
    // cancelled it (docs/BACKLOG.md H2 — startNew used to orphan chains).
    _active?._superseded = true;
    final token = TransferCancellation();
    _active = token;
    return token;
  }

  static void cancelActive() {
    _active?.cancel();
  }
}