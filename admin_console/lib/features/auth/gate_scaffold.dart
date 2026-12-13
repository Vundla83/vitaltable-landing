import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../data/session.dart';
import '../../platform/browser.dart' as browser;

/// Wording shared by the signed-out screens.
abstract final class GateCopy {
  static const offline =
      "We couldn't reach VitalTable. Check your internet connection and try "
      'again.';
  static const generic = 'Something went wrong. Try again.';
  static const codeFormat =
      'Enter the 6-digit code from your authenticator app, using numbers only.';
  static const codeWrong =
      "That code isn't right. Wait for the next code in your app and try "
      'again.';
  static const codeLocked =
      'Too many wrong codes. To keep the account safe, this step is paused '
      'for a few minutes. Try again later, or use a recovery code.';
  static const emailFormat = 'Enter a full email address';

  /// The message for a failed 6-digit code, whatever the screen.
  static String codeFailure(AuthFailure e, {String wrong = codeWrong}) =>
      switch (e.kind) {
        AuthFailureKind.wrongCode => wrong,
        AuthFailureKind.rateLimited => codeLocked,
        AuthFailureKind.offline => offline,
        _ => generic,
      };

  static String apiFailure(ApiFailure e) => e.isOffline ? offline : generic;
}

final _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

bool isEmail(String value) => _emailShape.hasMatch(value.trim());

/// The frame of every signed-out screen: the form in a centred 400px
/// column with the light/dark switch top right. With [band] (sign-in only)
/// the green brand panel sits beside it, or above it on narrow screens.
class GateScaffold extends ConsumerWidget {
  const GateScaffold({
    super.key,
    required this.title,
    required this.child,
    this.band = false,
  });

  /// The browser tab title.
  final String title;
  final Widget child;
  final bool band;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.vt;
    final width = MediaQuery.sizeOf(context).width;
    final split = band && width > AcBreakpoints.gateSplit;

    final toggle = Align(
      alignment: Alignment.centerRight,
      child: AcIconButton(
        icon: Theme.of(context).brightness == Brightness.dark
            ? Icons.light_mode_outlined
            : Icons.dark_mode_outlined,
        label: 'Switch between light and dark',
        onPressed: () => ref
            .read(themeModeProvider.notifier)
            .toggle(Theme.of(context).brightness),
      ),
    );
    final form = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: child,
      ),
    );

    Widget brandBand() => Container(
      color: c.band,
      padding: EdgeInsets.all(split ? 48 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        mainAxisSize: split ? MainAxisSize.max : MainAxisSize.min,
        children: [
          const AcBrand(onBand: true),
          SizedBox(height: split ? 32 : 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: split ? 340 : double.infinity,
                ),
                child: Text(
                  'The kitchen behind the app',
                  style: (split ? VtText.display : VtText.titleL).copyWith(
                    color: c.onBand,
                  ),
                ),
              ),
              const SizedBox(height: VtSpace.x3),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  'Sign-ups, plans, the AI service that writes them, and the '
                  'settings your users see.',
                  style: VtText.body.copyWith(color: c.onBandMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final Widget body;
    if (split) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 5, child: brandBand()),
          Expanded(
            flex: 6,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Column(
                children: [
                  toggle,
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 48),
                        child: form,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      // The form sits midway between the top (band, light/dark switch) and
      // the bottom edge, and the whole screen scrolls when it is too tall.
      body = LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (band) brandBand(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                      child: toggle,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
                  child: form,
                ),
                const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      );
    }

    return AcTitle(
      title,
      child: Scaffold(
        backgroundColor: c.canvas,
        body: SafeArea(child: body),
      ),
    );
  }
}

/// A signed-out screen's heading and the muted line under it.
class GateHeading extends StatelessWidget {
  const GateHeading(this.title, {super.key, this.lead});

  final String title;
  final String? lead;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final lead = this.lead;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: VtText.titleL.copyWith(color: c.ink)),
        ),
        if (lead != null) ...[
          const SizedBox(height: 6),
          Text(lead, style: VtText.body.copyWith(color: c.muted)),
        ],
      ],
    );
  }
}

/// The ten recovery codes, with Copy and Download.
class RecoveryCodesView extends StatelessWidget {
  const RecoveryCodesView(this.codes, {super.key});

  final List<String> codes;

  static const fileName = 'vitaltable-recovery-codes.txt';

  String get _fileText =>
      'VitalTable admin console recovery codes\r\nEach code works once.\r\n\r\n'
      '${codes.join('\r\n')}';

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final style = VtText.label.copyWith(
      color: c.ink,
      height: 1.5,
      letterSpacing: 0.6,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          label: 'Recovery codes',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: c.sunken,
              borderRadius: BorderRadius.circular(VtRadius.m),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < codes.length; i += 2)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                    child: Row(
                      children: [
                        Expanded(child: SelectableText(codes[i], style: style)),
                        const SizedBox(width: VtSpace.x4),
                        Expanded(
                          child: i + 1 < codes.length
                              ? SelectableText(codes[i + 1], style: style)
                              : const SizedBox(),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: VtSpace.x4),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            AcButton(
              label: 'Copy',
              icon: Icons.content_copy,
              kind: AcButtonKind.secondary,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: codes.join('\n')));
                showAcSnack(
                  'Recovery codes copied. Paste them somewhere safe.',
                );
              },
            ),
            AcButton(
              label: 'Download as a file',
              kind: AcButtonKind.secondary,
              onPressed: () {
                browser.saveTextFile(fileName, _fileText);
                showAcSnack(
                  'Recovery codes downloaded. Keep the file somewhere safe.',
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// The QR code for a new authenticator, and the same key as text for
/// people who cannot scan.
class TotpSetupView extends StatefulWidget {
  const TotpSetupView(this.enrollment, {super.key, this.showHint = true});

  final TotpEnrollment enrollment;
  final bool showHint;

  /// The key in groups of four, as authenticator apps show it.
  static String grouped(String secret) {
    final clean = secret.replaceAll(' ', '');
    return [
      for (var i = 0; i < clean.length; i += 4)
        clean.substring(i, i + 4 > clean.length ? clean.length : i + 4),
    ].join(' ');
  }

  @override
  State<TotpSetupView> createState() => _TotpSetupViewState();
}

class _TotpSetupViewState extends State<TotpSetupView> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final secret = widget.enrollment.secret;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(VtRadius.m),
            border: Border.all(color: c.line),
          ),
          child: Semantics(
            image: true,
            label: 'QR code to scan with your authenticator app',
            child: ExcludeSemantics(
              child: QrImageView(
                data: widget.enrollment.uri,
                size: 156,
                padding: EdgeInsets.zero,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF14201A),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF14201A),
                ),
              ),
            ),
          ),
        ),
        Semantics(
          expanded: _open,
          child: AcLink(
            "Can't scan? Type this key instead",
            onPressed: () => setState(() => _open = !_open),
          ),
        ),
        if (_open) ...[
          const SizedBox(height: 4),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              SelectableText(
                TotpSetupView.grouped(secret),
                style: VtText.label.copyWith(
                  color: c.ink,
                  height: 1.5,
                  letterSpacing: 0.6,
                ),
              ),
              AcLink(
                'Copy',
                small: true,
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: secret.replaceAll(' ', '')),
                  );
                  showAcSnack('Set-up key copied.');
                },
              ),
            ],
          ),
          if (widget.showHint)
            Text(
              'In the app, choose to enter a set-up key. Account name: '
              'VitalTable admin. Type of key: time based.',
              style: VtText.caption.copyWith(color: c.muted),
            ),
        ],
      ],
    );
  }
}
