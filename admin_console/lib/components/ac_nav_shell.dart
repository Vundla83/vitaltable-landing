import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vt_design/vt_design.dart';

import 'ac_controls.dart';

/// One destination in the side navigation.
@immutable
class AcNavItem {
  const AcNavItem(this.route, this.label, this.icon);

  final String route;
  final String label;
  final IconData icon;
}

/// A titled group of destinations ("Watch", "Manage", "Access").
@immutable
class AcNavGroup {
  const AcNavGroup(this.title, this.items);

  final String title;
  final List<AcNavItem> items;
}

/// The console's frame: side navigation, the account block and the page.
///
/// At 1024 and wider the navigation is a fixed 264px column. Below that it
/// is a drawer opened from a top bar (the mockup's breakpoint; the drawer
/// therefore also covers everything under 720).
///
/// ```dart
/// AcNavShell(
///   location: '/users/usr_1',          // highlights Users
///   groups: consoleNav,
///   attention: const {'/health': 'bad', '/provider': 'warn'},
///   userName: 'Maya Lindqvist', roleLabel: 'Owner',
///   accountRoute: '/account',
///   darkShowing: false,
///   onNavigate: (route) => context.go(route),
///   onToggleTheme: toggle, onSignOut: signOut,
///   child: page,
/// )
/// ```
///
/// Accessibility: a "Skip to content" link is the first stop for the Tab
/// key; when [location] changes (or the shell opens with
/// [focusPageOnOpen]), focus moves to the page and the drawer closes; a dot in [attention] is also read out ("needs attention" for
/// `warn`, "has a problem" for `bad`).
class AcNavShell extends StatefulWidget {
  const AcNavShell({
    super.key,
    required this.location,
    required this.groups,
    required this.userName,
    required this.roleLabel,
    required this.onNavigate,
    required this.onToggleTheme,
    required this.onSignOut,
    required this.child,
    this.attention = const {},
    this.accountRoute = '/account',
    this.darkShowing = false,
    this.focusPageOnOpen = false,
  });

  final String location;
  final List<AcNavGroup> groups;
  final Map<String, String> attention;
  final String userName;
  final String roleLabel;
  final String accountRoute;
  final bool darkShowing;

  /// Moves keyboard focus to the page as soon as the shell appears. Set it
  /// when the shell is rebuilt for a navigation inside the console.
  final bool focusPageOnOpen;
  final ValueChanged<String> onNavigate;
  final VoidCallback onToggleTheme;
  final VoidCallback onSignOut;
  final Widget child;

  static const double sideWidth = 264;

  @override
  State<AcNavShell> createState() => _AcNavShellState();
}

class _AcNavShellState extends State<AcNavShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _mainFocus = FocusNode(debugLabel: 'page', skipTraversal: true);

  @override
  void initState() {
    super.initState();
    if (widget.focusPageOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _mainFocus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(AcNavShell old) {
    super.didUpdateWidget(old);
    if (old.location != widget.location) {
      _scaffoldKey.currentState?.closeDrawer();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _mainFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _mainFocus.dispose();
    super.dispose();
  }

  bool _current(String route) =>
      widget.location == route || widget.location.startsWith('$route/');

  String get _initials {
    final parts = widget.userName
        .trim()
        .split(RegExp(r'[\s@.]+'))
        .where((w) => w.isNotEmpty);
    return parts.map((w) => w[0].toUpperCase()).take(2).join();
  }

  Widget _side(BuildContext context, {required bool inDrawer}) {
    final c = context.vt;
    void go(String route) {
      if (inDrawer) _scaffoldKey.currentState?.closeDrawer();
      widget.onNavigate(route);
    }

    return Semantics(
      container: true,
      label: 'Console',
      child: Container(
        width: AcNavShell.sideWidth,
        decoration: BoxDecoration(
          color: c.sunken,
          border: Border(right: BorderSide(color: c.line)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(10, 0, 10, 20),
              child: AcBrand(logoSize: 36),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final group in widget.groups) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
                        child: Semantics(
                          header: true,
                          child: Text(
                            group.title,
                            style: VtText.caption.copyWith(
                              color: c.muted,
                              fontWeight: FontWeight.w600,
                              fontVariations: const [
                                FontVariation('wght', 600),
                              ],
                            ),
                          ),
                        ),
                      ),
                      for (final item in group.items)
                        _NavButton(
                          item: item,
                          current: _current(item.route),
                          flag: widget.attention[item.route],
                          onTap: () => go(item.route),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: VtSpace.x4),
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.line)),
              ),
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: _AccountButton(
                      name: widget.userName,
                      role: widget.roleLabel,
                      initials: _initials,
                      current: _current(widget.accountRoute),
                      onTap: () => go(widget.accountRoute),
                    ),
                  ),
                  AcIconButton(
                    icon: widget.darkShowing
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    label:
                        'Switch to ${widget.darkShowing ? 'light' : 'dark'} appearance',
                    onPressed: widget.onToggleTheme,
                  ),
                  AcIconButton(
                    icon: Icons.logout,
                    label: 'Sign out',
                    onPressed: widget.onSignOut,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= AcBreakpoints.drawer;

    final main = Focus(
      focusNode: _mainFocus,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: widget.child,
      ),
    );

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: c.canvas,
      drawerScrimColor: c.scrim,
      drawer: wide
          ? null
          : Drawer(
              width: math.min(AcNavShell.sideWidth, width * 0.86),
              backgroundColor: c.sunken,
              shape: const RoundedRectangleBorder(),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () =>
                      _scaffoldKey.currentState?.closeDrawer(),
                },
                child: SafeArea(child: _side(context, inDrawer: true)),
              ),
            ),
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _side(context, inDrawer: false),
                        Expanded(child: main),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          height: 56,
                          decoration: BoxDecoration(
                            color: c.canvas,
                            border: Border(bottom: BorderSide(color: c.line)),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              AcIconButton(
                                icon: Icons.menu,
                                label: 'Open menu',
                                onPressed: () =>
                                    _scaffoldKey.currentState?.openDrawer(),
                              ),
                              const SizedBox(width: VtSpace.x2),
                              const VtLogoMark(size: 28),
                              const SizedBox(width: VtSpace.x2),
                              ExcludeSemantics(
                                child: Text(
                                  'VitalTable',
                                  style: VtText.titleM.copyWith(
                                    color: c.ink,
                                    fontSize: 18,
                                    height: 24 / 18,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(child: main),
                      ],
                    ),
            ),
            _SkipLink(onPressed: _mainFocus.requestFocus),
          ],
        ),
      ),
    );
  }
}

/// The logo with "VitalTable / Admin console" beside it.
class AcBrand extends StatelessWidget {
  const AcBrand({super.key, this.logoSize = 40, this.onBand = false});

  final double logoSize;

  /// Drawn on the green sign-in band instead of a page.
  final bool onBand;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        onBand
            ? Theme(
                data: Theme.of(context).copyWith(extensions: [_bandLogo(c)]),
                child: VtLogoMark(size: logoSize),
              )
            : VtLogoMark(size: logoSize),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'VitalTable',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VtText.titleM.copyWith(
                  color: onBand ? c.onBand : c.ink,
                  fontSize: 20,
                  height: 24 / 20,
                ),
              ),
              Text(
                'Admin console',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VtText.caption.copyWith(
                  color: onBand ? c.onBandMuted : c.muted,
                  height: 18 / 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The logo reads its colours from the theme; on the band both parts
  /// take the band's text colour, as in the mockup.
  static VtColors _bandLogo(VtColors c) => VtColors(
    canvas: c.canvas,
    surface: c.surface,
    sunken: c.sunken,
    ink: c.ink,
    muted: c.muted,
    line: c.line,
    lineStrong: c.lineStrong,
    brand: c.onBand,
    onBrand: c.onBrand,
    brandPressed: c.brandPressed,
    brandContainer: c.brandContainer,
    onBrandContainer: c.onBrandContainer,
    accent: c.accent,
    onAccent: c.onAccent,
    caution: c.caution,
    cautionContainer: c.cautionContainer,
    error: c.error,
    errorContainer: c.errorContainer,
    onError: c.onError,
    band: c.band,
    onBand: c.onBand,
    onBandMuted: c.onBandMuted,
    bandChip: c.bandChip,
    leaf: c.onBandMuted,
    slotBreakfastBg: c.slotBreakfastBg,
    slotBreakfastFg: c.slotBreakfastFg,
    slotLunchBg: c.slotLunchBg,
    slotLunchFg: c.slotLunchFg,
    slotDinnerBg: c.slotDinnerBg,
    slotDinnerFg: c.slotDinnerFg,
    scrim: c.scrim,
    shadow: c.shadow,
  );
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.current,
    required this.flag,
    required this.onTap,
  });

  final AcNavItem item;
  final bool current;
  final String? flag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final bad = flag == 'bad';
    final fg = current ? c.onBrandContainer : c.ink;
    final note = flag == null
        ? ''
        : (bad ? ', has a problem' : ', needs attention');
    return Semantics(
      button: true,
      selected: current,
      label: '${item.label}$note',
      excludeSemantics: true,
      child: Material(
        color: current ? c.brandContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(VtRadius.m),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(VtRadius.m),
          hoverColor: current ? Colors.transparent : c.line,
          child: Container(
            constraints: const BoxConstraints(minHeight: kAcControl),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(item.icon, size: 20, color: current ? fg : c.muted),
                const SizedBox(width: VtSpace.x3),
                Expanded(
                  child: Text(
                    item.label,
                    style: VtText.body.copyWith(
                      color: fg,
                      fontWeight: current ? FontWeight.w600 : FontWeight.w500,
                      fontVariations: [
                        FontVariation('wght', current ? 600 : 500),
                      ],
                    ),
                  ),
                ),
                if (flag != null)
                  Container(
                    key: ValueKey('dot-${item.route}'),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: bad ? c.errorContainer : c.cautionContainer,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: bad ? c.error : c.caution,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({
    required this.name,
    required this.role,
    required this.initials,
    required this.current,
    required this.onTap,
  });

  final String name;
  final String role;
  final String initials;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final fg = current ? c.onBrandContainer : c.ink;
    return Semantics(
      button: true,
      selected: current,
      label: 'My account: $name, $role',
      excludeSemantics: true,
      child: Material(
        color: current ? c.brandContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(VtRadius.m),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(VtRadius.m),
          hoverColor: current ? Colors.transparent : c.line,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.brand,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initials,
                    style: VtText.caption.copyWith(
                      color: c.onBrand,
                      fontSize: 15,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: VtText.label.copyWith(color: fg, height: 1.5),
                      ),
                      Text(
                        role,
                        style: VtText.caption.copyWith(
                          color: current ? fg : c.muted,
                          height: 18 / 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hidden until it has keyboard focus, then drops in at the top left.
class _SkipLink extends StatefulWidget {
  const _SkipLink({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_SkipLink> createState() => _SkipLinkState();
}

class _SkipLinkState extends State<_SkipLink> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Positioned(
      left: 12,
      top: _focused ? 12 : -80,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) => setState(() => _focused = f),
        child: Material(
          color: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(VtRadius.m),
            side: BorderSide(color: c.lineStrong),
          ),
          child: InkWell(
            onTap: widget.onPressed,
            borderRadius: BorderRadius.circular(VtRadius.m),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                'Skip to content',
                style: VtText.label.copyWith(color: c.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
