import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:vt_design/vt_design.dart';

import 'ac_controls.dart';

/// One column of an [AcDataTable].
@immutable
class AcColumn {
  const AcColumn(
    this.label, {
    this.flex = 1,
    this.numeric = false,
    this.primary = false,
  });

  /// The header, and the left-hand label when the table is stacked.
  final String label;

  /// Share of the width on wide screens.
  final int flex;

  /// Right-aligned.
  final bool numeric;

  /// The cell that heads the card when stacked (shown bold, no label).
  final bool primary;
}

/// One row of an [AcDataTable]: a widget per column, in order.
@immutable
class AcTableRow {
  const AcTableRow({
    required this.cells,
    this.onTap,
    this.semanticLabel,
    this.detail,
  });

  final List<Widget> cells;

  /// Makes the whole row a button (open a user, expand a log entry).
  final VoidCallback? onTap;

  /// What a screen reader says for a tappable row.
  final String? semanticLabel;

  /// Shown full width under the row (an expanded log entry).
  final Widget? detail;
}

/// A table that becomes a list of cards at 720 and below, like the
/// mockup's: each cell on its own line with the column name on the left.
///
/// ```dart
/// AcDataTable(
///   columns: const [
///     AcColumn('Email', flex: 3, primary: true),
///     AcColumn('Joined'),
///     AcColumn('Plans', numeric: true),
///   ],
///   rows: [
///     for (final u in users)
///       AcTableRow(
///         onTap: () => context.go('/users/${u.id}'),
///         semanticLabel: 'Open ${u.email}',
///         cells: [Text(u.email), Text(joined(u)), Text('${u.plans}')],
///       ),
///   ],
/// )
/// ```
///
/// Put it in an `AcPanel(flush: true, …)`. Give [forceStacked] in tests to
/// pick a layout whatever the screen size.
class AcDataTable extends StatelessWidget {
  const AcDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.forceStacked,
  });

  final List<AcColumn> columns;
  final List<AcTableRow> rows;
  final bool? forceStacked;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final stacked = forceStacked ?? AcBreakpoints.stacked(context);
    final divider = Divider(height: 1, thickness: 1, color: c.line);

    Widget tappable(AcTableRow row, Widget child) => row.onTap == null
        ? child
        : Semantics(
            button: true,
            label: row.semanticLabel,
            child: InkWell(
              onTap: row.onTap,
              hoverColor: c.canvas,
              child: child,
            ),
          );

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) divider,
            tappable(
              row,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (j, col) in columns.indexed)
                      if (col.primary)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: DefaultTextStyle.merge(
                            style: VtText.label.copyWith(
                              color: c.ink,
                              height: 1.5,
                            ),
                            child: row.cells[j],
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                col.label,
                                style: VtText.caption.copyWith(
                                  color: c.muted,
                                  height: 24 / 14,
                                ),
                              ),
                              const SizedBox(width: VtSpace.x4),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: DefaultTextStyle.merge(
                                    textAlign: TextAlign.right,
                                    child: row.cells[j],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ),
            if (row.detail != null)
              Container(
                color: c.canvas,
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                child: row.detail,
              ),
          ],
        ],
      );
    }

    Widget line(List<Widget> cells, {required bool header}) => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 24 - 16,
        vertical: header ? 10 : 13,
      ),
      child: Row(
        children: [
          for (final (j, col) in columns.indexed)
            Expanded(
              flex: col.flex,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: col.numeric
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: cells[j],
                ),
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        line([
          for (final col in columns)
            Text(
              col.label,
              style: VtText.caption.copyWith(
                color: c.muted,
                fontWeight: FontWeight.w600,
                fontVariations: const [FontVariation('wght', 600)],
              ),
            ),
        ], header: true),
        for (final row in rows) ...[
          divider,
          tappable(
            row,
            DefaultTextStyle.merge(
              style: VtText.body.copyWith(color: c.ink),
              child: line(row.cells, header: false),
            ),
          ),
          if (row.detail != null)
            Container(
              color: c.canvas,
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
              child: row.detail,
            ),
        ],
      ],
    );
  }
}

/// One key number: a label, a large figure and a line beneath it. With
/// [onTap] the whole cell is a button that goes somewhere.
///
/// ```dart
/// AcLedger(children: [
///   AcStatCell(label: 'Sign-ups', value: '312',
///     sub: Text('Up 8% on the 30 days before'),
///     onTap: () => context.go('/analytics')),
/// ])
/// ```
class AcStatCell extends StatelessWidget {
  const AcStatCell({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.onTap,
  });

  final String label;
  final String value;
  final Widget? sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final stacked = AcBreakpoints.stacked(context);
    final sub = this.sub;
    final content = Padding(
      padding: stacked
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 14)
          : const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: VtText.caption.copyWith(color: c.muted)),
          const SizedBox(height: 2),
          Text(
            value,
            style: (stacked ? VtText.titleL : VtText.display).copyWith(
              color: c.ink,
              fontSize: stacked ? 26 : 30,
              height: stacked ? 32 / 26 : 36 / 30,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (sub != null) ...[
            const SizedBox(height: 2),
            DefaultTextStyle.merge(
              style: VtText.caption.copyWith(color: c.muted),
              child: sub,
            ),
          ],
        ],
      ),
    );
    return Material(
      color: c.surface,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, hoverColor: c.canvas, child: content),
    );
  }
}

/// A bordered grid of [AcStatCell]s separated by hairlines: [columns]
/// across (3 by default), 2 across at 720 and below.
class AcLedger extends StatelessWidget {
  const AcLedger({super.key, required this.children, this.columns = 3});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final width = MediaQuery.sizeOf(context).width;
    final cols = width <= AcBreakpoints.stack
        ? 2
        : (columns > 3 && width <= AcBreakpoints.gateSplit ? 2 : columns);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += cols) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < cols; j++) ...[
                if (j > 0) VerticalDivider(width: 1, color: c.line),
                Expanded(
                  child: i + j < children.length
                      ? children[i + j]
                      : ColoredBox(color: c.surface),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: c.line),
        borderRadius: BorderRadius.circular(VtRadius.l),
        boxShadow: c.e1,
        color: c.surface,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) Divider(height: 1, color: c.line),
            r,
          ],
        ],
      ),
    );
  }
}

/// One bar of an [AcBarChart].
@immutable
class AcBar {
  const AcBar({required this.value, required this.label, this.tip});

  final double value;

  /// The x-axis name; the first and last are printed under the chart.
  final String label;

  /// Shown in the readout line while the bar is hovered or focused.
  final String? tip;
}

/// A plain bar chart with a y axis (top, middle, zero), first and last
/// x labels, and a readout line above it that shows [summary] and switches
/// to a bar's tip on hover. The chart is one image to a screen reader,
/// described by [summary].
///
/// ```dart
/// AcBarChart(
///   bars: [for (final p in points) AcBar(value: p.v, label: p.day,
///     tip: '${p.day}: ${p.v.round()} sign-ups')],
///   summary: '312 sign-ups in 30 days, about 10 a day.',
/// )
/// AcBarChart(bars: rates, summary: '…', suffix: '%', error: true)
/// ```
class AcBarChart extends StatefulWidget {
  const AcBarChart({
    super.key,
    required this.bars,
    required this.summary,
    this.suffix = '',
    this.error = false,
  });

  final List<AcBar> bars;
  final String summary;

  /// Printed after axis numbers, for example `%`.
  final String suffix;

  /// Draws the bars in the error colour (failure rates).
  final bool error;

  /// The axis top for a largest value of [v]: 1, 2, 4, 5 or 8 times a
  /// power of ten, as in the mockup.
  static double niceMax(double v) {
    if (v <= 0) return 1;
    final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    final m = v / p;
    final step = m <= 1
        ? 1
        : m <= 2
        ? 2
        : m <= 4
        ? 4
        : m <= 5
        ? 5
        : m <= 8
        ? 8
        : 10;
    return step * p;
  }

  @override
  State<AcBarChart> createState() => _AcBarChartState();
}

class _AcBarChartState extends State<AcBarChart> {
  int? _hover;

  String _fmt(double v) {
    final s = v == v.roundToDouble() ? v.round().toString() : v.toString();
    return '$s${widget.suffix}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final bars = widget.bars;
    final max = AcBarChart.niceMax(
      bars.fold<double>(0, (m, b) => math.max(m, b.value)),
    );
    final double height = AcBreakpoints.stacked(context) ? 160 : 200;
    final axis = VtText.caption.copyWith(color: c.muted, height: 1);
    final hover = _hover;
    final readout = hover != null && hover < bars.length
        ? (bars[hover].tip ??
              '${bars[hover].label}: ${_fmt(bars[hover].value)}')
        : widget.summary;

    return Semantics(
      image: true,
      label: 'Chart. ${widget.summary}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(readout, style: VtText.caption.copyWith(color: c.muted)),
            const SizedBox(height: VtSpace.x3),
            SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_fmt(max), style: axis),
                      Text(_fmt(max / 2), style: axis),
                      Text(_fmt(0), style: axis),
                    ],
                  ),
                  const SizedBox(width: VtSpace.x3),
                  Expanded(
                    child: CustomPaint(
                      painter: _GridPainter(c.line, c.lineStrong),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final (i, b) in bars.indexed)
                              Expanded(
                                child: MouseRegion(
                                  onEnter: (_) => setState(() => _hover = i),
                                  onExit: (_) => setState(() {
                                    if (_hover == i) _hover = null;
                                  }),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: bars.length > 45 ? 0.5 : 2,
                                    ),
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: FractionallySizedBox(
                                        heightFactor: (b.value / max).clamp(
                                          0.01,
                                          1.0,
                                        ),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: widget.error
                                                ? c.error
                                                : (hover == i
                                                      ? c.brandPressed
                                                      : c.brand),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                                  top: Radius.circular(3),
                                                ),
                                          ),
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (bars.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(bars.first.label, style: axis.copyWith(height: 20 / 14)),
                  Text(bars.last.label, style: axis.copyWith(height: 20 / 14)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.line, this.base);

  final Color line;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawLine(Offset.zero, Offset(size.width, 0), p);
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      p,
    );
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      p..color = base,
    );
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.line != line || old.base != base;
}

/// A horizontal meter, with a tick at [mark] (80% by default, where the
/// Cloudflare allowance warning starts).
///
/// ```dart
/// AcMeter(value: used / limit, tone: AcTone.warn,
///   label: '8,640 of 10,000 neurons used today')
/// AcMeter(value: 0.4, mark: null, label: '40%')   // plain track
/// ```
///
/// [value] is 0 to 1 and is clamped. [label] is what a screen reader hears.
class AcMeter extends StatelessWidget {
  const AcMeter({
    super.key,
    required this.value,
    required this.label,
    this.tone = AcTone.ok,
    this.mark = 0.8,
    this.height = 12,
  });

  final double value;
  final String label;
  final AcTone tone;
  final double? mark;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    final fill = switch (tone) {
      AcTone.warn => c.caution,
      AcTone.bad => c.error,
      _ => c.brand,
    };
    final mark = this.mark;
    return Semantics(
      label: label,
      value: '${(value.clamp(0, 1) * 100).round()}%',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.sunken,
                      borderRadius: BorderRadius.circular(VtRadius.full),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: value <= 0
                      ? 0
                      : math.max(4, box.maxWidth * value.clamp(0, 1)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(VtRadius.full),
                    ),
                  ),
                ),
                if (mark != null)
                  Positioned(
                    left: box.maxWidth * mark - 1,
                    top: -4,
                    bottom: -4,
                    width: 2,
                    child: ColoredBox(color: c.lineStrong),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of mutually exclusive choices (7 days / 30 days / 90 days).
///
/// ```dart
/// AcSegmented<int>(
///   label: 'Time period',
///   options: const [(7, '7 days'), (30, '30 days'), (90, '90 days')],
///   value: days,
///   onChanged: (d) => setState(() => days = d),
/// )
/// ```
///
/// [label] names the group for a screen reader. A null [onChanged]
/// disables every option.
class AcSegmented<T> extends StatelessWidget {
  const AcSegmented({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.vt;
    return Semantics(
      container: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: c.sunken,
          borderRadius: BorderRadius.circular(VtRadius.m),
        ),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            for (final (v, text) in options)
              Semantics(
                button: true,
                selected: v == value,
                child: Material(
                  color: v == value ? c.brandContainer : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    onTap: onChanged == null ? null : () => onChanged!(v),
                    borderRadius: BorderRadius.circular(9),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: kAcControl - 6,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          text,
                          style: VtText.caption.copyWith(
                            color: v == value ? c.onBrandContainer : c.muted,
                            fontWeight: FontWeight.w600,
                            fontVariations: const [FontVariation('wght', 600)],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
