/// Pieces shared by the Users pages and the Activity log: the mockup's
/// dates, filter chips, search box, list footer with paging, and facts.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// The tooltip on a write control a Viewer cannot use.
const viewOnlyReason = 'You have view-only access';

/// "1 free plan", "2 free plans".
String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "23 Nov 2026", in the admin's own time zone.
String dateFull(DateTime? t) {
  if (t == null) return 'Unknown';
  final l = t.toLocal();
  return '${l.day} ${_months[l.month - 1]} ${l.year}';
}

int _daysAgo(DateTime local, DateTime now) => DateTime(
  now.year,
  now.month,
  now.day,
).difference(DateTime(local.year, local.month, local.day)).inDays;

/// "today", "yesterday", "5 days ago", then the date from two weeks on.
String agoText(DateTime? t, {DateTime? now}) {
  if (t == null) return 'never';
  final l = t.toLocal();
  final k = _daysAgo(l, (now ?? DateTime.now()).toLocal());
  if (k <= 0) return 'today';
  if (k == 1) return 'yesterday';
  if (k < 14) return '$k days ago';
  return dateFull(t);
}

/// "Today, 14:10", "Yesterday, 17:03", "21 Nov 2026, 10:15".
String whenText(DateTime? t, {DateTime? now}) {
  if (t == null) return 'Unknown';
  final l = t.toLocal();
  final k = _daysAgo(l, (now ?? DateTime.now()).toLocal());
  final day = k <= 0
      ? 'Today'
      : k == 1
      ? 'Yesterday'
      : dateFull(t);
  String two(int n) => n.toString().padLeft(2, '0');
  return '$day, ${two(l.hour)}:${two(l.minute)}';
}

/// "Today" for "today".
String capitalised(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// A call that fails because the session is no longer good enough sends
/// the person back through sign-in.
void recheckIfSignedOut(WidgetRef ref, Object error) {
  if (error is ApiFailure &&
      (error.code == 'mfa_required' || error.code == 'unauthenticated')) {
    ref.read(sessionProvider).recheck(error).catchError((Object _) {});
  }
}

/// The mockup's filter chips: one of [options] is chosen, shown tinted
/// with a tick.
class FilterChips<T> extends StatelessWidget {
  const FilterChips({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  /// Names the group for a screen reader.
  final String label;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (v, text) in options)
          _Chip(text: text, selected: v == value, onTap: () => onChanged(v)),
      ],
    ),
  );
}

class _Chip extends StatefulWidget {
  const _Chip({
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final on = widget.selected;
    final fg = on ? c.onBrandContainer : c.ink;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? c.brandContainer : c.surface,
        shape: StadiumBorder(
          side: _focused
              ? BorderSide(color: c.ink, width: 2)
              : BorderSide(color: on ? c.brand : c.lineStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (f) => setState(() => _focused = f),
          hoverColor: on ? Colors.transparent : c.sunken,
          child: Container(
            constraints: const BoxConstraints(minHeight: kAcControl - 4),
            padding: EdgeInsets.fromLTRB(on ? 10 : 14, 6, 14, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (on) ...[
                  Icon(Icons.check, size: 16, color: fg),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    widget.text,
                    style: VtText.caption.copyWith(
                      color: fg,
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
    );
  }
}

/// The toolbar's search input: a magnifier inside, [label] as its
/// placeholder and its accessible name.
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(VtRadius.m),
      borderSide: BorderSide(color: color, width: width),
    );
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onEditingComplete: () => onSubmitted(controller.text),
        autocorrect: false,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.search,
        style: VtText.body.copyWith(color: c.ink),
        cursorColor: c.brand,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: c.surface,
          hintText: label,
          hintStyle: VtText.body.copyWith(color: c.muted),
          prefixIcon: Icon(Icons.search, size: 20, color: c.muted),
          prefixIconConstraints: const BoxConstraints(minWidth: 44),
          constraints: const BoxConstraints(minHeight: kAcControl),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          enabledBorder: border(c.lineStrong, 1),
          focusedBorder: border(c.brand, 2),
        ),
      ),
    );
  }
}

/// Lays the search box out as the mockup's toolbar does: it takes the
/// space it can, between 240 and 420 wide, and the rest wraps beside it.
class ListToolbar extends StatelessWidget {
  const ListToolbar({super.key, required this.search, required this.rest});

  final Widget search;
  final List<Widget> rest;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: VtSpace.x4),
    child: LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: 16,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: box.maxWidth < 420 ? box.maxWidth : 420,
            child: search,
          ),
          ...rest,
        ],
      ),
    ),
  );
}

/// The line under a list: what is showing, then Previous and Next.
class ListFooter extends StatelessWidget {
  const ListFooter({
    super.key,
    required this.text,
    required this.onPrevious,
    required this.onNext,
  });

  final String text;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: box.maxWidth > 560 ? box.maxWidth - 220 : box.maxWidth,
            ),
            child: Text(text, style: VtText.caption.copyWith(color: c.muted)),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AcButton(
                label: 'Previous',
                kind: AcButtonKind.secondary,
                small: true,
                onPressed: onPrevious,
              ),
              const SizedBox(width: 4),
              AcButton(
                label: 'Next',
                kind: AcButtonKind.secondary,
                small: true,
                onPressed: onNext,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The mockup's "facts": a muted label over a value, in as many columns
/// as fit (140 wide at least).
class Facts extends StatelessWidget {
  const Facts(this.items, {super.key});

  final List<(String label, Widget value)> items;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 24.0;
        var cols = ((box.maxWidth + gap) / (140 + gap)).floor();
        cols = cols.clamp(1, items.length);
        final width = (box.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: 20,
          children: [
            for (final (label, value) in items)
              SizedBox(
                width: width.floorToDouble(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: VtText.caption.copyWith(color: c.muted)),
                    DefaultTextStyle.merge(
                      style: VtText.label.copyWith(color: c.ink, height: 1.5),
                      child: value,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
