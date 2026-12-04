/// One watch-progress checkpoint about to be persisted.
class WatchProgressSave {
  const WatchProgressSave({
    required this.contentId,
    this.episodeId,
    required this.positionSeconds,
    required this.durationSeconds,
    this.completed,
  });

  final String contentId;
  final String? episodeId;
  final int positionSeconds;
  final int? durationSeconds;

  /// null = let the server decide (auto-completion at >=95%).
  final bool? completed;
}

typedef WatchProgressSaveFn = Future<void> Function(WatchProgressSave save);

/// Throttled, offline-tolerant watch-progress recorder.
///
/// Controlled from the player's periodic ticks and exit flush:
///  - saves at most one write per [minPositionDeltaSeconds] of playback
///    movement (no excessive database writes);
///  - network failures never crash the UI: the failed checkpoint is
///    in-memory coalesced (latest wins) and replayed on the next save;
///  - [force] bypasses throttling — used for the exit/position-final flush;
///  - completely provider-agnostic: it records seconds + ids, nothing
///    about which host adapter is serving.
class WatchProgressRecorder {
  WatchProgressRecorder(
    this._save, {
    this.minPositionDeltaSeconds = 15,
  });

  final WatchProgressSaveFn _save;
  final int minPositionDeltaSeconds;

  /// Latest write that failed offline — coalesced, replayed next save.
  WatchProgressSave? _pending;

  int? _lastSavedPosition;
  bool _flushing = false;

  Future<void> record({
    required String contentId,
    String? episodeId,
    required int positionSeconds,
    int? durationSeconds,
    bool? completed,
    bool force = false,
  }) async {
    final WatchProgressSave incoming = WatchProgressSave(
      contentId: contentId,
      episodeId: episodeId,
      positionSeconds: positionSeconds,
      durationSeconds: durationSeconds,
      completed: completed,
    );

    final int? lastSaved = _lastSavedPosition;
    if (!force &&
        _pending == null &&
        lastSaved != null &&
        (positionSeconds - lastSaved).abs() < minPositionDeltaSeconds) {
      return;
    }

    // Serialize: flush + write never interleave.
    if (_flushing) {
      _pending = incoming; // coalesce: latest wins
      return;
    }
    _flushing = true;

    try {
      final WatchProgressSave? pending = _pending;
      if (pending != null) {
        await _save(pending);
        _pending = null;
      }
      await _save(incoming);
      _pending = null;
      _lastSavedPosition = positionSeconds;
    } on Object {
      // Graceful offline path: swallow, keep coalesced latest state and
      // retry on the next tick/exit flush.
      _pending = incoming;
    } finally {
      _flushing = false;
    }
  }

  /// Test/edge hook: pending checkpoint waiting to replay, if any.
  bool get hasPending => _pending != null;
}
