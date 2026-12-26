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

  @override
  Widget build(BuildContext context) {
    if (!isTwoPaneWidth(context)) {
      return ListView(
        padding: padding,
        children: phoneChildren ?? [...left, ...right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: leftFlex,
          child: _FillPane(padding: padding, children: left),
        ),
        SizedBox(width: gap),
        Expanded(
          flex: rightFlex,
          child: _FillPane(padding: padding, children: right),
        ),
      ],
    );
  }
}

/// One tablet pane that fills the height it is given.
///
/// A pane with a few cards used to end halfway down a tall tablet and leave
/// the whole lower half empty. The children now spread over the full height
/// (first at the top, last at the bottom, the spare room shared between
/// them), and a pane whose content is taller than the screen scrolls exactly
/// as before.
class _FillPane extends StatelessWidget {
  const _FillPane({required this.padding, required this.children});

  final EdgeInsetsGeometry padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final insets = padding.resolve(Directionality.of(context));
    return LayoutBuilder(
      builder: (context, constraints) {
        // The last child is the page's action and it belongs at the bottom,
        // where the thumb is. Everything above it is content, and content
        // stacks from the top. Spreading the slack between every child put half
        // a page of nothing under the intro line of a page that passes three
        // children, and no gap at all on a page that passes ten: the hole was a
        // function of the child count. Two children here means one gap, and it
        // sits where it was meant to.
        final Widget body;
        if (children.isEmpty) {
          body = const SizedBox.shrink();
        } else if (children.length == 1) {
          body = children.first;
        } else {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children.sublist(0, children.length - 1),
              ),
              children.last,
            ],
          );
        }
        return SingleChildScrollView(
          child: Padding(
            padding: insets,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - insets.vertical,
              ),
              child: body,
            ),
          ),
        );
      },
    );
  }
}

/// A page list that fills a tablet instead of ending halfway down it.
///
/// On a phone this is the ListView the page always had. On a tablet the
/// column is capped at a readable width, centred, and its children spread
/// over the full height; content taller than the screen scrolls as before.
/// One step per page stays one step: the last action rests at the bottom,
/// where the thumb expects it, instead of floating under the last card.
class FillListView extends StatelessWidget {
  const FillListView({super.key, required this.padding, required this.children});

  final EdgeInsetsGeometry padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!isTabletWidth(context)) {
      return ListView(padding: padding, children: children);
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: _FillPane(padding: padding, children: children),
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
