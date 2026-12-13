import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../data/models.dart';
import '../data/providers.dart';
import 'ac_controls.dart';

/// Sets the browser tab title: "Overview · VitalTable admin".
class AcTitle extends StatelessWidget {
  const AcTitle(this.title, {super.key, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Title(
    title: '$title · VitalTable admin',
    color: context.vt.brand,
    child: child,
  );
}

/// One console page: the scrolling column inside the shell, with the
/// page's title, lead line and header actions above [child].
///
/// ```dart
/// AcPage(
///   title: 'Users',
///   lead: 'Look someone up by email…',
///   actions: [AcSegmented(...)],
///   child: async.when(
///     loading: () => const AcPageState.loading(),
///     error: (e, _) => AcPageState.error(onRetry: reload),
///     data: (page) => page.rows.isEmpty
///         ? const AcPageState.empty(title: 'No users yet', text: '…')
///         : UsersTable(page),
///   ),
/// )
/// ```
///
/// It also shows the view-only banner to a Viewer, keeps content to the
/// mockup's 1180 maximum width and gutters, and, when [saveBar] is given,
/// pins it to the bottom edge (use [AcSaveBar]).
class AcPage extends ConsumerWidget {
  const AcPage({
    super.key,
    required this.title,
    this.lead,
    this.actions = const [],
    required this.child,
    this.saveBar,
    this.back,
    this.hideTitle = false,
  });

  final String title;
  final String? lead;
  final List<Widget> actions;
  final Widget child;
  final Widget? saveBar;

  /// A "back to the list" link shown above the title (detail pages).
  final Widget? back;

  /// Keeps the title for screen readers and the tab, but does not draw it
  /// (pages whose content is one big empty state).
  final bool hideTitle;

  static const viewOnlyText =
      'You have view-only access. You can look at everything, but only the '
      'owner and admins can make changes.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.vt;
    final width = MediaQuery.sizeOf(context).width;
    final viewer = ref.watch(meProvider).valueOrNull?.role == AdminRole.viewer;
    final lead = this.lead;
    final back = this.back;
    final saveBar = this.saveBar;
    final EdgeInsets pad = width <= AcBreakpoints.stack
        ? const EdgeInsets.fromLTRB(16, 20, 16, 150)
        : width < AcBreakpoints.drawer
        ? const EdgeInsets.fromLTRB(24, 24, 24, 140)
        : const EdgeInsets.fromLTRB(40, 36, 40, 140);

    final heading = Semantics(
      header: true,
      child: Text(title, style: VtText.titleL.copyWith(color: c.ink)),
    );

    final body = SingleChildScrollView(
      primary: true,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Padding(
            padding: pad,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (viewer) ...[
                  const AcBanner(viewOnlyText, icon: Icons.lock_outline),
                  const SizedBox(height: VtSpace.x5),
                ],
                if (back != null)
                  Align(alignment: Alignment.centerLeft, child: back),
                if (hideTitle)
                  Semantics(
                    header: true,
                    label: title,
                    child: const SizedBox(height: 1),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: VtSpace.x6),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 24,
                      runSpacing: 16,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              heading,
                              if (lead != null && lead.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  lead,
                                  style: VtText.body.copyWith(color: c.muted),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (actions.isNotEmpty)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: actions,
                          ),
                      ],
                    ),
                  ),
                child,
              ],
            ),
          ),
        ),
      ),
    );

    return AcTitle(
      title,
      // The page keeps the same place in the tree whether or not the save
      // bar is showing. If it moved, everything on it would be rebuilt the
      // moment the first change is made, and a field being typed in would
      // lose its keyboard for a moment and drop characters.
      child: Stack(
        children: [
          Positioned.fill(child: body),
          if (saveBar != null)
            Positioned(left: 0, right: 0, bottom: 0, child: saveBar),
        ],
      ),
    );
  }
}

/// What a page shows instead of its content while loading, after a failed
/// load, or when there is nothing to show.
///
/// - [AcPageState.loading]: the mockup's skeleton (three stat cells and a
///   panel of bars), announced as "Loading".
/// - [AcPageState.error]: "We couldn't load this page" with a Try again
///   button; announced as an alert. Pass [onRetry].
/// - [AcPageState.empty]: a round mark, a title, a line of text and an
///   optional action, inside a panel.
class AcPageState extends StatelessWidget {
  const AcPageState.loading({super.key})
    : _kind = 0,
      onRetry = null,
      icon = null,
      title = null,
      text = null,
      action = null;

  const AcPageState.error({super.key, required this.onRetry, this.text})
    : _kind = 1,
      icon = null,
      title = null,
      action = null;

  const AcPageState.empty({
    super.key,
    required String this.title,
    this.text,
    this.icon,
    this.action,
  }) : _kind = 2,
       onRetry = null;

  final int _kind;
  final VoidCallback? onRetry;
  final IconData? icon;
  final String? title;
  final String? text;
  final Widget? action;

  static const errorTitle = "We couldn't load this page";
  static const errorText =
      'Nothing has been changed or lost. Check your internet connection and '
      "try again. If it keeps happening, the app's database may be having "
      'trouble.';

  @override
  Widget build(BuildContext context) => switch (_kind) {
    0 => const _Skeleton(),
    1 => AcPanel(
      child: Semantics(
        liveRegion: true,
        container: true,
        child: AcStateBlock(
          icon: Icons.warning_amber_rounded,
          error: true,
          title: errorTitle,
          text: text ?? errorText,
          action: AcButton(
            label: 'Try again',
            icon: Icons.refresh,
            onPressed: onRetry,
          ),
        ),
      ),
    ),
    _ => AcPanel(
      child: AcStateBlock(
        icon: icon ?? Icons.search,
        title: title!,
        text: text,
        action: action,
      ),
    ),
  };
}

/// The centred mark, title, text and action used by empty and error
/// states, and by the signed-out screens that are one message.
class AcStateBlock extends StatelessWidget {
  const AcStateBlock({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.action,
    this.error = false,
    this.large = false,
    this.padded = true,
  });

  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  final bool error;

  /// Uses the page-title size (signed-out screens).
  final bool large;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final text = this.text;
    final action = this.action;
    return Padding(
      padding: padded
          ? const EdgeInsets.symmetric(horizontal: 24, vertical: 48)
          : EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: error ? c.errorContainer : c.brandContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: ExcludeSemantics(
              child: Icon(
                icon,
                size: 28,
                color: error ? c.error : c.onBrandContainer,
              ),
            ),
          ),
          const SizedBox(height: VtSpace.x4),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: (large ? VtText.titleL : VtText.titleM).copyWith(
                color: c.ink,
              ),
            ),
          ),
          if (text != null && text.isNotEmpty) ...[
            const SizedBox(height: VtSpace.x2),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: VtText.body.copyWith(color: c.muted),
              ),
            ),
          ],
          if (action != null) ...[const SizedBox(height: VtSpace.x5), action],
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget cell() => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FractionallySizedBox(widthFactor: 0.6, child: VtSkeleton()),
          SizedBox(height: 10),
          FractionallySizedBox(widthFactor: 0.4, child: VtSkeleton(height: 26)),
          SizedBox(height: 10),
          FractionallySizedBox(widthFactor: 0.75, child: VtSkeleton()),
        ],
      ),
    );
    return Semantics(
      label: 'Loading',
      liveRegion: true,
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AcPanel(
            flush: true,
            child: Row(
              children: [
                Expanded(child: cell()),
                Expanded(child: cell()),
                if (!AcBreakpoints.stacked(context)) Expanded(child: cell()),
              ],
            ),
          ),
          const SizedBox(height: VtSpace.x6),
          AcPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in const [0.7, 0.92, 0.84, 0.6, 0.88, 0.76])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: FractionallySizedBox(
                      widthFactor: w,
                      child: const VtSkeleton(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A white card: the building block of every page.
///
/// ```dart
/// AcPanel(title: 'Your details', trailing: AcPill('Owner'), child: form)
/// AcPanel(flush: true, title: 'Latest changes', footer: pager, child: table)
/// ```
///
/// [flush] removes the inner padding so a table or list can run edge to
/// edge; the title row and [footer] keep theirs.
class AcPanel extends StatelessWidget {
  const AcPanel({
    super.key,
    this.title,
    this.lead,
    this.trailing,
    required this.child,
    this.flush = false,
    this.footer,
  });

  final String? title;
  final String? lead;
  final Widget? trailing;
  final Widget child;
  final bool flush;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final title = this.title;
    final lead = this.lead;
    final footer = this.footer;
    final trailing = this.trailing;
    final double pad = AcBreakpoints.stacked(context) ? 18 : 24;

    final header = title == null && trailing == null
        ? null
        : Padding(
            padding: flush
                ? EdgeInsets.fromLTRB(pad, pad - 4, pad, 12)
                : const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: VtText.titleS.copyWith(color: c.ink),
                          ),
                        ),
                      if (lead != null)
                        Text(
                          lead,
                          style: VtText.caption.copyWith(color: c.muted),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: VtSpace.x3),
                  trailing,
                ],
              ],
            ),
          );

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(VtRadius.l),
        boxShadow: c.e1,
      ),
      clipBehavior: flush ? Clip.antiAlias : Clip.none,
      padding: flush ? EdgeInsets.zero : EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ?header,
          child,
          if (footer != null)
            Padding(
              padding: flush
                  ? EdgeInsets.symmetric(horizontal: pad, vertical: 12)
                  : const EdgeInsets.only(top: 12),
              child: DefaultTextStyle.merge(
                style: VtText.caption.copyWith(color: c.muted),
                child: footer,
              ),
            ),
        ],
      ),
    );
  }
}

/// The bar pinned to the bottom of a page with unsaved changes (App
/// settings). Pass it to [AcPage.saveBar].
///
/// ```dart
/// AcSaveBar(message: '2 unsaved changes', error: saveError,
///   onDiscard: discard, onSave: reviewAndSave)
/// ```
class AcSaveBar extends StatelessWidget {
  const AcSaveBar({
    super.key,
    required this.message,
    this.error,
    required this.onDiscard,
    required this.onSave,
    this.saveLabel = 'Review and save',
    this.discardLabel = 'Discard',
    this.saving = false,
  });

  final String message;
  final String? error;
  final VoidCallback? onDiscard;
  final VoidCallback? onSave;
  final String saveLabel;
  final String discardLabel;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final error = this.error;
    final stacked = AcBreakpoints.stacked(context);
    final wide = MediaQuery.sizeOf(context).width >= AcBreakpoints.drawer;
    final buttons = [
      AcButton(
        label: discardLabel,
        kind: AcButtonKind.secondary,
        onPressed: saving ? null : onDiscard,
        expand: stacked,
      ),
      AcButton(
        label: saveLabel,
        onPressed: onSave,
        loading: saving,
        expand: stacked,
      ),
    ];
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, style: VtText.label.copyWith(color: c.ink)),
        if (error != null && error.isNotEmpty) ...[
          const SizedBox(height: 4),
          AcErrorText(error),
        ],
      ],
    );
    return Semantics(
      container: true,
      label: 'Unsaved changes',
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.line)),
          boxShadow: c.e2,
        ),
        padding: EdgeInsets.symmetric(horizontal: wide ? 40 : 24, vertical: 12),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  text,
                  const SizedBox(height: VtSpace.x3),
                  Row(
                    children: [
                      Expanded(child: buttons[0]),
                      const SizedBox(width: VtSpace.x3),
                      Expanded(child: buttons[1]),
                    ],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: VtSpace.x4),
                  buttons[0],
                  const SizedBox(width: VtSpace.x3),
                  buttons[1],
                ],
              ),
      ),
    );
  }
}
