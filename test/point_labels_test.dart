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

/// True when no two rects overlap and all stay inside [0, total].
void expectTidy(List<Rect> rects, double total) {
  for (final r in rects) {
    expect(r.left, greaterThanOrEqualTo(-1e-9));
    expect(r.right, lessThanOrEqualTo(total + 1e-9));
  }
  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      expect(
        rects[i].overlaps(rects[j]),
        isFalse,
        reason: '${rects[i]} overlaps ${rects[j]}',
      );
    }
  }
}

void main() {
  group('layoutRail', () {
    test('centres a lone label on its object and keeps it inside', () {
      expect(layoutRail(centers: [100], widths: [40], total: 300), [80]);
      expect(layoutRail(centers: [5], widths: [40], total: 300), [0]);
      expect(layoutRail(centers: [295], widths: [40], total: 300), [260]);
      expect(layoutRail(centers: [], widths: [], total: 300), isEmpty);
    });

    test('pushes labels apart, keeping the order of their objects', () {
      final lefts = layoutRail(
        centers: [150, 152, 148],
        widths: [60, 60, 60],
        total: 300,
      );
      // Objects at 148, 150, 152 are index 2, 0, 1.
      expect(lefts[2] < lefts[0] && lefts[0] < lefts[1], isTrue);
      expectTidy([
        for (var i = 0; i < 3; i++) Rect.fromLTWH(lefts[i], 0, 60, 10),
      ], 300);
    });

    test('pulls labels back when pushing ran past the right edge', () {
      final lefts = layoutRail(
        centers: [250, 270, 290],
        widths: [60, 60, 60],
        total: 300,
      );
      expectTidy([
        for (var i = 0; i < 3; i++) Rect.fromLTWH(lefts[i], 0, 60, 10),
      ], 300);
      expect(lefts[2] + 60, lessThanOrEqualTo(300));
    });

    test('gap is kept between neighbours', () {
      final lefts = layoutRail(
        centers: [100, 100],
        widths: [50, 50],
        total: 300,
        gap: 10,
      );
      expect((lefts[1] - lefts[0]).abs(), greaterThanOrEqualTo(60));
    });
  });

  group('placeLabels', () {
    const size = Size(300, 200);

    test('scales each anchor to the photo and puts labels on the top rail', () {
      final placed = placeLabels(
        [
          object('desk', point: const NormPoint(0.5, 0.4)),
          object('cup', point: const NormPoint(0.2, 0.3)),
        ],
        size,
        labelWidth: fixedWidth(50),
      );
      expect(placed[0].anchor, const Offset(150, 80));
      expect(placed[1].anchor, const Offset(60, 60));
      for (final p in placed) {
        expect(p.onTop, isTrue);
        expect(p.rect.top, kLabelMargin);
        expect(p.rect.height, kLabelHeight);
      }
      expectTidy(placed.map((p) => p.rect).toList(), size.width);
    });

    test('each label goes on the rail nearest its dot', () {
      final placed = placeLabels(
        [
          object('helmet', point: const NormPoint(0.5, 0.3)),
          object('bicycle', point: const NormPoint(0.5, 0.65)),
        ],
        size,
        labelWidth: fixedWidth(50),
      );
      expect(placed[0].onTop, isTrue);
      expect(placed[1].onTop, isFalse);
      expect(placed[1].rect.bottom, size.height - kLabelMargin);
      // The arrow leaves the edge of the chip that faces the photo.
      expect(placed[0].tail.dy, placed[0].rect.bottom);
      expect(placed[1].tail.dy, placed[1].rect.top);
    });

    test('a dot too close to its nearest rail uses the opposite one', () {
      final placed = placeLabels(
        [
          object(
            'plant',
            point: const NormPoint(0.15, 0.08),
          ), // 16 px from the top
          object(
            'rug',
            point: const NormPoint(0.6, 0.92),
          ), // 16 px from the bottom
        ],
        size,
        labelWidth: fixedWidth(50),
      );
      expect(placed[0].onTop, isFalse);
      expect(placed[1].onTop, isTrue);
      // Neither label covers its own dot.
      for (final p in placed) {
        expect(p.rect.contains(p.anchor), isFalse);
      }
    });

    test('many crowded objects still get tidy labels that fit', () {
      final placed = placeLabels(
        [
          for (var i = 0; i < 5; i++)
            object('thing$i', point: NormPoint(0.5 + i * 0.01, 0.6)),
        ],
        size,
        labelWidth: fixedWidth(80), // 5 x 80 would not fit in 300
      );
      expectTidy(placed.map((p) => p.rect).toList(), size.width);
      for (final p in placed) {
        expect(p.rect.width, lessThanOrEqualTo(80));
      }
    });

    test('eight dots in one half share both rails instead of shrinking', () {
      final placed = placeLabels(
        [
          for (var i = 0; i < 8; i++)
            object(
              'thing$i',
              point: NormPoint(0.06 + i * 0.12, 0.6 + (i % 3) * 0.05),
            ),
        ],
        size,
        labelWidth: fixedWidth(60), // 8 x 60 cannot fit on one 300 px rail
      );
      final top = placed.where((p) => p.onTop).toList();
      final bottom = placed.where((p) => !p.onTop).toList();
      expect(top, isNotEmpty);
      expect(bottom, isNotEmpty);
      for (final rail in [top, bottom]) {
        expectTidy(rail.map((p) => p.rect).toList(), size.width);
        for (final p in rail) {
          expect(p.rect.width, 60, reason: 'not shrunk');
        }
      }
      // No label covers its own dot.
      for (final p in placed) {
        expect(p.rect.contains(p.anchor), isFalse);
      }
    });

    test('a label is not moved to a rail that would cover its dot', () {
      // All dots hug the bottom edge, so the bottom rail cannot be used for
      // them; they stay on top and shrink rather than sit on their dots.
      final placed = placeLabels(
        [
          for (var i = 0; i < 6; i++)
            object('low$i', point: NormPoint(0.1 + i * 0.15, 0.95)),
        ],
        size,
        labelWidth: fixedWidth(60),
      );
      for (final p in placed) {
        expect(p.onTop, isTrue);
        expect(p.rect.contains(p.anchor), isFalse);
      }
      expectTidy(placed.map((p) => p.rect).toList(), size.width);
    });

    test('an object without a point uses the centre of its box', () {
      final placed = placeLabels(
        [object('table', box: const NormBox(0.2, 0.4, 0.4, 0.2))],
        size,
        labelWidth: fixedWidth(50),
      );
      expect(placed.single.anchor.dx, closeTo(120, 1e-9));
      expect(placed.single.anchor.dy, closeTo(100, 1e-9));
    });

    test('a point slightly outside the photo is kept on its edge', () {
      final placed = placeLabels(
        [object('lamp', point: const NormPoint(1.2, -0.1))],
        size,
        labelWidth: fixedWidth(50),
      );
      expect(placed.single.anchor, const Offset(300, 0));
    });

    test('no objects or an empty area give no labels', () {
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

    testWidgets('tapping the dot itself also selects the object', (
      tester,
    ) async {
      final taps = await pumpLabels(tester);
      final origin = tester.getTopLeft(find.byType(PointLabels));
      // desk is at (0.5, 0.7) of 300 x 200.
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
