import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vt_design/vt_design.dart';

import '../../app/nav.dart';
import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'email_section.dart';
import 'email_sender.dart';
import 'setting_defs.dart';
import 'settings_widgets.dart';
import 'unload_guard.dart';

/// App settings: values the app and the plan function read from the
/// server. Edits are held on the page until "Review and save"; a save
/// sends only what changed, each with the version it was loaded at, so two
/// people cannot overwrite each other without being told.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, this.section});

  /// The section to show, from the address; the first when null or unknown.
  final String? section;

  static const liveNote =
      'Settings marked Live reach everyone the next time they open the app, '
      'usually within a few minutes. Nothing changes until you choose '
      '"Review and save".';
  static const savedMessage =
      'Saved. Live settings reach people the next time they open the app.';
  static const saveFailed =
      "We couldn't save your changes. Your edits are still here.";

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

/// Someone else's save of a setting this person has edited.
class _Conflict {
  const _Conflict({
    required this.base,
    required this.theirs,
    required this.by,
    required this.version,
  });

  /// The saved value when this person started editing.
  final Object? base;
  final Object? theirs;
  final String by;
  final int version;
}

sealed class _Outcome {
  const _Outcome();
}

class _Saved extends _Outcome {
  const _Saved(
    this.settings, {
    this.email,
    this.emailError,
    this.emailReload = false,
  });

  /// The email settings may have changed: read them again.
  final bool emailReload;

  /// Null when no app setting was part of the save.
  final List<Setting>? settings;
  final EmailState? email;

  /// The settings were saved but the email change was not.
  final String? emailError;
}

class _Conflicted extends _Outcome {
  const _Conflicted(this.conflicts);
  final List<SettingConflict> conflicts;
}

class _Refused extends _Outcome {
  const _Refused(this.errors);
  final Map<String, String> errors;
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _loading = true;
  bool _failed = false;

  /// What the server holds, by key.
  final Map<String, Setting> _saved = {};

  /// What is on screen, by key: a bool for a switch, text otherwise.
  final Map<String, Object?> _draft = {};
  final Map<String, TextEditingController> _text = {};
  final Map<String, FocusNode> _focus = {};
  final Map<String, GlobalKey> _rows = {};
  final Map<String, String> _serverErrors = {};
  final Map<String, _Conflict> _conflicts = {};
  String _latest = latestVersionDefault;
  bool _barShowing = false;

  /// A setting to bring into view once its section is showing.
  String? _revealNext;

  // Email sending: read on its own, edited in [_email].
  EmailState? _emailState;
  bool _emailLoading = true;
  bool _emailFailed = false;
  bool _emailChecking = false;
  bool _emailStillMissing = false;
  bool _emailTesting = false;
  final EmailDraft _email = EmailDraft();

  late final StateController<LeaveGuard?> _guardCtl;
  late final UnloadGuard _unload;
  late final LeaveGuard _guard = _confirmLeave;

  @override
  void initState() {
    super.initState();
    _guardCtl = ref.read(leaveGuardProvider.notifier);
    _unload = ref.read(unloadGuardProvider);
    for (final def in settingDefs) {
      _rows[def.key] = GlobalKey(debugLabel: 'setting-${def.key}');
      _focus[def.key] = FocusNode(debugLabel: def.key);
      if (def.isText) _text[def.key] = TextEditingController();
    }
    _email.addListener(_emailEdited);
    unawaited(_load(first: true));
    unawaited(_loadEmail());
  }

  void _emailEdited() {
    if (!mounted) return;
    setState(() {});
    _syncGuards();
  }

  bool get _isOwner => ref.read(isOwnerProvider);

  /// Reads the email settings. A "Check again" that still finds no token
  /// says so.
  Future<void> _loadEmail({bool check = false}) async {
    setState(() {
      if (check) {
        _emailChecking = true;
      } else {
        _emailLoading = true;
      }
      _emailFailed = false;
    });
    try {
      final data = await ref.read(adminApiProvider).call<Json>('email.get');
      if (!mounted) return;
      final state = EmailState.fromJson(data);
      setState(() {
        _emailStillMissing = check && state.setup == 'missing_token';
        _applyEmail(state);
      });
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted) return;
      setState(() => _emailFailed = true);
    } finally {
      if (mounted) {
        setState(() {
          _emailLoading = false;
          _emailChecking = false;
        });
      }
    }
    _markNav();
    _syncGuards();
  }

  void _applyEmail(EmailState state) {
    _emailState = state;
    _email.reset(
      state,
      testAddress: ref.read(meProvider).valueOrNull?.email ?? '',
    );
  }

  bool get _emailDirty => _isOwner && _email.changedFrom(_emailState);

  Map<String, String> get _emailProblems =>
      _isOwner ? _email.problems(_emailState) : const {};

  Future<void> _sendTest() async {
    final state = _emailState;
    if (state == null) return;
    final to = _email.testTo.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(to)) {
      _snack('Enter the address to send the test to.');
      return;
    }
    final owner = _isOwner;
    final problems = Map.of(_email.problems(state))..remove('test');
    if (owner && problems.isNotEmpty) {
      _snack('Fix the details above before sending a test.');
      return;
    }
    final saved = state.saved;
    final signature = _email.signature;
    final host = owner ? _email.host.text.trim() : saved?.host ?? '';
    final port = owner ? _email.port.text.trim() : '${saved?.port ?? ''}';
    final sender = owner
        ? _email.senderEmail.text.trim()
        : saved?.senderEmail ?? '';
    setState(() => _emailTesting = true);
    try {
      final data = await ref.read(adminApiProvider).call<Json>('email.test', {
        'to': to,
        if (owner) 'details': _email.details(),
      });
      if (!mounted) return;
      _email.tested(
        EmailTestResult(
          ok: data['ok'] == true,
          kind: '${data['kind'] ?? 'other'}',
          at: DateTime.tryParse('${data['at']}') ?? DateTime.now(),
          signature: signature,
          host: host,
          port: port,
          sender: sender,
          receipt: data['receipt'] is String ? data['receipt'] as String : null,
        ),
      );
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (mounted) {
        _snack(
          e.message.isEmpty
              ? "We couldn't send the test. Try again."
              : e.message,
        );
      }
    } finally {
      if (mounted) setState(() => _emailTesting = false);
    }
  }

  Future<void> _removeSaved() async {
    final state = _emailState;
    if (state == null) return;
    final api = ref.read(adminApiProvider);
    final next = await showAcDialog<EmailState>(
      context,
      title: 'Remove the saved provider details?',
      okLabel: 'Remove details',
      cancelLabel: 'Keep them',
      danger: true,
      failureMessage: "We couldn't remove them. Nothing was changed.",
      builder: (context, dialog) => const Text(
        "Emails keep coming from Supabase's built-in sender. To use your own "
        'provider again later, you will need to enter its details and test '
        'them again.',
      ),
      onOk: (dialog) async => EmailState.fromJson(
        await api.call<Json>('email.removeSaved', {'version': state.version}),
      ),
    );
    if (next == null || !mounted) return;
    setState(() => _applyEmail(next));
    _syncGuards();
    _snack('Saved provider details removed.');
  }

  @override
  void didUpdateWidget(SettingsPage old) {
    super.didUpdateWidget(old);
    final key = _revealNext;
    if (key == null || sectionById(widget.section).id != sectionOf(key).id) {
      return;
    }
    _revealNext = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal(key);
    });
  }

  SettingGroup get _section => sectionById(widget.section);

  void _go(SettingGroup section) =>
      GoRouter.of(context).go('/settings?section=${section.id}');

  @override
  void dispose() {
    _unload.active = false;
    // The provider cannot be changed while the page is being taken down.
    final ctl = _guardCtl;
    final guard = _guard;
    Future.microtask(() {
      if (ctl.mounted && identical(ctl.state, guard)) ctl.state = null;
    });
    for (final c in _text.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    _email
      ..removeListener(_emailEdited)
      ..dispose();
    super.dispose();
  }

  bool get _canWrite => ref.read(canWriteProvider);

  // --------------------------------------------------------------- data

  void _recheckIfSignedOut(ApiFailure e) {
    if (e.code == 'mfa_required' || e.code == 'unauthenticated') {
      unawaited(ref.read(sessionProvider).recheck(e));
    }
  }

  Future<void> _load({bool first = false}) async {
    if (!first) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final data = await ref
          .read(adminApiProvider)
          .call<List<Object?>>('settings.get');
      if (!mounted) return;
      setState(() {
        _apply(listOf(data, Setting.fromJson));
        _loading = false;
      });
      _syncGuards();
    } on ApiFailure catch (e) {
      _recheckIfSignedOut(e);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  /// Takes the server's list as the new saved state and drops every edit.
  void _apply(List<Setting> list) {
    _saved
      ..clear()
      ..addEntries(list.map((s) => MapEntry(s.key, s)));
    final latest = _saved[latestVersionKey]?.value;
    _latest = latest is String && latest.isNotEmpty
        ? latest
        : latestVersionDefault;
    _conflicts.clear();
    _serverErrors.clear();
    for (final def in _shown) {
      _reset(def);
    }
    _markNav();
  }

  void _reset(SettingDef def) {
    final draft = draftOf(def, _saved[def.key]?.value);
    _draft[def.key] = draft;
    if (draft is String) _text[def.key]!.text = draft;
    _serverErrors.remove(def.key);
  }

  /// The navigation dot: maintenance mode on is a problem worth a glance.
  void _markNav() {
    final ctl = ref.read(navAttentionProvider.notifier);
    final next = {...ctl.state};
    final email = _emailState;
    if (_saved['maint']?.value == true) {
      next['/settings'] = 'bad';
    } else if (email != null && email.ready && !email.customInUse) {
      // Real people may not be getting their emails.
      next['/settings'] = 'warn';
    } else {
      next.remove('/settings');
    }
    if (next['/settings'] != ctl.state['/settings']) ctl.state = next;
  }

  /// The settings the server sent and may be edited, in page order.
  Iterable<SettingDef> get _shown =>
      settingDefs.where((d) => _saved[d.key]?.editable ?? false);

  List<SettingDef> get _dirty => [
    for (final def in _shown)
      if (isChanged(def, _draft[def.key], _saved[def.key]!.value)) def,
  ];

  String? _errorOf(SettingDef def) =>
      validate(def, _draft, latestVersion: _latest) ?? _serverErrors[def.key];

  List<SettingDef> get _invalid => [
    for (final def in _shown)
      if (_errorOf(def) != null) def,
  ];

  // ------------------------------------------------------------- guards

  /// Keeps the two "you have unsaved changes" guards in step with the
  /// page. Called after every edit, never while building.
  void _syncGuards() {
    final dirty = _canWrite && (_dirty.isNotEmpty || _emailDirty);
    if (dirty && !_barShowing) {
      // An earlier message ("Saved.") would sit on top of the save bar.
      final root = acRootNavigatorKey.currentContext;
      if (root != null) ScaffoldMessenger.of(root).hideCurrentSnackBar();
    }
    _barShowing = dirty;
    _unload.active = dirty;
    if (dirty) {
      if (!identical(_guardCtl.state, _guard)) _guardCtl.state = _guard;
    } else if (identical(_guardCtl.state, _guard)) {
      _guardCtl.state = null;
    }
  }

  int get _changeCount =>
      (_canWrite ? _dirty.length : 0) + (_emailDirty ? 1 : 0);

  Future<bool> _confirmLeave(BuildContext context, LeaveReason reason) async {
    final n = _changeCount;
    if (n == 0) return true;
    final signOut = reason == LeaveReason.signOut;
    final leave = await showAcDialog<bool>(
      context,
      title: 'Leave without saving?',
      okLabel: signOut ? 'Sign out and discard' : 'Leave and discard',
      cancelLabel: 'Stay on App settings',
      danger: true,
      builder: (context, dialog) => Text(
        'You have ${plural(n, 'unsaved change')} in App settings. If you '
        '${signOut ? 'sign out' : 'leave'} now, ${n == 1 ? 'it' : 'they'} '
        'will be lost.',
      ),
      onOk: (dialog) async => true,
    );
    return leave == true;
  }

  /// Says what happened, clear of the save bar if it is still showing.
  void _snack(String message) =>
      showSettingsSnack(message, aboveSaveBar: _changeCount > 0);

  // -------------------------------------------------------------- edits

  void _edited(SettingDef def, Object value) {
    setState(() {
      _draft[def.key] = value;
      _serverErrors.remove(def.key);
      // A switch that makes a text required: its server message goes too.
      for (final other in settingDefs) {
        if (other.requiredIf == def.key) _serverErrors.remove(other.key);
      }
    });
    _syncGuards();
  }

  void _undo(SettingDef def) {
    setState(() => _reset(def));
    _syncGuards();
    acFocus(_focus[def.key]);
  }

  void _discard() {
    setState(() {
      // A value someone else saved meanwhile is now simply the saved one.
      for (final e in _conflicts.entries) {
        _takeTheirs(e.key, e.value);
      }
      _conflicts.clear();
      for (final def in _shown) {
        _reset(def);
      }
      final email = _emailState;
      if (email != null) _applyEmail(email);
    });
    _syncGuards();
    _snack('Changes discarded.');
  }

  void _takeTheirs(String key, _Conflict c) {
    _saved[key] = Setting(
      key: key,
      value: c.theirs,
      version: c.version,
      updatedBy: c.by.isEmpty ? null : c.by,
      updatedAt: DateTime.now(),
      editable: true,
    );
  }

  SettingDef _def(String key) => settingDefs.firstWhere((d) => d.key == key);

  void _keepMine(String key) {
    final c = _conflicts[key];
    if (c == null) return;
    setState(() {
      _takeTheirs(key, c);
      _conflicts.remove(key);
    });
    _syncGuards();
    acFocus(_focus[key]);
    final first = SettingConflictBox.firstName(c.by);
    _snack(
      'Keeping your value. It replaces '
      '${first.isEmpty ? 'theirs' : "$first's"} when you save.',
    );
  }

  void _useTheirs(String key) {
    final c = _conflicts[key];
    if (c == null) return;
    setState(() {
      _takeTheirs(key, c);
      _conflicts.remove(key);
      _reset(_def(key));
    });
    _syncGuards();
    acFocus(_focus[key]);
    final first = SettingConflictBox.firstName(c.by);
    _snack(first.isEmpty ? 'Using their value.' : "Using $first's value.");
  }

  void _reveal(String key) {
    final section = sectionOf(key);
    if (section.id != _section.id) {
      _revealNext = key;
      _go(section);
      return;
    }
    final row = _rows[key]?.currentContext;
    if (row != null) {
      unawaited(
        Scrollable.ensureVisible(
          row,
          alignment: 0.5,
          duration: VtMotion.of(context, VtMotion.state),
        ),
      );
    }
    acFocus(_focus[key]);
  }

  // --------------------------------------------------------------- save

  Future<void> _review() async {
    if (_conflicts.isNotEmpty) return _reveal(_conflicts.keys.first);
    final bad = _invalid;
    if (bad.isNotEmpty) return _reveal(bad.first.key);
    final emailState = _emailState;
    final emailChange = _emailDirty && emailState != null;
    if (emailChange && _emailProblems.isNotEmpty) {
      if (_section.id != emailSectionId) {
        _go(sectionById(emailSectionId));
      }
      _snack(_emailProblems.values.first);
      return;
    }
    final changes = _dirty;
    if (changes.isEmpty && !emailChange) return;
    final emailLines = emailChange
        ? _email.diff(emailState)
        : const <(String, String, String)>[];
    final emailParams = emailChange ? _email.saveParams(emailState) : null;

    final n = changes.length + (emailChange ? 1 : 0);
    final maintOn = _draft['maint'] == true && _saved['maint']?.value != true;
    final risky = changes.where((d) => d.effect == SettingEffect.risk).length;
    final payload = [
      for (final def in changes)
        {
          'key': def.key,
          'value': valueOf(def, _draft[def.key]),
          'version': _saved[def.key]!.version,
        },
    ];
    final api = ref.read(adminApiProvider);

    final outcome = await showAcDialog<_Outcome>(
      context,
      title: 'Save ${plural(n, 'change')}?',
      okLabel: 'Save ${plural(n, 'change')}',
      cancelLabel: 'Keep editing',
      danger: maintOn,
      failureMessage: SettingsPage.saveFailed,
      onReload: _load,
      builder: (context, dialog) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (n, section) in [
            for (final s in settingSections)
              if (changes.any((d) => s.items.contains(d))) s,
          ].indexed) ...[
            Padding(
              padding: EdgeInsets.only(top: n == 0 ? 0 : 16, bottom: 4),
              child: Semantics(
                header: true,
                child: Text(
                  section.title,
                  style: VtText.label.copyWith(color: context.vt.ink),
                ),
              ),
            ),
            for (final (i, def) in [
              for (final d in changes)
                if (section.items.contains(d)) d,
            ].indexed) ...[
              if (i > 0) Divider(height: 1, color: context.vt.line),
              SettingDiffLine(
                def: def,
                before: showValue(def, _saved[def.key]!.value),
                after: showValue(def, _draft[def.key]),
              ),
            ],
          ],
          if (emailChange) ...[
            Padding(
              padding: EdgeInsets.only(
                top: changes.isEmpty ? 0 : 16,
                bottom: 4,
              ),
              child: Semantics(
                header: true,
                child: Text(
                  'Email sending',
                  style: VtText.label.copyWith(color: context.vt.ink),
                ),
              ),
            ),
            for (final (i, (what, before, after)) in emailLines.indexed) ...[
              if (i > 0) Divider(height: 1, color: context.vt.line),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        what,
                        style: VtText.caption.copyWith(color: context.vt.muted),
                      ),
                      Text(
                        '$before becomes $after',
                        style: VtText.body.copyWith(color: context.vt.ink),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            const AcBanner(
              'About a minute after you save, every sign-up confirmation, '
              'password reset and console invite comes from this sender. If '
              'the details are wrong, nobody gets those emails.',
              lead: 'This changes sign-in emails for everyone.',
              kind: AcBannerKind.caution,
            ),
          ],
          if (maintOn) ...[
            const SizedBox(height: 10),
            const AcBanner(
              'Nobody will be able to use the app until you turn it off '
              'again.',
              lead: 'This turns maintenance mode on.',
              kind: AcBannerKind.error,
            ),
          ] else if (risky > 0) ...[
            const SizedBox(height: 10),
            AcBanner(
              '${risky == 1 ? 'One of these' : 'Some of these'} can stop '
              'people using the app or buying Pro if the value is wrong. '
              'Check ${risky == 1 ? 'it' : 'them'} carefully.',
              kind: AcBannerKind.caution,
            ),
          ],
        ],
      ),
      onOk: (dialog) async {
        List<Setting>? saved;
        if (payload.isNotEmpty) {
          try {
            final data = await api.call<List<Object?>>('settings.save', {
              'changes': payload,
            });
            saved = listOf(data, Setting.fromJson);
          } on ApiFailure catch (e) {
            if (e.code == 'conflict') {
              final known = [
                for (final c in SettingConflict.of(e))
                  if (_saved.containsKey(c.key)) c,
              ];
              if (known.isNotEmpty) return _Conflicted(known);
            }
            if (e.code == 'invalid') {
              final errors = _fieldErrors(e);
              if (errors.isNotEmpty) return _Refused(errors);
              throw AcDialogError(
                e.message.isEmpty
                    ? "Some values can't be saved, so nothing was saved."
                    : e.message,
              );
            }
            if (e.code == 'forbidden') {
              throw const AcDialogError(
                'You have view-only access, so nothing was saved.',
              );
            }
            _recheckIfSignedOut(e);
            rethrow;
          }
        }
        if (emailParams == null) return _Saved(saved);
        try {
          final data = await api.call<Json>('email.save', emailParams);
          return _Saved(saved, email: EmailState.fromJson(data));
        } on ApiFailure catch (e) {
          _recheckIfSignedOut(e);
          // Supabase took the change but the console could not record it,
          // or the set-up has changed: say it as the server did, and look
          // again.
          if (e.code == 'partial' || e.code == 'setup_missing') {
            return _Saved(
              saved,
              emailError: e.message.isEmpty
                  ? 'Reload before changing it again.'
                  : e.message,
              emailReload: true,
            );
          }
          final why = switch (e.code) {
            'conflict' =>
              'Someone else changed the email settings while you were '
                  'editing. Reload to see them.',
            'offline' => "You're offline. Reconnect and try again.",
            _ when e.message.isNotEmpty => e.message,
            _ => 'Try again in a minute.',
          };
          // Nothing else was part of this save: the dialog says why.
          if (saved == null) {
            throw AcDialogError("The email change wasn't saved. $why");
          }
          return _Saved(saved, emailError: why);
        }
      },
    );
    if (outcome == null || !mounted) return;

    switch (outcome) {
      case _Saved(
        :final settings,
        :final email,
        :final emailError,
        :final emailReload,
      ):
        setState(() {
          if (settings != null) _apply(settings);
          if (email != null) _applyEmail(email);
        });
        _markNav();
        _syncGuards();
        _snack(switch ((emailError, emailReload, settings != null)) {
          (null, _, _) => SettingsPage.savedMessage,
          (final why?, true, _) => why,
          (final why?, false, _) =>
            "Your other changes were saved. The email change wasn't saved: "
                '$why',
        });
        if (emailReload) unawaited(_loadEmail());
      case _Conflicted(:final conflicts):
        setState(() {
          for (final c in conflicts) {
            _conflicts[c.key] = _Conflict(
              base: _saved[c.key]!.value,
              theirs: c.theirs,
              by: c.theirsBy,
              version: c.version,
            );
          }
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _conflicts.isNotEmpty) _reveal(_conflicts.keys.first);
        });
      case _Refused(:final errors):
        setState(() => _serverErrors.addAll(errors));
        _reveal(errors.keys.first);
    }
  }

  /// `details.errors` of a refused save, for the settings on this page.
  Map<String, String> _fieldErrors(ApiFailure e) {
    final raw = e.details?['errors'];
    final out = <String, String>{};
    if (raw is! List) return out;
    for (final item in raw) {
      if (item is! Map) continue;
      final key = item['key'];
      final message = item['message'];
      if (key is String &&
          message is String &&
          message.isNotEmpty &&
          _saved[key]?.editable == true &&
          settingDefs.any((d) => d.key == key)) {
        out[key] = message;
      }
    }
    return out;
  }

  // -------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final (title, lead) = pageHeads['/settings']!;
    final canWrite = ref.watch(canWriteProvider);

    if (_loading) {
      return AcPage(
        title: title,
        lead: lead,
        child: const AcPageState.loading(),
      );
    }
    if (_failed) {
      return AcPage(
        title: title,
        lead: lead,
        child: AcPageState.error(onRetry: _load),
      );
    }

    final changeCount = _changeCount;
    final problems =
        _invalid.length + (_emailDirty ? _emailProblems.length : 0);
    return AcPage(
      title: title,
      lead: lead,
      saveBar: changeCount == 0
          ? null
          : AcSaveBar(
              message: plural(changeCount, 'unsaved change'),
              error: _conflicts.isNotEmpty
                  ? 'Choose which value to keep before saving'
                  : problems > 0
                  ? 'Fix ${plural(problems, 'problem')} before saving'
                  : null,
              onDiscard: _discard,
              onSave: _review,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AcBanner(SettingsPage.liveNote, icon: Icons.bolt),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, box) {
              final section = _section;
              final body = _sectionBody(context, section, canWrite: canWrite);
              if (box.maxWidth >= _sideListFrom) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 260,
                      child: _SectionList(
                        current: section,
                        summary: _summary,
                        marks: _marks,
                        onOpen: _go,
                      ),
                    ),
                    const SizedBox(width: 32),
                    Expanded(child: body),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionButton(current: section, onPressed: _openSheet),
                  const SizedBox(height: 20),
                  body,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// Below this much room the list of sections becomes a button.
  static const double _sideListFrom = 760;

  /// One line under a section's name in the list, from saved values.
  String _summary(SettingGroup section) {
    Object? v(String key) => _saved[key]?.value;
    switch (section.id) {
      case 'plans':
        return '${v('freePlans')} free ${v('freePlans') == 1 ? 'plan' : 'plans'}. '
            '${v('shareProOnly') == true ? 'Sharing is Pro only.' : 'Everyone can share.'}';
      case 'links':
        final email = '${v('supportEmail') ?? ''}';
        return email.isEmpty ? 'Not set yet' : 'Support: $email';
      case 'limits':
        final cap = v('dailyCap');
        return '${v('timeout')} seconds, ${v('attempts')} '
            '${v('attempts') == 1 ? 'try' : 'tries'}, $cap '
            '${cap == 1 ? 'plan' : 'plans'} a day';
      case 'availability':
        return v('maint') == true
            ? 'Maintenance mode is on'
            : 'Open to everyone';
      case 'announcement':
        return v('annOn') == true ? 'On' : 'Off';
      case 'subscription':
        return '${v('rcEntitlement')}, ${v('rcPackage')}';
      case emailSectionId:
        final e = _emailState;
        if (e == null) return _emailFailed ? "Couldn't read" : '';
        if (e.setup == 'missing_token') return 'Needs one-time set-up';
        if (!e.ready) return "Couldn't read";
        return e.customInUse
            ? 'Your provider, ${e.live?.senderEmail ?? e.saved?.senderEmail ?? ''}'
            : 'Built-in sender, ${EmailSection.builtinLimit} an hour';
    }
    return '';
  }

  /// What needs attention in a section: unsaved edits, problems, and
  /// whether its saved state is worth a warning.
  ({int unsaved, int problems, bool warn}) _marks(SettingGroup section) {
    final canWrite = _canWrite;
    final shown = [
      for (final d in section.items)
        if (_saved[d.key]?.editable ?? false) d,
    ];
    if (section.id == emailSectionId) {
      final dirty = _emailDirty;
      return (
        unsaved: dirty ? 1 : 0,
        problems: dirty ? (Map.of(_emailProblems)..remove('test')).length : 0,
        warn:
            _emailState?.setup == 'missing_token' ||
            (_emailState?.ready == true && !_emailState!.customInUse),
      );
    }
    return (
      unsaved: canWrite
          ? shown
                .where((d) => isChanged(d, _draft[d.key], _saved[d.key]!.value))
                .length
          : 0,
      problems: canWrite
          ? shown
                .where(
                  (d) => _errorOf(d) != null || _conflicts.containsKey(d.key),
                )
                .length
          : 0,
      warn:
          (section.id == 'availability' && _saved['maint']?.value == true) ||
          (section.id == emailSectionId &&
              (_emailState?.setup == 'missing_token' ||
                  (_emailState?.ready == true && !_emailState!.customInUse))),
    );
  }

  Future<void> _openSheet() async {
    final chosen = await showModalBottomSheet<SettingGroup>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.vt.surface,
      builder: (sheet) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: SingleChildScrollView(
          child: _SectionList(
            current: _section,
            summary: _summary,
            marks: _marks,
            onOpen: (s) => Navigator.of(sheet).pop(s),
            closable: true,
          ),
        ),
      ),
    );
    if (chosen != null && mounted) _go(chosen);
  }

  Future<void> _copyLink(SettingGroup section) async {
    final link = Uri.base.replace(
      path: '/settings',
      queryParameters: {'section': section.id},
      fragment: '',
    );
    try {
      await Clipboard.setData(ClipboardData(text: '$link'.replaceAll('#', '')));
      _snack('Link copied.');
    } catch (_) {
      _snack("We couldn't copy the link.");
    }
  }

  Widget _sectionBody(
    BuildContext context,
    SettingGroup section, {
    required bool canWrite,
  }) {
    final c = context.vt;
    final note = section.note;
    final i = settingSections.indexOf(section);
    final prev = i > 0 ? settingSections[i - 1] : null;
    final next = i < settingSections.length - 1 ? settingSections[i + 1] : null;
    return Column(
      key: ValueKey('section-${section.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.start,
          spacing: 16,
          runSpacing: 4,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      section.title,
                      style: VtText.titleM.copyWith(color: c.ink),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    section.desc,
                    style: VtText.body.copyWith(color: c.muted),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 4),
                    Text(note, style: VtText.caption.copyWith(color: c.muted)),
                  ],
                ],
              ),
            ),
            AcLink(
              'Copy link to this section',
              small: true,
              onPressed: () => _copyLink(section),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (section.id == emailSectionId)
          _emailSection(context, canWrite: canWrite)
        else
          _group(context, section, canWrite: canWrite),
        const SizedBox(height: 28),
        Divider(height: 1, color: c.line),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (prev != null)
              Expanded(child: _Step('Previous', prev, onOpen: _go))
            else
              const Spacer(),
            if (next != null)
              Expanded(child: _Step('Next', next, onOpen: _go, end: true))
            else
              const Spacer(),
          ],
        ),
      ],
    );
  }

  Widget _emailSection(BuildContext context, {required bool canWrite}) =>
      EmailSection(
        state: _emailState,
        loading: _emailLoading,
        failed: _emailFailed,
        draft: _email,
        problems: _emailDirty ? _emailProblems : const {},
        isOwner: ref.watch(isOwnerProvider),
        canTest: canWrite,
        testing: _emailTesting,
        checking: _emailChecking,
        stillMissing: _emailStillMissing,
        onReload: _loadEmail,
        onCheckAgain: () => _loadEmail(check: true),
        onTest: _sendTest,
        onRemove: _removeSaved,
      );

  Widget _group(
    BuildContext context,
    SettingGroup group, {
    required bool canWrite,
  }) {
    final c = context.vt;
    final items = [
      for (final def in group.items)
        if (_saved[def.key]?.editable ?? false) def,
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return AcPanel(
      flush: true,
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, def) in items.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
              _row(context, def, canWrite: canWrite, room: box.maxWidth),
            ],
            if (group.preview == SettingPreview.maintenance)
              MaintenancePreview(
                on: _draft['maint'] == true,
                message: '${_draft['maintMsg'] ?? ''}',
              ),
            if (group.preview == SettingPreview.announcement)
              AnnouncementPreview(
                on: _draft['annOn'] == true,
                message: '${_draft['annMsg'] ?? ''}',
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    SettingDef def, {
    required bool canWrite,
    required double room,
  }) {
    final c = context.vt;
    final saved = _saved[def.key]!;
    final draft = _draft[def.key];
    final changed = canWrite && isChanged(def, draft, saved.value);
    final error = canWrite ? _errorOf(def) : null;
    final conflict = _conflicts[def.key];
    final caption = VtText.caption.copyWith(color: c.muted);
    final help = def.key == 'minVersion'
        ? '${def.help} The newest version in the stores is $_latest.'
        : def.help;

    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ExcludeSemantics(
              child: Text(
                def.label,
                style: VtText.label.copyWith(color: c.ink),
              ),
            ),
            SettingEffectPill(def.effect),
          ],
        ),
        if (help.isNotEmpty) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(help, style: caption),
          ),
        ],
      ],
    );

    final Widget control;
    switch (def.type) {
      case SettingType.toggle:
        control = SettingSwitch(
          settingKey: def.key,
          label: def.label,
          value: draft == true,
          focusNode: _focus[def.key],
          onChanged: canWrite ? (v) => _edited(def, v) : null,
        );
      case SettingType.number:
        final prefix = def.prefix;
        control = Row(
          children: [
            if (prefix != null) ...[
              Text(prefix, style: VtText.body.copyWith(color: c.muted)),
              const SizedBox(width: 10),
            ],
            SizedBox(
              width: 96,
              child: SettingInput(
                settingKey: def.key,
                label: def.label,
                controller: _text[def.key]!,
                focusNode: _focus[def.key],
                enabled: canWrite,
                invalid: error != null,
                maxLength: '${def.max}'.length,
                keyboardType: TextInputType.number,
                onChanged: (v) => _edited(def, v),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                def.suffix ?? '',
                style: VtText.body.copyWith(color: c.muted),
              ),
            ),
          ],
        );
      default:
        control = SettingInput(
          settingKey: def.key,
          label: def.label,
          controller: _text[def.key]!,
          focusNode: _focus[def.key],
          enabled: canWrite,
          invalid: error != null,
          maxLength: def.maxLen > 0 ? def.maxLen : null,
          maxLines: def.type == SettingType.textarea ? 3 : 1,
          keyboardType: switch (def.type) {
            SettingType.url => TextInputType.url,
            SettingType.email => TextInputType.emailAddress,
            SettingType.textarea => TextInputType.multiline,
            _ => TextInputType.text,
          },
          onChanged: (v) => _edited(def, v),
        );
    }

    final by = saved.updatedBy;
    final at = saved.updatedAt;
    final when = at == null ? null : agoText(at, DateTime.now());
    final meta = by == null && when == null
        ? 'Not changed yet'
        : 'Last changed${by == null ? '' : ' by $by'}'
              '${by != null && when != null ? ',' : ''}'
              '${when == null ? '' : ' $when'}';

    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        control,
        if (error != null) ...[const SizedBox(height: 6), AcErrorText(error)],
        if (def.type == SettingType.textarea) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${'${draft ?? ''}'.length} of ${def.maxLen} characters',
              style: caption,
            ),
          ),
        ],
        const SizedBox(height: 6),
        if (changed)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Not saved yet. Was: '),
                    TextSpan(
                      text: showValue(def, saved.value),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontVariations: [FontVariation('wght', 600)],
                      ),
                    ),
                    const TextSpan(text: '. '),
                  ],
                ),
                style: VtText.caption.copyWith(color: c.ink),
              ),
              Semantics(
                label: 'Undo the change to ${def.label}',
                child: AcLink('Undo', small: true, onPressed: () => _undo(def)),
              ),
            ],
          ),
        Text(meta, style: caption),
        if (conflict != null)
          SettingConflictBox(
            by: conflict.by,
            base: showValue(def, conflict.base),
            theirs: showValue(def, conflict.theirs),
            mine: showValue(def, draft),
            onMine: () => _keepMine(def.key),
            onTheirs: () => _useTheirs(def.key),
          ),
      ],
    );

    final stacked = room < 600;
    return Padding(
      key: _rows[def.key],
      padding: EdgeInsets.symmetric(
        horizontal: stacked ? 18 : 24,
        vertical: stacked ? 18 : 20,
      ),
      child:
          room < 640 ||
              MediaQuery.sizeOf(context).width <= AcBreakpoints.gateSplit
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [label, const SizedBox(height: 8), controls],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: label),
                const SizedBox(width: 32),
                Expanded(child: controls),
              ],
            ),
    );
  }
}

/// The sections of App settings, grouped, with the current one marked.
class _SectionList extends StatelessWidget {
  const _SectionList({
    required this.current,
    required this.summary,
    required this.marks,
    required this.onOpen,
    this.closable = false,
  });

  final SettingGroup current;
  final String Function(SettingGroup) summary;
  final ({int unsaved, int problems, bool warn}) Function(SettingGroup) marks;
  final ValueChanged<SettingGroup> onOpen;

  /// In the sheet: a close button beside the heading.
  final bool closable;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
      child: Text(text, style: VtText.caption.copyWith(color: c.muted)),
    );
    return Semantics(
      key: const ValueKey('settings-sections'),
      container: true,
      explicitChildNodes: true,
      label: 'App settings sections',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (closable)
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'App settings sections',
                        style: VtText.titleS.copyWith(color: c.ink),
                      ),
                    ),
                  ),
                ),
                AcIconButton(
                  icon: Icons.close,
                  label: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          heading('In the app'),
          for (final s in settingSections)
            if (!s.connection) _item(context, s),
          heading('Connections, change with care'),
          for (final s in settingSections)
            if (s.connection) _item(context, s),
        ],
      ),
    );
  }

  Widget _item(BuildContext context, SettingGroup s) {
    final c = context.vt;
    final on = s.id == current.id;
    final m = marks(s);
    final line = summary(s);
    final flags = [
      if (m.unsaved > 0) '${m.unsaved} unsaved',
      if (m.problems > 0) plural(m.problems, 'problem'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? c.brandContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onOpen(s),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s.title,
                      style: VtText.label.copyWith(
                        color: on ? c.onBrandContainer : c.ink,
                      ),
                    ),
                    if (line.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (m.warn) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 2, right: 6),
                              child: Icon(
                                Icons.warning_amber_rounded,
                                size: 16,
                                color: c.caution,
                              ),
                            ),
                          ],
                          Expanded(
                            child: Text(
                              line,
                              style: VtText.caption.copyWith(
                                color: m.warn ? c.caution : c.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (flags.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          flags.join(', '),
                          style: VtText.caption.copyWith(
                            color: m.problems > 0 ? c.error : c.ink,
                            fontWeight: FontWeight.w600,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Section 3 of 7": opens the list of sections in a sheet when narrow.
class _SectionButton extends StatelessWidget {
  const _SectionButton({required this.current, required this.onPressed});

  final SettingGroup current;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final n = settingSections.indexOf(current) + 1;
    return Semantics(
      button: true,
      label:
          'Section $n of ${settingSections.length}, ${current.title}, '
          'choose another section',
      excludeSemantics: true,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.lineStrong),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Section $n of ${settingSections.length}',
                          style: VtText.caption.copyWith(color: c.muted),
                        ),
                        Text(
                          current.title,
                          style: VtText.label.copyWith(color: c.ink),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.expand_more, color: c.ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Previous" or "Next", with the section's name as the link.
class _Step extends StatelessWidget {
  const _Step(
    this.word,
    this.section, {
    required this.onOpen,
    this.end = false,
  });

  final String word;
  final SettingGroup section;
  final ValueChanged<SettingGroup> onOpen;
  final bool end;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(word, style: VtText.caption.copyWith(color: context.vt.muted)),
      AcLink(section.title, onPressed: () => onOpen(section)),
    ],
  );
}
