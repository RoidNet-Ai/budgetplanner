import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Where a phone ends and a tablet begins, in logical pixels. Material's own
/// breakpoint, and the width a 7-inch tablet reports in portrait.
const double kTabletBreakpoint = 600;

/// Above this the screens split into two panes. A 7-inch tablet in portrait is
/// 600 wide: it gets the rail and a single full-width column. A 10-inch is 800
/// wide: it gets the rail and two panes.
const double kTwoPaneBreakpoint = 720;

bool isTabletWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kTabletBreakpoint;

bool isTwoPaneWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kTwoPaneBreakpoint;

/// Two panes side by side on a tablet, one column on a phone.
///
/// The page hands over its children and this widget owns the scrolling: on a
/// phone it is the one ListView the page always had, with the same children in
/// the same order, so the phone screen builds and scrolls exactly as it did
/// before. On a tablet each pane scrolls on its own.
class TwoPane extends StatelessWidget {
  const TwoPane({
    super.key,
    required this.padding,
    required this.left,
    required this.right,
    this.gap = 20,
    this.leftFlex = 5,
    this.rightFlex = 6,
    this.phoneChildren,
    this.stretch = true,
  });

  final EdgeInsetsGeometry padding;
  final List<Widget> left;
  final List<Widget> right;

  /// The phone page, when the two panes hold the same children in a different
  /// order. Without it the phone gets left then right.
  final List<Widget>? phoneChildren;
  final double gap;
  final int leftFlex;
  final int rightFlex;

  /// Whether a pane spreads its children over the height it is given.
  ///
  /// A tablet pane is a tall column: with the content pinned to the top, a
  /// screen holding two cards leaves the lower half of a 10-inch display dead,
  /// which reads as a broken layout on the device and not only in the store
  /// art. With this on, the free space goes between the children instead of
  /// under them, and the pane still scrolls when the content is taller than the
  /// screen. A page whose stretched form looks worse can turn it off.
  final bool stretch;

  @override
  Widget build(BuildContext context) {
    if (!isTwoPaneWidth(context)) {
      return ListView(
        padding: padding,
        children: phoneChildren ?? [...left, ...right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: leftFlex, child: _pane(left)),
        SizedBox(width: gap),
        Expanded(flex: rightFlex, child: _pane(right)),
      ],
    );
  }

  /// One tablet pane. [stretch] spreads the children over the pane's height;
  /// without it the pane is the list view it always was.
  Widget _pane(List<Widget> children) {
    if (!stretch) return ListView(padding: padding, children: children);
    return FillColumn(padding: padding, children: children);
  }
}

/// A scrolling column that uses the whole height it is given.
///
/// On a phone and on a short pane this is the list view the page always had.
/// On a tablet the free space goes between the children rather than under
/// them, because a screen whose content stops halfway down a 10-inch display
/// reads as broken on the device itself, not only in the store art. Content
/// taller than the screen scrolls exactly as before.
class FillColumn extends StatelessWidget {
  const FillColumn({
    super.key,
    required this.padding,
    required this.children,
  });

  final EdgeInsetsGeometry padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - padding.vertical),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// A list of cards as one column on a phone and as a grid of columns on a
/// tablet, so a wide screen fills with content instead of stretching one
/// column of cards across it.
///
/// Each row is measured to its tallest card, so a row of cards shares one
/// bottom edge. Reading order stays start to end in both directions.
class CardGrid extends StatelessWidget {
  const CardGrid({
    super.key,
    required this.children,
    this.minItemWidth = 320,
    this.gap = 0,
  });

  final List<Widget> children;

  /// The narrowest a column may get. The number of columns is what fits.
  final double minItemWidth;
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (!isTwoPaneWidth(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = math.max(
          1,
          ((width + gap) / (minItemWidth + gap)).floor(),
        );
        if (columns < 2) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        final rows = <List<Widget>>[];
        for (var i = 0; i < children.length; i += columns) {
          rows.add(children.sublist(i, math.min(i + columns, children.length)));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < columns; c++) ...[
                      if (c > 0) SizedBox(width: gap),
                      Expanded(
                        child: c < rows[r].length
                            ? rows[r][c]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// An action on a card row. On a phone it is the icon alone, as it always was;
/// on a tablet it carries its word beside the icon, because a word is easier to
/// read and easier to hit than a 20-pixel glyph.
class RowAction extends StatelessWidget {
  const RowAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (!isTabletWidth(context)) {
      return IconButton(tooltip: label, icon: Icon(icon), onPressed: onPressed);
    }
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
    );
  }
}
