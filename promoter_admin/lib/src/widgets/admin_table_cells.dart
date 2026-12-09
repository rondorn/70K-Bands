import 'package:flutter/material.dart';

/// Sizes to [Edit] + [Delete] side by side without stretching the column.
const adminTableActionsColumn = IntrinsicColumnWidth();

/// Descriptions rows with Create Description / Attach Link.
const adminTableWideActionsColumn = IntrinsicColumnWidth();

const adminTableIntrinsicColumn = IntrinsicColumnWidth();

/// Cache dates like `08-03-2026-12` on one line (same-day bump suffix).
const adminTableCacheDateWidth = 120.0;
const adminTableCacheDateColumn = FixedColumnWidth(adminTableCacheDateWidth);

const adminTableFlexColumn = FlexColumnWidth(1);
const adminTableWideFlexColumn = FlexColumnWidth(2);

/// Artist Day values are about five characters (`Day 1`). Used on the open
/// Duo in portrait so Country can take the leftover width.
const adminTableShortDayWidth = 64.0;
const adminTableShortDayColumn = FixedColumnWidth(adminTableShortDayWidth);

/// Constrains width so long values wrap instead of pushing action buttons off screen.
/// Omit [maxWidth] so the cell uses the full column width (for flex columns).
Widget adminTableText(
  String text, {
  double? maxWidth,
  TextStyle? style,
  int? maxLines,
  TextOverflow? overflow,
}) {
  if (text.isEmpty) {
    return Text('—', style: style ?? const TextStyle(color: Colors.grey));
  }
  final textWidget = Text(
    text,
    style: style,
    softWrap: true,
    maxLines: maxLines,
    overflow: overflow,
  );
  if (maxWidth == null) {
    return textWidget;
  }
  return ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: textWidget,
  );
}

/// Action buttons in a single horizontal row (never stacked vertically).
Widget adminTableActions(List<Widget> children) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        children[i],
      ],
    ],
  );
}

Widget adminTableActionsHeading({
  String label = 'Actions',
}) {
  return Center(child: Text(label));
}

/// Heading that yields when the column is narrower than the label.
///
/// [DataColumn.label] sits in a [Row] with soft wrap off, so a label wider
/// than the column paints the debug overflow stripe. [Flexible] keeps that
/// row inside the cell and ellipsizes the word.
Widget adminTableEllipsisHeading(String label) {
  return Flexible(
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
    ),
  );
}

Widget adminTableActionsCell(
  List<Widget> children,
) {
  return Center(child: adminTableActions(children));
}

/// Lets [DataTable] rows grow when cell text wraps.
const adminTableRowHeight = double.infinity;
