import 'package:easy_languages/domain/lesson.dart';
import 'package:easy_languages/ui/point_labels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

LessonObject object(String word, {NormPoint? point, NormBox? box}) =>
    LessonObject(
      id: word,
      word: word,
      wordMeaning: 'nghĩa của $word',
      wordIpa: '/$word/',
      box: box ?? const NormBox(0.4, 0.4, 0.2, 0.2),
      point: point,
      phrases: const [],
    );

double Function(LessonObject) fixedWidth(double width) =>
    (_) => width;

const size = Size(300, 200);

/// Length of the arrow: from the dot to the nearest point of its tag.
double arrowLength(PlacedLabel p) => (p.tail - p.anchor).distance;

/// Every tag is inside the photo, no two overlap, and none covers a dot.
void expectTidy(List<PlacedLabel> placed, Size area) {
  for (final p in placed) {
    expect(p.rect.left, greaterThanOrEqualTo(-1e-9), reason: p.object.word);
    expect(p.rect.top, greaterThanOrEqualTo(-1e-9), reason: p.object.word);
    expect(p.rect.right, lessThanOrEqualTo(area.width + 1e-9));
    expect(p.rect.bottom, lessThanOrEqualTo(area.height + 1e-9));
  }
  for (var i = 0; i < placed.length; i++) {
    for (var j = i + 1; j < placed.length; j++) {
      expect(
        placed[i].rect.overlaps(placed[j].rect),
        isFalse,
        reason: '${placed[i].object.word} overlaps ${placed[j].object.word}',
      );
    }
    for (final other in placed) {
      expect(
        placed[i].rect.inflate(kDotRadius).contains(other.anchor),
        isFalse,
        reason:
            '${placed[i].object.word} covers the dot of ${other.object.word}',
      );
    }
  }
}

void main() {
  group('placeLabels', () {
    test(
      'a tag sits right next to its dot, on the right when there is room',
      () {
        final placed = placeLabels(
          [object('desk', point: const NormPoint(0.3, 0.5))],
          size,
          labelWidth: fixedWidth(60),
        );
        final p = placed.single;
        expect(p.anchor, const Offset(90, 100));
        expect(p.rect.left, 90 + kDotRadius + kLabelGap);
        expect(p.rect.center.dy, 100);
        expect(p.rect.size, const Size(60, kLabelHeight));
        // The arrow is only the gap between the dot and the tag.
        expect(arrowLength(p), closeTo(kDotRadius + kLabelGap, 1e-9));
      },
    );

    test('near the right edge the tag moves to the left of its dot', () {
      final p = placeLabels(
        [object('lamp', point: const NormPoint(0.92, 0.5))],
        size,
        labelWidth: fixedWidth(60),
      ).single;
      expect(p.rect.right, p.anchor.dx - kDotRadius - kLabelGap);
      expectTidy([p], size);
    });

    test(
      'a dot in a corner still gets a tag inside the photo, off the dot',
      () {
        for (final point in const [
          NormPoint(0.02, 0.03),
          NormPoint(0.98, 0.03),
          NormPoint(0.02, 0.97),
          NormPoint(0.98, 0.97),
        ]) {
          final p = placeLabels(
            [object('thing', point: point)],
            size,
            labelWidth: fixedWidth(60),
          ).single;
          expectTidy([p], size);
          expect(arrowLength(p), lessThan(40));
        }
      },
    );

    test('spread-out objects all keep the shortest arrow', () {
      final placed = placeLabels(
        [
          object('a', point: const NormPoint(0.15, 0.2)),
          object('b', point: const NormPoint(0.55, 0.3)),
          object('c', point: const NormPoint(0.2, 0.75)),
          object('d', point: const NormPoint(0.6, 0.8)),
        ],
        size,
        labelWidth: fixedWidth(50),
      );
      expectTidy(placed, size);
      for (final p in placed) {
        expect(arrowLength(p), closeTo(kDotRadius + kLabelGap, 1e-9));
      }
    });

    test('neighbours step aside instead of overlapping', () {
      // Two dots close together: both tags cannot be on the right.
      final placed = placeLabels(
        [
          object('left', point: const NormPoint(0.4, 0.5)),
          object('right', point: const NormPoint(0.48, 0.52)),
        ],
        size,
        labelWidth: fixedWidth(60),
      );
      expectTidy(placed, size);
      // Still close: nowhere near the edge of the photo.
      for (final p in placed) {
        expect(arrowLength(p), lessThan(45));
      }
    });

    test('eight crowded objects still get tidy tags, none on a dot', () {
      final placed = placeLabels(
        [
          for (var i = 0; i < 8; i++)
            object(
              'thing$i',
              point: NormPoint(0.35 + (i % 4) * 0.1, 0.4 + (i ~/ 4) * 0.15),
            ),
        ],
        size,
        labelWidth: fixedWidth(60),
      );
      expect(placed, hasLength(8));
      expectTidy(placed, size);
    });

    test('the result does not depend on the order of the objects', () {
      final objects = [
        object('a', point: const NormPoint(0.3, 0.4)),
        object('b', point: const NormPoint(0.38, 0.45)),
        object('c', point: const NormPoint(0.7, 0.6)),
        object('d', point: const NormPoint(0.5, 0.2)),
      ];
      Map<String, Rect> byWord(List<LessonObject> list) => {
        for (final p in placeLabels(list, size, labelWidth: fixedWidth(55)))
          p.object.word: p.rect,
      };
      final forward = byWord(objects);
      final backward = byWord(objects.reversed.toList());
      expect(backward, forward);
    });

    test('a wide word is cut to half the photo width', () {
      final p = placeLabels(
        [object('extraordinarily-long-word', point: const NormPoint(0.5, 0.5))],
        size,
        labelWidth: fixedWidth(400),
      ).single;
      expect(p.rect.width, 150);
      expectTidy([p], size);
    });

    test('an object without a point uses the centre of its box', () {
      final p = placeLabels(
        [object('table', box: const NormBox(0.2, 0.4, 0.4, 0.2))],
        size,
        labelWidth: fixedWidth(50),
      ).single;
      expect(p.anchor.dx, closeTo(120, 1e-9));
      expect(p.anchor.dy, closeTo(100, 1e-9));
    });

    test('a point slightly outside the photo is kept on its edge', () {
      final p = placeLabels(
        [object('lamp', point: const NormPoint(1.2, -0.1))],
        size,
        labelWidth: fixedWidth(50),
      ).single;
      expect(p.anchor, const Offset(300, 0));
      expectTidy([p], size);
    });

    test('no objects or an empty area give no tags', () {
      expect(placeLabels([], size, labelWidth: fixedWidth(50)), isEmpty);
      expect(
        placeLabels([object('a')], Size.zero, labelWidth: fixedWidth(50)),
        isEmpty,
      );
    });
  });

  group('PointLabels widget', () {
    Future<List<String>> pumpLabels(
      WidgetTester tester, {
      String? selected,
    }) async {
      final taps = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 200,
                child: PointLabels(
                  objects: [
                    object('desk', point: const NormPoint(0.5, 0.7)),
                    object('cup', point: const NormPoint(0.2, 0.55)),
                    object('plant', point: const NormPoint(0.85, 0.1)),
                  ],
                  selectedId: selected,
                  onSelect: taps.add,
                ),
              ),
            ),
          ),
        ),
      );
      return taps;
    }

    testWidgets('shows a tag for every object and selects on tap', (
      tester,
    ) async {
      final taps = await pumpLabels(tester);
      for (final word in ['desk', 'cup', 'plant']) {
        expect(find.text(word), findsOneWidget);
      }
      await tester.tap(find.text('cup'));
      await tester.tap(find.text('plant'));
      expect(taps, ['cup', 'plant']);
    });

    testWidgets('the tag is next to its dot, not at the edge of the photo', (
      tester,
    ) async {
      await pumpLabels(tester);
      final origin = tester.getTopLeft(find.byType(PointLabels));
      final dot = origin + const Offset(150, 140); // desk at (0.5, 0.7)
      final tag = tester.getRect(find.text('desk'));
      // Within a thumb's width of the dot.
      expect((tag.center - dot).distance, lessThan(60));
    });

    testWidgets('tapping the dot itself also selects the object', (
      tester,
    ) async {
      final taps = await pumpLabels(tester);
      final origin = tester.getTopLeft(find.byType(PointLabels));
      await tester.tapAt(origin + const Offset(150, 140));
      expect(taps, ['desk']);
    });

    testWidgets('tags are announced with the word and its meaning', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpLabels(tester, selected: 'cup');
      expect(
        tester.getSemantics(find.text('cup')),
        isSemantics(
          label: 'cup, nghĩa của cup',
          isButton: true,
          isSelected: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });
}
