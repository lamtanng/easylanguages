import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/lesson.dart';

/// Height of a label chip and the margin between it and the photo edge.
const double kLabelHeight = 28;
const double kLabelMargin = 8;
const double kLabelGap = 6;

/// A dot closer than this to a rail would sit under that rail's labels, so it
/// uses the opposite rail instead.
const double _railClearance = kLabelHeight + 2 * kLabelMargin;

const _activeColor = Color(0xFFB65B32);
const _idleColor = Color(0xFF284E40);

/// Left offsets for labels laid out on one horizontal rail.
///
/// Each label wants to be centred on its object ([centers]); labels are kept
/// in order of their centres, pushed apart by [gap] so they never overlap, and
/// kept inside [0, total]. [widths] must already fit: the caller caps them so
/// that all labels and gaps fit in [total].
List<double> layoutRail({
  required List<double> centers,
  required List<double> widths,
  required double total,
  double gap = kLabelGap,
}) {
  assert(centers.length == widths.length);
  final n = centers.length;
  final order = List<int>.generate(n, (i) => i)
    ..sort((a, b) => centers[a].compareTo(centers[b]));
  final lefts = List<double>.filled(n, 0);
  for (final i in order) {
    final room = math.max(0.0, total - widths[i]);
    lefts[i] = (centers[i] - widths[i] / 2).clamp(0.0, room).toDouble();
  }
  // Push right so nothing overlaps its left neighbour...
  for (var k = 1; k < n; k++) {
    final previous = order[k - 1];
    final current = order[k];
    final minimum = lefts[previous] + widths[previous] + gap;
    if (lefts[current] < minimum) lefts[current] = minimum;
  }
  // ...then pull back left if that ran past the right edge.
  for (var k = n - 1; k >= 0; k--) {
    final current = order[k];
    final limit = k == n - 1 ? total : lefts[order[k + 1]] - gap;
    final maximum = limit - widths[current];
    if (lefts[current] > maximum) lefts[current] = maximum;
  }
  for (var i = 0; i < n; i++) {
    if (lefts[i] < 0) lefts[i] = 0;
  }
  return lefts;
}

/// Where one object's label sits and where its arrow points, in pixels of the
/// photo area.
class PlacedLabel {
  const PlacedLabel({
    required this.object,
    required this.rect,
    required this.anchor,
    required this.onTop,
  });

  final LessonObject object;
  final Rect rect;
  final Offset anchor;
  final bool onTop;

  /// Where the arrow leaves the chip: the middle of the edge facing the photo.
  Offset get tail => Offset(rect.center.dx, onTop ? rect.bottom : rect.top);
}

/// Places every label for a photo area of [size]. Pure, so it is tested
/// without drawing anything.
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
  // Each label goes on the rail nearest its dot, so arrows are short and do
  // not cross the photo; a dot too close to that rail uses the other one.
  final topIndexes = <int>[];
  final bottomIndexes = <int>[];
  for (var i = 0; i < objects.length; i++) {
    final dy = anchors[i].dy;
    var top = dy < size.height / 2;
    if (top && dy < _railClearance) {
      top = false;
    } else if (!top && dy > size.height - _railClearance) {
      top = true;
    }
    (top ? topIndexes : bottomIndexes).add(i);
  }

  // With many objects one rail can run out of room (all dots in one half).
  // Move the labels whose dots are closest to the other edge across, as long
  // as that rail would not sit on top of their dot.
  double load(List<int> indexes) =>
      indexes.fold(0.0, (sum, i) => sum + labelWidth(objects[i])) +
      kLabelGap * math.max(0, indexes.length - 1);
  void balance(List<int> from, List<int> to, {required bool fromTop}) {
    while (from.length > 1 && load(from) > size.width) {
      int? pick;
      for (final i in from) {
        final dy = anchors[i].dy;
        final allowed = fromTop
            ? dy <= size.height - _railClearance
            : dy >= _railClearance;
        if (!allowed) continue;
        final closer = pick == null
            ? true
            : (fromTop ? dy > anchors[pick].dy : dy < anchors[pick].dy);
        if (closer) pick = i;
      }
      if (pick == null) break;
      from.remove(pick);
      to.add(pick);
    }
  }

  balance(topIndexes, bottomIndexes, fromTop: true);
  balance(bottomIndexes, topIndexes, fromTop: false);
  final placed = List<PlacedLabel?>.filled(objects.length, null);

  void rail(List<int> indexes, {required bool onTop}) {
    if (indexes.isEmpty) return;
    final room =
        (size.width - kLabelGap * (indexes.length - 1)) / indexes.length;
    final widths = <double>[
      for (final i in indexes)
        math.min(labelWidth(objects[i]), math.max(room, 0.0)).toDouble(),
    ];
    final lefts = layoutRail(
      centers: [for (final i in indexes) anchors[i].dx],
      widths: widths,
      total: size.width,
    );
    final top = onTop
        ? kLabelMargin
        : size.height - kLabelMargin - kLabelHeight;
    for (var k = 0; k < indexes.length; k++) {
      final i = indexes[k];
      placed[i] = PlacedLabel(
        object: objects[i],
        rect: Rect.fromLTWH(lefts[k], top, widths[k], kLabelHeight),
        anchor: anchors[i],
        onTop: onTop,
      );
    }
  }

  rail(topIndexes, onTop: true);
  rail(bottomIndexes, onTop: false);
  return [for (final p in placed) p!];
}

/// Dots on the photo with an arrow from each to a name tag on the nearest
/// edge. Tapping a tag or a dot selects that object.
class PointLabels extends StatelessWidget {
  const PointLabels({
    super.key,
    required this.objects,
    required this.selectedId,
    required this.onSelect,
  });

  final List<LessonObject> objects;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  static const _textStyle = TextStyle(
    color: Colors.white,
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );
  static const _chipPadding = 10.0;

  double _labelWidth(LessonObject object) {
    final painter = TextPainter(
      text: TextSpan(text: object.word, style: _textStyle),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width + 2 * _chipPadding + 2;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      final placed = placeLabels(objects, size, labelWidth: _labelWidth);
      // The selected one is drawn last so its arrow is never hidden.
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
                painter: _ArrowPainter(placed: ordered, selectedId: selectedId),
              ),
            ),
          ),
          for (final p in ordered) ...[_dotTarget(p), _chip(p)],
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
    left: p.anchor.dx - 20,
    top: p.anchor.dy - 20,
    width: 40,
    height: 40,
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
              color: active ? _activeColor : _idleColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white, width: active ? 2 : 1.5),
              boxShadow: const [
                BoxShadow(color: Color(0x55000000), blurRadius: 4),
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
  _ArrowPainter({required this.placed, required this.selectedId});

  final List<PlacedLabel> placed;
  final String? selectedId;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in placed) {
      final active = p.object.id == selectedId;
      final color = active ? _activeColor : _idleColor;
      final from = p.tail;
      final to = p.anchor;
      // A white halo under the line keeps it visible on dark and light photos.
      final halo = Paint()
        ..color = Colors.white
        ..strokeWidth = active ? 5 : 4
        ..strokeCap = StrokeCap.round;
      final line = Paint()
        ..color = color
        ..strokeWidth = active ? 2.5 : 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(from, to, halo);
      canvas.drawLine(from, to, line);
      canvas.drawCircle(to, active ? 9 : 7.5, Paint()..color = Colors.white);
      canvas.drawCircle(to, active ? 6 : 5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ArrowPainter old) =>
      old.selectedId != selectedId || !identical(old.placed, placed);
}
