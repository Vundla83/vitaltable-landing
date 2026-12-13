import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import 'setting_defs.dart';

const viewOnlyReason = 'You have view-only access';

const _semiBold = TextStyle(
  fontWeight: FontWeight.w600,
  fontVariations: [FontVariation('wght', 600)],
);

/// The tag next to a setting's label saying who a change reaches.
class SettingEffectPill extends StatelessWidget {
  const SettingEffectPill(this.effect, {super.key});

  final SettingEffect effect;

  @override
  Widget build(BuildContext context) => switch (effect) {
    SettingEffect.firstPlan => const AcPill(
      "People who haven't made a plan yet",
    ),
    SettingEffect.live => const AcPill(
      'Live',
      tone: AcTone.ok,
      icon: Icons.bolt,
    ),
    SettingEffect.risk => const AcPill(
      'Live, can lock people out',
      tone: AcTone.warn,
      icon: Icons.warning_amber_rounded,
    ),
    SettingEffect.console => const AcPill('Console only'),
  };
}

/// A setting's text input. Its label is drawn by the row (to the left on a
/// wide screen), so unlike `AcTextField` this draws the box only; [label]
/// is its accessible name.
class SettingInput extends StatelessWidget {
  const SettingInput({
    super.key,
    required this.settingKey,
    required this.label,
    required this.controller,
    this.focusNode,
    this.enabled = true,
    this.invalid = false,
    this.maxLength,
    this.maxLines = 1,
    this.keyboardType,
    this.onChanged,
  });

  final String settingKey;
  final String label;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool enabled;
  final bool invalid;
  final int? maxLength;
  final int maxLines;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(VtRadius.m),
      borderSide: BorderSide(color: color, width: width),
    );
    final field = Semantics(
      label: label,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        enabled: enabled,
        maxLines: maxLines,
        minLines: maxLines > 1 ? maxLines : null,
        keyboardType: keyboardType,
        onChanged: onChanged,
        autocorrect: false,
        enableSuggestions: maxLines > 1,
        inputFormatters: [
          if (maxLength != null) LengthLimitingTextInputFormatter(maxLength),
        ],
        style: VtText.body.copyWith(color: enabled ? c.ink : c.muted),
        cursorColor: c.brand,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: enabled ? c.surface : c.sunken,
          constraints: const BoxConstraints(minHeight: kAcControl),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          enabledBorder: invalid ? border(c.error, 2) : border(c.lineStrong, 1),
          disabledBorder: border(c.line, 1),
          focusedBorder: border(invalid ? c.error : c.brand, 2),
        ),
      ),
    );
    return enabled ? field : Tooltip(message: viewOnlyReason, child: field);
  }
}

/// An on/off switch, drawn as in the mockup (52 by 32) inside a 44-high
/// target, with "On" or "Off" written beside it. A null [onChanged]
/// disables it.
class SettingSwitch extends StatefulWidget {
  const SettingSwitch({
    super.key,
    required this.settingKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.focusNode,
  });

  final String settingKey;
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final FocusNode? focusNode;

  @override
  State<SettingSwitch> createState() => _SettingSwitchState();
}

class _SettingSwitchState extends State<SettingSwitch> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final on = widget.value;
    final enabled = widget.onChanged != null;
    final time = VtMotion.of(context, VtMotion.state);
    final row = Semantics(
      label: widget.label,
      toggled: on,
      enabled: enabled,
      container: true,
      excludeSemantics: true,
      onTap: enabled ? () => widget.onChanged!(!on) : null,
      child: InkWell(
        focusNode: widget.focusNode,
        onTap: enabled ? () => widget.onChanged!(!on) : null,
        onFocusChange: (f) => setState(() => _focused = f),
        borderRadius: BorderRadius.circular(VtRadius.m),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: Opacity(
          opacity: enabled ? 1 : 0.55,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kAcControl),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(VtRadius.full),
                    border: Border.all(
                      color: _focused ? c.ink : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: AnimatedContainer(
                    duration: time,
                    width: 52,
                    height: 32,
                    padding: const EdgeInsets.all(4),
                    alignment: on
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: on ? c.brand : c.surface,
                      borderRadius: BorderRadius.circular(VtRadius.full),
                      border: Border.all(
                        color: on ? c.brand : c.lineStrong,
                        width: 2,
                      ),
                    ),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: on ? c.onBrand : c.lineStrong,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: VtSpace.x2),
                Text(
                  on ? 'On' : 'Off',
                  style: VtText.body.copyWith(color: c.ink),
                ),
                const SizedBox(width: VtSpace.x2),
              ],
            ),
          ),
        ),
      ),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: enabled ? row : Tooltip(message: viewOnlyReason, child: row),
    );
  }
}

/// Shown under a field that someone else saved while this person was
/// editing it: what it was, what they saved, what is typed here, and the
/// two ways out.
class SettingConflictBox extends StatelessWidget {
  const SettingConflictBox({
    super.key,
    required this.by,
    required this.base,
    required this.theirs,
    required this.mine,
    required this.onMine,
    required this.onTheirs,
  });

  /// Who saved the other value; empty when the server could not say.
  final String by;
  final String base;
  final String theirs;
  final String mine;
  final VoidCallback onMine;
  final VoidCallback onTheirs;

  /// "Dana" from "Dana Okafor"; empty when [by] is.
  static String firstName(String by) => by.trim().split(' ').first;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final first = firstName(by);
    final known = first.isNotEmpty;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.cautionContainer,
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text:
                        '${known ? by.trim() : 'Another admin'} changed this '
                        'a moment ago, while you were editing.',
                    style: _semiBold,
                  ),
                  TextSpan(
                    text:
                        ' It was $base when you started. '
                        '${known ? first : 'They'} saved $theirs. You have '
                        '$mine, not saved yet. Choose which to keep.',
                  ),
                ],
              ),
              style: VtText.body.copyWith(color: c.caution),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AcButton(
                  label: 'Keep mine',
                  kind: AcButtonKind.secondary,
                  small: true,
                  onPressed: onMine,
                ),
                AcButton(
                  label: known
                      ? "Use $first's ($theirs)"
                      : 'Use theirs ($theirs)',
                  kind: AcButtonKind.secondary,
                  small: true,
                  onPressed: onTheirs,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A small phone outline for the two previews.
class _Phone extends StatelessWidget {
  const _Phone({required this.children, this.centred = false});

  final List<Widget> children;
  final bool centred;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return ExcludeSemantics(
      child: Container(
        width: 232,
        constraints: const BoxConstraints(minHeight: 176),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: c.canvas,
          border: Border.all(color: const Color(0xFF0E110F), width: 6),
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: centred
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.phone,
    required this.title,
    required this.note,
  });

  final Widget phone;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final stacked = AcBreakpoints.stacked(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: VtText.label.copyWith(color: c.ink)),
        const SizedBox(height: 4),
        Semantics(
          liveRegion: true,
          child: Text(note, style: VtText.caption.copyWith(color: c.muted)),
        ),
      ],
    );
    return Container(
      decoration: BoxDecoration(
        color: c.canvas,
        border: Border(top: BorderSide(color: c.line)),
      ),
      padding: EdgeInsets.all(stacked ? 18 : 24).copyWith(top: 20, bottom: 20),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                phone,
                const SizedBox(height: VtSpace.x4),
                text,
              ],
            )
          : Row(
              children: [
                phone,
                const SizedBox(width: VtSpace.x6),
                Expanded(child: text),
              ],
            ),
    );
  }
}

/// How the announcement banner looks in the app, live as it is typed.
class AnnouncementPreview extends StatelessWidget {
  const AnnouncementPreview({
    super.key,
    required this.on,
    required this.message,
  });

  final bool on;
  final String message;

  static const showingNote =
      "The banner sits above the list of plans. People can't dismiss it, so "
      'keep it short and take it down when it is no longer true.';
  static const hiddenNote =
      'No banner is showing. Turn the announcement on and write a message to '
      'preview it.';

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final showing = on && message.trim().isNotEmpty;
    Widget card(List<double> bars) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(VtRadius.m),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, w) in bars.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            FractionallySizedBox(
              widthFactor: w,
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  color: i == 0 ? c.line : c.sunken,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return _PreviewRow(
      title: 'How it looks in the app',
      note: showing ? showingNote : hiddenNote,
      phone: _Phone(
        children: [
          Text('Your plans', style: VtText.titleS.copyWith(color: c.ink)),
          const SizedBox(height: 10),
          if (showing) ...[
            Container(
              key: const ValueKey('announcement-preview'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: c.sunken,
                borderRadius: BorderRadius.circular(VtRadius.s),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.info_outline, size: 16, color: c.ink),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: VtText.caption.copyWith(
                        color: c.ink,
                        height: 18 / 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          card(const [0.55, 1, 1]),
          const SizedBox(height: 10),
          card(const [0.55, 1]),
        ],
      ),
    );
  }
}

/// What people see in maintenance mode, live as the message is typed.
class MaintenancePreview extends StatelessWidget {
  const MaintenancePreview({
    super.key,
    required this.on,
    required this.message,
  });

  final bool on;
  final String message;

  static const onNote =
      'Maintenance mode is set to on. Once saved, everyone sees this screen '
      'instead of the app.';
  static const offNote = 'Maintenance mode is off. This is a preview only.';

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return _PreviewRow(
      title: 'What people see in maintenance mode',
      note: on ? onNote : offNote,
      phone: _Phone(
        centred: true,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.brandContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.eco_outlined,
              size: 20,
              color: c.onBrandContainer,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "We'll be back soon",
            textAlign: TextAlign.center,
            style: VtText.titleS.copyWith(color: c.ink),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            key: const ValueKey('maintenance-preview'),
            textAlign: TextAlign.center,
            style: VtText.caption.copyWith(color: c.muted, height: 18 / 14),
          ),
        ],
      ),
    );
  }
}

/// One line of the "Review and save" list: the setting, then what it was
/// (struck through) and what it becomes.
class SettingDiffLine extends StatelessWidget {
  const SettingDiffLine({
    super.key,
    required this.def,
    required this.before,
    required this.after,
  });

  final SettingDef def;
  final String before;
  final String after;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Semantics(
      container: true,
      label: '${def.label}: $before becomes $after',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(def.label, style: VtText.label.copyWith(color: c.ink)),
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: before,
                    style: TextStyle(
                      color: c.muted,
                      decoration: TextDecoration.lineThrough,
                      decorationColor: c.muted,
                    ),
                  ),
                  TextSpan(text: ' becomes $after'),
                ],
              ),
              style: VtText.body.copyWith(color: c.ink),
            ),
          ],
        ),
      ),
    );
  }
}

/// A snackbar that sits above the save bar when one is showing. The
/// console's usual one floats at the bottom edge, where it would cover
/// "Discard" and "Review and save".
void showSettingsSnack(String message, {required bool aboveSaveBar}) {
  final context = acRootNavigatorKey.currentContext;
  if (context == null) return;
  showAcSnack(
    message,
    lift: !aboveSaveBar ? 0 : (AcBreakpoints.stacked(context) ? 134.0 : 80.0),
  );
}
