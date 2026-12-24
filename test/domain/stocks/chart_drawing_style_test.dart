import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/stocks/chart_drawing.dart';

void main() {
  Map<String, Object?> drawing(Object? style) => {
    'id': 'f',
    'kind': 'fib',
    'points': [
      {'t': '2026-11-02', 'p': 3.1},
      {'t': '2026-12-01', 'p': 3.6},
    ],
    'color': '#787B86',
    'style': style,
  };

  test('a point keeps the time of an hourly bar, but nothing odd', () {
    Map<String, Object?> at(String t) => {
      'id': 'h',
      'kind': 'horizontal',
      'points': [
        {'t': t, 'p': 3.1},
      ],
      'color': '#787B86',
      'style': {
        'hideOn': ['hour', 'fourHours', 'minute'],
      },
    };
    final d = ChartDrawing.fromJson(at('2026-12-23T16:00'))!;
    expect(d.points.single.day, '2026-12-23T16:00');
    expect(d.style['hideOn'], ['hour', 'fourHours']);
    expect(ChartDrawing.fromJson(d.toJson()), d);
    expect(ChartDrawing.fromJson(at('2026-12-23T16')), isNull);
  });

  test('ranges are saved from two points; the ruler never is', () {
    for (final kind in ['priceRange', 'dateRange', 'datePriceRange']) {
      final d = ChartDrawing.fromJson({
        ...drawing({'label': false, 'fillOn': false}),
        'kind': kind,
      })!;
      expect(d.kind.name, kind);
      expect(d.style, {'label': false, 'fillOn': false});
      expect(ChartDrawing.fromJson(d.toJson()), d);
    }
    expect(ChartDrawing.fromJson({...drawing(null), 'kind': 'ruler'}), isNull);
  });

  test('a lock is saved, and only a real one is read', () {
    final open = ChartDrawing.fromJson(drawing(null))!;
    expect(open.locked, isFalse);
    expect(open.toJson().containsKey('locked'), isFalse);
    final d = ChartDrawing.fromJson({...drawing(null), 'locked': true})!;
    expect(d.locked, isTrue);
    expect(d, isNot(open));
    expect(ChartDrawing.fromJson(d.toJson()), d);
    expect(
      ChartDrawing.fromJson({...drawing(null), 'locked': 'yes'})!.locked,
      isFalse,
    );
  });

  test('hiding is saved, and only a real one is read', () {
    final shown = ChartDrawing.fromJson(drawing(null))!;
    expect(shown.hidden, isFalse);
    expect(shown.toJson().containsKey('hidden'), isFalse);
    final d = ChartDrawing.fromJson({...drawing(null), 'hidden': true})!;
    expect(d.hidden, isTrue);
    expect(d, isNot(shown));
    expect(ChartDrawing.fromJson(d.toJson()), d);
    expect(
      ChartDrawing.fromJson({...drawing(null), 'hidden': 1})!.hidden,
      isFalse,
    );
  });

  test('keeps the settings dialog values and round-trips them', () {
    final style = {
      'width': 2,
      'dash': 'dashed',
      'text': 'Supply zone',
      'textColor': '#f23645',
      'fontSize': 16,
      'bold': true,
      'vAlign': 'top',
      'hAlign': 'right',
      'labels': false,
      'trendline': false,
      'fillAlpha': 30,
      'hideOn': ['week', 'quarter'],
      'levels': [
        {'v': 0, 'on': true, 'c': '#787B86'},
        {'v': 1.618, 'on': false, 'c': '#2962FF'},
      ],
    };
    final d = ChartDrawing.fromJson(drawing(style))!;
    expect(d.style, style);
    expect(ChartDrawing.fromJson(d.toJson()), d);
  });

  test('drops bad values, so the page falls back to its defaults', () {
    final d = ChartDrawing.fromJson(
      drawing({
        'width': 9,
        'dash': 'wavy',
        'text': 'x' * 501,
        'textColor': 'red',
        'fontSize': 2,
        'vAlign': 'up',
        'bold': 'yes',
        'unknown': 1,
        'hideOn': ['day', 'year', 3],
        'levels': [
          {'v': 0.5, 'on': true, 'c': 'nope'},
        ],
      }),
    )!;
    expect(d.style, {
      'hideOn': ['day'],
    });
  });

  test('no style is empty and left out of the JSON', () {
    final d = ChartDrawing.fromJson(drawing(null))!;
    expect(d.style, isEmpty);
    expect(d.toJson().containsKey('style'), isFalse);
  });
}
