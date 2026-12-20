import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/lesson.dart';

/// Height of a name tag.
const double kLabelHeight = 30;

/// Space between the dot and its tag: the arrow is only this long.
const double kLabelGap = 6;

/// Outer radius of a dot, ring included.
const double kDotRadius = 8;

/// Tags keep this far from the photo edge.
const double _edgeMargin = 4;

/// Gaps tried in turn when the nearest spots are taken, so a tag moves away
/// from its dot only as far as it has to.
const List<double> _gaps = [kLabelGap, 18, 32, 50];

const _activeColor = Color(0xFFB65B32);
const _idleColor = Color(0xFF244A3C);

/// Which tags are drawn: every one, only the chosen object's (the others stay
/// plain dots), or none, for a clean look at the photo.
enum TagMode { all, selected, hidden }

/// Where one object's tag sits and where its arrow points, in pixels of the
/// photo area.
class PlacedLabel {
  const PlacedLabel({
    required this.object,
    required this.rect,
    required this.anchor,
  });

  final LessonObject object;
  final Rect rect;
  final Offset anchor;

  /// Where the arrow leaves the tag: the point of the tag nearest to the dot.
  Offset get tail => Offset(
    anchor.dx.clamp(rect.left, rect.right).toDouble(),
    anchor.dy.clamp(rect.top, rect.bottom).toDouble(),
  );
}

/// Places every tag for a photo area of [size], each right next to its own
/// dot. Pure, so it is tested without drawing anything.
///
/// A tag prefers the right of its dot, then left, above, below, then the
/// corners. A spot is refused when it would cover another tag or any dot (its
/// own included) or leave the photo; when all spots at one distance are taken
/// the next distance is tried. Only if nothing is free does the least bad spot
/// win, so every object always gets a tag.
List<PlacedLabel> placeLabels(
  List<LessonObject> objects,
  Size size, {
  required double Function(LessonObject object) labelWidth,
}) {
  if (objects.isEmpty || size.isEmpty) return const [];
  final anchors = [
    for (final o in objects)
      Offset(
        o.anchor.x.clamp(0.0, 1.0) * size.width,
        o.anchor.y.clamp(0.0, 1.0) * size.height,
      ),
  ];
  final maxWidth = math.max(60.0, size.width * 0.5);
  final widths = [
    for (final o in objects) math.min(labelWidth(o), maxWidth).toDouble(),
  ];
  final rects = List<Rect?>.filled(objects.length, null);

  // Top to bottom, left to right: a stable order, so the result does not
  // depend on the order the model listed the objects in.
  final order = List<int>.generate(objects.length, (i) => i)
    ..sort((a, b) {
      final byY = anchors[a].dy.compareTo(anchors[b].dy);
      return byY != 0 ? byY : anchors[a].dx.compareTo(anchors[b].dx);
    });

  for (final i in order) {
    Rect? best;
    var bestCost = double.infinity;
    search:
    for (final gap in _gaps) {
      for (final candidate in _candidates(anchors[i], widths[i], gap, size)) {
        final cost = _cost(candidate, i, anchors, rects);
        if (cost == 0) {
          best = candidate;
          break search;
        }
        if (cost < bestCost) {
          bestCost = cost;
          best = candidate;
        }
      }
    }
    rects[i] = best!;
  }
  return [
    for (var i = 0; i < objects.length; i++)
      PlacedLabel(object: objects[i], rect: rects[i]!, anchor: anchors[i]),
  ];
}

/// Spots around [anchor] at distance [gap] from the dot's edge, in order of
/// preference, each moved back inside the photo if it stuck out.
Iterable<Rect> _candidates(Offset anchor, double w, double gap, Size size) {
  const h = kLabelHeight;
  final d = kDotRadius + gap;
  final spots = <Offset>[
    Offset(anchor.dx + d, anchor.dy - h / 2), // right
    Offset(anchor.dx - d - w, anchor.dy - h / 2), // left
    Offset(anchor.dx - w / 2, anchor.dy - d - h), // above
    Offset(anchor.dx - w / 2, anchor.dy + d), // below
    Offset(anchor.dx + gap, anchor.dy - d - h), // above right
    Offset(anchor.dx - gap - w, anchor.dy - d - h), // above left
    Offset(anchor.dx + gap, anchor.dy + d), // below right
    Offset(anchor.dx - gap - w, anchor.dy + d), // below left
  ];
  double fit(double value, double length, double total) => value
      .clamp(_edgeMargin, math.max(_edgeMargin, total - length - _edgeMargin))
      .toDouble();
  return [
    for (final s in spots)
      Rect.fromLTWH(fit(s.dx, w, size.width), fit(s.dy, h, size.height), w, h),
  ];
}

/// 0 for a free spot, higher for a worse one.
double _cost(Rect rect, int index, List<Offset> anchors, List<Rect?> placed) {
  var cost = 0.0;
  // The tag must not sit on its own dot (it can after being pushed inside).
  if (rect.inflate(kDotRadius).contains(anchors[index])) cost += 100000;
  for (var k = 0; k < anchors.length; k++) {
    if (k == index) continue;
    if (rect.inflate(kDotRadius).contains(anchors[k])) cost += 5000;
    final other = placed[k];
    if (other == null) continue;
    final overlap = rect.inflate(2).intersect(other);
    if (overlap.width > 0 && overlap.height > 0) {
      cost += 1000 + overlap.width * overlap.height;
    }
  }
  return cost;
}

/// Dots on the photo, each with its name tag right next to it and a short
/// arrow between them. Tapping a tag or a dot selects that object.
class PointLabels extends StatelessWidget {
  const PointLabels({
    super.key,
    required this.objects,
    required this.selectedId,
    required this.onSelect,
    this.mode = TagMode.all,
  });

  final List<LessonObject> objects;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final TagMode mode;

  static const _textStyle = TextStyle(
    color: Colors.white,
    fontSize: 14,
    fontWeight: FontWeight.w700,
    height: 1.1,
  );
  static const _chipPadding = 10.0;

  /// Measured in the font the tag is really drawn in, so the tag is never cut
  /// short or left too wide.
  double _labelWidth(BuildContext context, LessonObject object) {
    final painter = TextPainter(
      text: TextSpan(
        text: object.word,
        style: DefaultTextStyle.of(context).style.merge(_textStyle),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width + 2 * _chipPadding + 3;
  }

  bool _showsTag(PlacedLabel p) =>
      mode == TagMode.all || p.object.id == selectedId;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (mode == TagMode.hidden) return const SizedBox.shrink();
      final size = Size(box.maxWidth, box.maxHeight);
      final placed = placeLabels(
        objects,
        size,
        labelWidth: (object) => _labelWidth(context, object),
      );
      // The selected one is drawn last so its tag and arrow are never hidden.
      final ordered = [
        ...placed.where((p) => p.object.id != selectedId),
        ...placed.where((p) => p.object.id == selectedId),
      ];
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _ArrowPainter(
                  placed: ordered,
                  selectedId: selectedId,
                  mode: mode,
                ),
              ),
            ),
          ),
          for (final p in ordered) ...[
            _dotTarget(p),
            if (_showsTag(p)) _chip(p),
          ],
        ],
      );
    },
  );

  /// One spoken label for the tag. The visible word is excluded so a screen
  /// reader does not read it twice.
  Widget _semantics(PlacedLabel p, Widget child) => Semantics(
    button: true,
    selected: p.object.id == selectedId,
    label: '${p.object.word}, ${p.object.wordMeaning}',
    onTap: () => onSelect(p.object.id),
    excludeSemantics: true,
    child: child,
  );

  /// A generous touch area around the dot, since the dot itself is small.
  Widget _dotTarget(PlacedLabel p) => Positioned(
    left: p.anchor.dx - 22,
    top: p.anchor.dy - 22,
    width: 44,
    height: 44,
    child: ExcludeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(p.object.id),
      ),
    ),
  );

  Widget _chip(PlacedLabel p) {
    final active = p.object.id == selectedId;
    return Positioned.fromRect(
      rect: p.rect,
      child: _semantics(
        p,
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelect(p.object.id),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: (active ? _activeColor : _idleColor).withValues(
                alpha: 0.94,
              ),
              borderRadius: BorderRadius.circular(kLabelHeight / 2),
              border: Border.all(color: Colors.white, width: active ? 2 : 1.5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 5,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Center(
              child: Text(
                p.object.word,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _textStyle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter({
    required this.placed,
    required this.selectedId,
    required this.mode,
  });

  final List<PlacedLabel> placed;
  final String? selectedId;
  final TagMode mode;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in placed) {
      final active = p.object.id == selectedId;
      final color = active ? _activeColor : _idleColor;
      final from = p.tail;
      final to = p.anchor;
      // A white halo under the line keeps it visible on dark and light photos.
      // A dot without a tag has no arrow.
      final hasTag = mode == TagMode.all || p.object.id == selectedId;
      if (hasTag && (to - from).distance > 1) {
        canvas.drawLine(
          from,
          to,
          Paint()
            ..color = Colors.white
            ..strokeWidth = active ? 5.5 : 4.5
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawLine(
          from,
          to,
          Paint()
            ..color = color
            ..strokeWidth = active ? 3 : 2.4
            ..strokeCap = StrokeCap.round,
        );
      }
      // A soft halo on dots that are not chosen says they can be tapped.
      if (!active) {
        canvas.drawCircle(
          to,
          kDotRadius + 5,
          Paint()..color = Colors.white.withValues(alpha: 0.35),
        );
      }
      canvas.drawCircle(
        to,
        active ? kDotRadius + 1.5 : kDotRadius,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(to, active ? 6.5 : 5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.selectedId != selectedId ||
      old.mode != mode ||
      !identical(old.placed, placed);
}
