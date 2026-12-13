import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vt_design/vt_design.dart';

import '../platform/browser.dart' as browser;

/// Widths at which the console's layout changes, from the mockup's CSS.
abstract final class AcBreakpoints {
  /// At or below this, tables stack into cards and panels tighten.
  static const double stack = 720;

  /// Below this, the side navigation becomes a drawer.
  static const double drawer = 1024;

  /// At or below this, the sign-in screen drops its side band on top.
  static const double gateSplit = 900;

  static bool stacked(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= stack;
}

/// Control height for mouse use. Small controls draw at 36 but keep a
/// 44-high hit area.
const double kAcControl = 44;
const double kAcControlSmall = 36;

/// The colour families used for status.
enum AcTone { neutral, ok, warn, bad, pro }

(Color bg, Color fg) _toneColors(VtColors c, AcTone tone) => switch (tone) {
  AcTone.neutral => (c.sunken, c.ink),
  AcTone.ok => (c.brandContainer, c.onBrandContainer),
  AcTone.warn => (c.cautionContainer, c.caution),
  AcTone.bad => (c.errorContainer, c.error),
  AcTone.pro => (c.accent, c.onAccent),
};

enum AcButtonKind {
  primary,
  secondary,
  text,
  danger,
  dangerOutline,
  dangerText,
}

/// The console's button: sized to its label and 44 high (the phone app's
/// `VtButton` is full width and 52 high).
///
/// ```dart
/// AcButton(label: 'Save name', kind: AcButtonKind.secondary, onPressed: save)
/// AcButton(label: 'Sign in', expand: true, loading: busy, onPressed: submit)
/// ```
///
/// A null [onPressed] draws the disabled state; give [disabledReason] so a
/// Viewer can find out why ("You have view-only access"). While [loading]
/// the label stays, a spinner shows and presses are ignored.
class AcButton extends StatelessWidget {
  const AcButton({
    super.key,
    required this.label,
    this.onPressed,
    this.kind = AcButtonKind.primary,
    this.icon,
    this.loading = false,
    this.small = false,
    this.expand = false,
    this.disabledReason,
  });

  final String label;
  final VoidCallback? onPressed;
  final AcButtonKind kind;
  final IconData? icon;
  final bool loading;
  final bool small;
  final bool expand;
  final String? disabledReason;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final enabled = onPressed != null;
    final (Color bg, Color fg, Color hover, Color? border) = switch (kind) {
      AcButtonKind.primary => (c.brand, c.onBrand, c.brandPressed, null),
      AcButtonKind.secondary => (c.surface, c.ink, c.sunken, c.lineStrong),
      AcButtonKind.text => (
        Colors.transparent,
        c.brand,
        c.brandContainer,
        null,
      ),
      AcButtonKind.danger => (c.error, c.onError, c.error, null),
      AcButtonKind.dangerOutline => (
        c.surface,
        c.error,
        c.errorContainer,
        c.error,
      ),
      AcButtonKind.dangerText => (
        Colors.transparent,
        c.error,
        c.errorContainer,
        null,
      ),
    };
    final restBg = enabled ? bg : c.sunken;
    final restFg = enabled ? fg : c.muted;

    Widget button = TextButton(
      onPressed: enabled && !loading ? onPressed : null,
      style: ButtonStyle(
        animationDuration: VtMotion.of(context, VtMotion.press),
        minimumSize: WidgetStatePropertyAll(
          Size(0, small ? kAcControlSmall : kAcControl),
        ),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: small ? 14 : 18, vertical: 8),
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: WidgetStatePropertyAll(VtText.label),
        foregroundColor: WidgetStatePropertyAll(restFg),
        iconColor: WidgetStatePropertyAll(restFg),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) =>
              enabled &&
                  (s.contains(WidgetState.hovered) ||
                      s.contains(WidgetState.pressed))
              ? hover
              : restBg,
        ),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused)
              ? BorderSide(color: enabled ? c.ink : c.muted, width: 2)
              : (border != null && enabled
                    ? BorderSide(color: border)
                    : BorderSide.none),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VtRadius.m),
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading) ...[
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: restFg,
                semanticsLabel: 'Working',
              ),
            ),
            const SizedBox(width: VtSpace.x2),
          ] else if (icon != null) ...[
            Icon(icon, size: 20),
            const SizedBox(width: VtSpace.x2),
          ],
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
    if (!enabled && disabledReason != null) {
      button = Tooltip(message: disabledReason, child: button);
    }
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// An underlined text link that acts like a button.
///
/// ```dart
/// AcLink('Forgot your password?', onPressed: () => context.go('/forgot'))
/// ```
class AcLink extends StatelessWidget {
  const AcLink(this.label, {super.key, this.onPressed, this.small = false});

  final String label;
  final VoidCallback? onPressed;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final color = onPressed == null ? c.muted : c.brand;
    final style = (small ? VtText.caption : VtText.label).copyWith(
      color: color,
      height: 1.5,
      decoration: onPressed == null ? null : TextDecoration.underline,
      decorationColor: color,
    );
    return TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, kAcControl)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 4),
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        alignment: Alignment.centerLeft,
        overlayColor: WidgetStatePropertyAll(c.brand.withValues(alpha: 0.08)),
        side: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused)
              ? BorderSide(color: c.brand, width: 2)
              : BorderSide.none,
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      child: Text(label, style: style),
    );
  }
}

/// A round 44px icon button. [label] is its accessible name and tooltip.
class AcIconButton extends StatelessWidget {
  const AcIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.onPressed,
    this.size = kAcControl,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return IconButton(
      onPressed: onPressed,
      tooltip: label,
      icon: Icon(icon, size: 22),
      color: c.ink,
      hoverColor: c.line,
      constraints: BoxConstraints.tightFor(width: size, height: size),
      style: ButtonStyle(
        side: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.focused)
              ? BorderSide(color: c.brand, width: 2)
              : BorderSide.none,
        ),
      ),
    );
  }
}

/// An inline error line: icon plus text, announced when it appears.
class AcErrorText extends StatelessWidget {
  const AcErrorText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.warning_amber_rounded, size: 18, color: c.error),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: VtText.caption.copyWith(color: c.error)),
          ),
        ],
      ),
    );
  }
}

/// A labelled text input, 44 high. The label is always visible above the
/// field and is the field's accessible name. An [error] replaces the
/// [hint], is shown with an icon and is announced.
///
/// ```dart
/// AcTextField(label: 'Email address', controller: email, error: emailError,
///   keyboardType: TextInputType.emailAddress,
///   autofillHints: const [AutofillHints.username])
/// AcTextField(label: 'Password', controller: pw, obscure: true)
/// AcTextField(label: 'Email address', controller: e, enabled: false,
///   hint: "It can't be changed here.")
/// ```
class AcTextField extends StatelessWidget {
  const AcTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.error,
    this.invalid = false,
    this.placeholder,
    this.obscure = false,
    this.enabled = true,
    this.maxLength,
    this.maxLines = 1,
    this.keyboardType,
    this.autofillHints,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? error;

  /// Draws the error border without a message of its own (when one
  /// message below the form covers several fields).
  final bool invalid;
  final String? placeholder;
  final bool obscure;
  final bool enabled;
  final int? maxLength;
  final int maxLines;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final error = this.error;
    final hasError = (error != null && error.isNotEmpty) || invalid;
    final hint = this.hint;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(VtRadius.m),
      borderSide: BorderSide(color: color, width: width),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(label, style: VtText.label.copyWith(color: c.ink)),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: _FocusWhenReady(
            node: focusNode,
            enabled: autofocus,
            builder: (focusNode) => TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              obscureText: obscure,
              maxLines: obscure ? 1 : maxLines,
              keyboardType: keyboardType,
              autofillHints: enabled ? autofillHints : null,
              onChanged: onChanged,
              // Enter submits but keeps the field focused and connected to the
              // keyboard: the default (unfocus, then refocus on an error)
              // leaves a browser field that ignores the next Enter.
              onEditingComplete: onSubmitted == null || controller == null
                  ? null
                  : () => onSubmitted!(controller!.text),
              onSubmitted: controller == null ? onSubmitted : null,
              autocorrect: false,
              enableSuggestions: !obscure,
              inputFormatters: [
                if (maxLength != null)
                  LengthLimitingTextInputFormatter(maxLength),
                ...?inputFormatters,
              ],
              style: VtText.body.copyWith(color: enabled ? c.ink : c.muted),
              cursorColor: c.brand,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: enabled ? c.surface : c.sunken,
                hintText: placeholder,
                hintStyle: VtText.body.copyWith(color: c.muted),
                constraints: const BoxConstraints(minHeight: kAcControl),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                enabledBorder: hasError
                    ? border(c.error, 2)
                    : border(c.lineStrong, 1),
                disabledBorder: border(c.line, 1),
                focusedBorder: border(hasError ? c.error : c.brand, 2),
              ),
            ),
          ),
        ),
        if (error != null && error.isNotEmpty) ...[
          const SizedBox(height: 6),
          AcErrorText(error),
        ] else if (hint != null && hint.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(hint, style: VtText.caption.copyWith(color: c.muted)),
        ],
      ],
    );
  }
}

/// The 6-digit authenticator code input: large, spaced digits, numbers
/// only. [onCompleted] fires when the sixth digit arrives, typed or pasted
/// (a pasted "123 456" is accepted), so forms can send themselves.
///
/// ```dart
/// AcCodeField(label: 'Code from your authenticator app',
///   controller: code, error: codeError, onCompleted: (_) => submit())
/// ```
class AcCodeField extends StatelessWidget {
  const AcCodeField({
    super.key,
    required this.label,
    required this.controller,
    this.error,
    this.focusNode,
    this.onCompleted,
    this.onSubmitted,
    this.autofocus = false,
    this.showLabel = true,
  });

  final String label;
  final TextEditingController controller;
  final String? error;
  final FocusNode? focusNode;
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  /// False when the label is already written next to the field (a numbered
  /// step); it stays the accessible name.
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final error = this.error;
    final hasError = error != null && error.isNotEmpty;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(VtRadius.m),
      borderSide: BorderSide(color: color, width: width),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showLabel) ...[
          ExcludeSemantics(
            child: Text(label, style: VtText.label.copyWith(color: c.ink)),
          ),
          const SizedBox(height: 6),
        ],
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Semantics(
            label: label,
            child: _FocusWhenReady(
              node: focusNode,
              enabled: autofocus,
              builder: (focusNode) => TextField(
                controller: controller,
                focusNode: focusNode,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                textAlign: TextAlign.center,
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                onChanged: (v) {
                  if (v.length == 6) onCompleted?.call(v);
                },
                onEditingComplete: onSubmitted == null
                    ? null
                    : () => onSubmitted!(controller.text),
                style: VtText.titleL.copyWith(
                  color: c.ink,
                  letterSpacing: 26 * 0.3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                cursorColor: c.brand,
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: c.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  enabledBorder: hasError
                      ? border(c.error, 2)
                      : border(c.lineStrong, 1),
                  focusedBorder: border(hasError ? c.error : c.brand, 2),
                ),
              ),
            ),
          ),
        ),
        if (hasError) ...[const SizedBox(height: 6), AcErrorText(error)],
      ],
    );
  }
}

/// A tick box with its label; the whole row is the target.
class AcCheckbox extends StatelessWidget {
  const AcCheckbox({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        borderRadius: BorderRadius.circular(VtRadius.s),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kAcControl),
          child: Row(
            children: [
              Checkbox(
                value: value,
                onChanged: onChanged == null
                    ? null
                    : (v) => onChanged!(v ?? false),
                activeColor: c.brand,
                checkColor: c.onBrand,
                side: BorderSide(color: c.lineStrong, width: 2),
              ),
              Flexible(
                child: Text(label, style: VtText.body.copyWith(color: c.ink)),
              ),
              const SizedBox(width: VtSpace.x2),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small rounded status label. Tone is never the only signal: the text
/// says the state, and an [icon] can back it up.
/// Text that does not fit on one line wraps inside the pill; it is never
/// cut off.
///
/// ```dart
/// AcPill('On', tone: AcTone.ok, icon: Icons.check)
/// AcPill('Running low', tone: AcTone.warn, icon: Icons.warning_amber_rounded)
/// AcPill('Pro', tone: AcTone.pro)
/// ```
class AcPill extends StatelessWidget {
  const AcPill(this.text, {super.key, this.tone = AcTone.neutral, this.icon});

  final String text;
  final AcTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _toneColors(context.vt, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              text,
              style: VtText.caption.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
                fontVariations: const [FontVariation('wght', 600)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum AcBannerKind { info, caution, error }

/// An inline message box with its own icon, an optional bold [lead] and an
/// optional [action] (usually an [AcLink]). Error banners are announced.
///
/// ```dart
/// AcBanner("We couldn't reach VitalTable.", kind: AcBannerKind.error,
///   icon: Icons.refresh)
/// AcBanner('Ask the owner to reset it.', lead: 'No phone?')
/// ```
class AcBanner extends StatelessWidget {
  const AcBanner(
    this.text, {
    super.key,
    this.kind = AcBannerKind.info,
    this.icon,
    this.lead,
    this.action,
  });

  final String text;
  final AcBannerKind kind;
  final IconData? icon;
  final String? lead;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final (Color bg, Color fg, IconData defaultIcon) = switch (kind) {
      AcBannerKind.info => (c.sunken, c.ink, Icons.info_outline),
      AcBannerKind.caution => (
        c.cautionContainer,
        c.caution,
        Icons.warning_amber_rounded,
      ),
      AcBannerKind.error => (
        c.errorContainer,
        c.error,
        Icons.warning_amber_rounded,
      ),
    };
    final lead = this.lead;
    final body = VtText.body.copyWith(color: fg);
    return Semantics(
      container: true,
      liveRegion: kind == AcBannerKind.error,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon ?? defaultIcon, color: fg),
            const SizedBox(width: VtSpace.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        if (lead != null)
                          TextSpan(
                            text: '$lead ',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontVariations: [FontVariation('wght', 600)],
                            ),
                          ),
                        TextSpan(text: text),
                      ],
                    ),
                    style: body,
                  ),
                  ?action,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Puts keyboard focus on the field that owns [node], for example the one
/// with an error after a failed submit. Use it in place of
/// `node.requestFocus()`.
///
/// In a browser two things can hold focus: Flutter's focus tree and the
/// page itself. After a click on a button the page's focus is on the
/// button while Flutter may still think the field has it, so a plain
/// `requestFocus()` does nothing and typing goes nowhere. This closes and
/// reopens the field's keyboard connection in that case, which moves the
/// page's focus too. When the field already has both, it is left alone, so
/// someone typing is not interrupted.
void acFocus(FocusNode? node) {
  if (node == null) return;
  if (node.hasPrimaryFocus) {
    if (browser.typingTargetHasFocus()) return;
    node.unfocus();
  }
  void focus() {
    if (node.context != null) node.requestFocus();
  }

  if (kIsWeb) {
    // After a mouse click the browser finishes moving its own focus a
    // moment later; asking sooner than that is undone by it.
    Timer(const Duration(milliseconds: 120), focus);
    return;
  }
  final binding = WidgetsBinding.instance;
  binding.addPostFrameCallback((_) {
    binding.addPostFrameCallback((_) => focus());
    binding.scheduleFrame();
  });
  binding.scheduleFrame();
}

/// Gives a field keyboard focus shortly after it appears, when [enabled].
///
/// `TextField.autofocus` is not used: in a browser, with the accessibility
/// tree on, a field focused in the same frame as its screen is built never
/// gets the browser's focus, and typing goes nowhere. Waiting until the
/// screen has been drawn once avoids that.
class _FocusWhenReady extends StatefulWidget {
  const _FocusWhenReady({
    required this.node,
    required this.enabled,
    required this.builder,
  });

  final FocusNode? node;
  final bool enabled;
  final Widget Function(FocusNode? node) builder;

  @override
  State<_FocusWhenReady> createState() => _FocusWhenReadyState();
}

class _FocusWhenReadyState extends State<_FocusWhenReady> {
  FocusNode? _own;

  FocusNode? get _node => widget.node ?? _own;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) return;
    if (widget.node == null) _own = FocusNode();
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      binding.addPostFrameCallback((_) {
        if (mounted) _node?.requestFocus();
      });
      binding.scheduleFrame();
    });
  }

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_node);
}
