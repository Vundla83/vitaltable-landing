import 'package:flutter/material.dart';
import 'package:vt_design/vt_design.dart';

import '../../components/components.dart';
import '../../data/models.dart';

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

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// A day as the Admins table writes it: "21 Nov 2026", or "today". In the
/// viewer's own time zone.
String adminDay(DateTime at, {DateTime? now}) {
  final t = at.toLocal();
  if (_sameDay(t, (now ?? DateTime.now()).toLocal())) return 'today';
  return '${t.day} ${_months[t.month - 1]} ${t.year}';
}

/// A sign-in time: "Today, 18:40" or "19 Nov 2026, 11:02".
String adminSeen(DateTime at, {DateTime? now}) {
  final t = at.toLocal();
  final time =
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';
  final day = _sameDay(t, (now ?? DateTime.now()).toLocal())
      ? 'Today'
      : '${t.day} ${_months[t.month - 1]} ${t.year}';
  return '$day, $time';
}

/// What to call someone in a sentence: their name, or their email until
/// they have one.
String adminName(AdminRow a) => a.name.trim().isEmpty ? a.email : a.name;

/// A drop-down in the console's input style. [label] is its accessible
/// name; with [showLabel] it is also written above the control.
class AdminSelect<T> extends StatelessWidget {
  const AdminSelect({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.showLabel = false,
  });

  final String label;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final enabled = onChanged != null;
    final style = VtText.body.copyWith(color: enabled ? c.ink : c.muted);
    final control = Semantics(
      container: true,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: kAcControl),
        padding: const EdgeInsets.only(left: 14, right: 10),
        decoration: BoxDecoration(
          color: enabled ? c.surface : c.sunken,
          border: Border.all(color: enabled ? c.lineStrong : c.line),
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            isDense: true,
            style: style,
            dropdownColor: c.surface,
            borderRadius: BorderRadius.circular(VtRadius.m),
            icon: Icon(Icons.keyboard_arrow_down, size: 20, color: c.muted),
            onChanged: enabled
                ? (v) {
                    if (v != null) onChanged!(v);
                  }
                : null,
            items: [
              for (final (v, text) in options)
                DropdownMenuItem<T>(
                  value: v,
                  child: Text(text, overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
        ),
      ),
    );
    if (!showLabel) return control;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(label, style: VtText.label.copyWith(color: c.ink)),
        ),
        const SizedBox(height: 6),
        control,
      ],
    );
  }
}

/// One choice in the invite dialog's role list: a bordered row with a
/// radio mark, a title and what the role can do.
class AdminRoleOption extends StatelessWidget {
  const AdminRoleOption({
    super.key,
    required this.title,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final fg = selected ? c.onBrandContainer : c.ink;
    final radius = BorderRadius.circular(VtRadius.m);
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: Material(
          color: selected ? c.brandContainer : c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: selected ? c.brand : c.lineStrong,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: selected ? c.brand : c.muted,
                    ),
                  ),
                  const SizedBox(width: VtSpace.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: VtText.label.copyWith(color: fg)),
                        Text(
                          text,
                          style: VtText.caption.copyWith(
                            color: selected ? fg : c.muted,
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
      ),
    );
  }
}

/// A bulleted list inside a dialog.
class AdminBullets extends StatelessWidget {
  const AdminBullets(this.items, {super.key});

  final List<String> items;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(
                child: SizedBox(width: 20, child: Text('•')),
              ),
              Expanded(child: Text(item)),
            ],
          ),
        ),
    ],
  );
}

/// "What each role can do": the table and its footer.
class RoleMatrix extends StatelessWidget {
  const RoleMatrix({super.key});

  static const rows = <(String, bool, bool, bool)>[
    ('See numbers, users and the activity log', true, true, true),
    ('Change app settings', true, true, false),
    ('Switch AI provider and replace keys', true, true, false),
    ('Give free plans and delete accounts', true, true, false),
    ('Invite, remove and change admins', true, false, false),
  ];

  static const footer =
      'Everyone, in every role, signs in with two steps: a password, then a '
      'code from an authenticator app. Nobody, in any role, can see a saved '
      'API key. If an admin loses their phone and recovery codes, the owner '
      "can reset their two-step sign-in. Nobody can reset the owner's.";

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    Widget mark(bool yes) => Semantics(
      label: yes ? 'Yes' : 'No',
      child: ExcludeSemantics(
        child: Icon(
          yes ? Icons.check : Icons.remove,
          size: 20,
          color: yes ? c.brand : c.muted,
        ),
      ),
    );
    return AcPanel(
      flush: true,
      footer: const Text(footer),
      child: AcDataTable(
        columns: const [
          AcColumn('', flex: 4, primary: true),
          AcColumn('Owner'),
          AcColumn('Admin'),
          AcColumn('Viewer'),
        ],
        rows: [
          for (final (what, owner, admin, viewer) in rows)
            AcTableRow(
              cells: [Text(what), mark(owner), mark(admin), mark(viewer)],
            ),
        ],
      ),
    );
  }
}
