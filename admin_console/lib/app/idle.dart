import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/session.dart';
import '../platform/browser.dart' as browser;
import 'router.dart';

/// Where the time of the last pointer or keyboard activity is kept, so
/// that it outlives the tab and is shared by every tab of the console.
///
/// Implementations may throw; every caller treats a failure as "no
/// record" and carries on.
abstract class ActivityStore {
  /// The last recorded activity, or null when there is no (readable)
  /// record.
  DateTime? read();

  void write(DateTime at);
}

/// The browser's `localStorage`: shared by all tabs on this address and
/// kept when they are closed. Never throws: blocked or broken storage
/// reads as "no record".
class BrowserActivityStore implements ActivityStore {
  static const key = 'vt-admin-last-activity';

  @override
  DateTime? read() {
    final ms = int.tryParse(browser.storageRead(key) ?? '');
    return ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  @override
  void write(DateTime at) =>
      browser.storageWrite(key, '${at.toUtc().millisecondsSinceEpoch}');
}

/// A store in memory, for tests.
class MemoryActivityStore implements ActivityStore {
  DateTime? _at;

  /// How many times [write] has been called.
  int writes = 0;

  @override
  DateTime? read() => _at;

  @override
  void write(DateTime at) {
    _at = at;
    writes++;
  }
}

final activityStoreProvider = Provider<ActivityStore>(
  (ref) => BrowserActivityStore(),
);

DateTime? _readSafely(ActivityStore store) {
  try {
    return store.read();
  } catch (_) {
    return null;
  }
}

/// Asked at start-up, before a session the browser kept is used: has it
/// been left longer than the idle limit? Closing the tab must not be a way
/// round the limit.
///
/// With no readable record the answer is yes. That is the safe side, and
/// it locks nobody out: the cost is signing in again, and a browser that
/// cannot keep the record cannot keep a session between visits either.
bool storedSessionIsStale(ActivityStore store, DateTime now, Duration limit) {
  final last = _readSafely(store);
  if (last == null) return true;
  // A record from the future (a changed clock) proves nothing.
  if (last.isAfter(now.add(const Duration(minutes: 1)))) return true;
  return now.difference(last) >= limit;
}

/// Signs the person out after [idleTimeoutProvider] (30 minutes) with no
/// pointer or keyboard activity in any tab of the console. They land on
/// sign-in with a notice, and return to the page they were on once they
/// are back in.
///
/// Activity is recorded in [activityStoreProvider], at most every 15
/// seconds, so a tab left in the background does not sign out one that is
/// being used, and so the limit still holds after the tab is closed (see
/// [storedSessionIsStale]). If the store cannot be used, each tab falls
/// back to its own clock.
class IdleWatcher extends ConsumerStatefulWidget {
  const IdleWatcher({super.key, required this.child});

  final Widget child;

  /// The least time between two writes to the shared store.
  static const writeEvery = Duration(seconds: 15);

  @override
  ConsumerState<IdleWatcher> createState() => _IdleWatcherState();
}

class _IdleWatcherState extends ConsumerState<IdleWatcher> {
  Timer? _timer;
  late DateTime _last;
  DateTime? _written;

  ActivityStore get _store => ref.read(activityStoreProvider);
  Duration get _limit => ref.read(idleTimeoutProvider);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _last = clock.now();
    _record(force: true);
    _schedule(_limit);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _timer?.cancel();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    _active();
    return false;
  }

  void _active() {
    _last = clock.now();
    _record();
  }

  void _record({bool force = false}) {
    final written = _written;
    if (!force &&
        written != null &&
        _last.difference(written) < IdleWatcher.writeEvery) {
      return;
    }
    _written = _last;
    try {
      _store.write(_last);
    } catch (_) {
      // This tab's own clock still applies.
    }
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(
      after < const Duration(seconds: 1) ? const Duration(seconds: 1) : after,
      _check,
    );
  }

  /// The latest activity in this tab or, through the store, any other.
  DateTime _latest(DateTime now) {
    final shared = _readSafely(_store);
    if (shared != null && shared.isAfter(_last) && !shared.isAfter(now)) {
      return shared;
    }
    return _last;
  }

  Future<void> _check() async {
    if (!mounted) return;
    final now = clock.now();
    final idleFor = now.difference(_latest(now));
    if (idleFor < _limit) return _schedule(_limit - idleFor);

    final session = ref.read(sessionProvider);
    if (session.signedIn) {
      final uri = ref
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri;
      try {
        await session.signOut(
          notice: SignInNotice.idle,
          returnTo: Routes.isGate(uri.path) ? null : uri.toString(),
        );
      } on AuthFailure {
        // Signed out on this device all the same.
      }
    }
    if (!mounted) return;
    _last = clock.now();
    _schedule(_limit);
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _active(),
    onPointerHover: (_) => _active(),
    onPointerSignal: (_) => _active(),
    child: widget.child,
  );
}
