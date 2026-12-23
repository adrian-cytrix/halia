import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/stocks/chart_indicator.dart';
import 'package:halia/domain/stocks/indicator_plots.dart';
import 'package:halia/domain/stocks/plot_style.dart';
import 'package:halia/domain/stocks/weekly_bars.dart';

void main() {
  IndicatorConfig d(IndicatorKind k) =>
      IndicatorConfig.defaults(k, 1, 0xFF2563EB);

  test('every indicator lists its plots once, with at most one fill', () {
    for (final k in IndicatorKind.values) {
      final plots = IndicatorPlots.of(d(k));
      final ids = [for (final p in plots) p.id];
      expect(ids.toSet(), hasLength(ids.length), reason: k.name);
      expect(
        plots.where((p) => p.role == PlotRole.fill),
        hasLength(lessThanOrEqualTo(1)),
        reason: k.name,
      );
      for (final p in plots.where((p) => p.role == PlotRole.level)) {
        expect(p.level, isNotNull, reason: '${k.name} ${p.id}');
      }
    }
    // Indicators drawn their own way have nothing to style.
    expect(IndicatorPlots.of(d(IndicatorKind.tpo)), isEmpty);
    expect(IndicatorPlots.of(d(IndicatorKind.impulse)), isEmpty);
    expect(IndicatorPlots.of(d(IndicatorKind.patterns)), isEmpty);
  });

  test('RSI: the line, its MA, three bands and the background', () {
    expect(
      [for (final p in IndicatorPlots.of(d(IndicatorKind.rsi))) p.id],
      ['main', 'ma', 'upperBand', 'middleBand', 'lowerBand', 'background'],
    );
  });

  test("a plot's look is its defaults with the user's changes", () {
    final c = d(IndicatorKind.macd);
    final h = IndicatorPlots.look(c, 'histogram')!;
    expect(h.visible, isTrue);
    expect(h.type, PlotType.columns);
    expect(h.customColor, isFalse);
    final styled = c.withStyle(
      'histogram',
      const PlotStyle(color: 0xFF000000, type: PlotType.area, width: 3),
    );
    final s = IndicatorPlots.look(styled, 'histogram')!;
    expect(s.color, 0xFF000000);
    expect(s.customColor, isTrue);
    expect(s.type, PlotType.area);
    expect(s.width, 3);
    expect(IndicatorPlots.look(c, 'nope'), isNull);
  });

  test('levels go where the user puts them, within the scale', () {
    PlotStyle at(double v) => PlotStyle(level: v);
    double? level(IndicatorConfig c, String id) =>
        IndicatorPlots.of(c).firstWhere((p) => p.id == id).level;
    final ravi = d(IndicatorKind.ravi);
    for (final k in [IndicatorKind.ravi, IndicatorKind.raviTk]) {
      expect(level(d(k), 'threshold'), 1);
      expect(level(d(k), 'thresholdDown'), -1);
    }
    final moved = ravi
        .withStyle('threshold', at(5))
        .withStyle('thresholdDown', at(-1.5));
    expect(level(moved, 'threshold'), 5);
    expect(level(moved, 'thresholdDown'), -1.5);
    expect(moved.problem, isNull);
    expect(IndicatorConfig.fromJson(moved.toJson()), moved);
    expect(moved.withDefaultStyle(), ravi);

    expect(ravi.withStyle('threshold', at(-4)).problem, isNotNull);
    expect(ravi.withStyle('threshold', at(double.nan)).problem, isNotNull);
    final rsi = d(IndicatorKind.rsi);
    expect(rsi.withStyle('upperBand', at(80)).problem, isNull);
    expect(rsi.withStyle('upperBand', at(101)).problem, isNotNull);
    expect(rsi.withStyle('upperBand', at(30)).problem, isNotNull);
    for (final k in IndicatorKind.values) {
      expect(d(k).problem, isNull, reason: k.name);
    }
  });

  test("the legend's colour follows the main line's style", () {
    final c = d(IndicatorKind.sma);
    expect(IndicatorPlots.mainColor(c), 0xFF2563EB);
    expect(
      IndicatorPlots.mainColor(
        c.withStyle('main', const PlotStyle(color: 0xFFFF0000)),
      ),
      0xFFFF0000,
    );
  });

  group('IndicatorConfig styles', () {
    test('saved and read back', () {
      final c = d(IndicatorKind.rsi)
          .withStyle(
            'ma',
            const PlotStyle(
              visible: false,
              color: 0xFF112233,
              width: 2,
              dash: LineDash.dotted,
              type: PlotType.step,
              priceLine: true,
            ),
          )
          .copyWith(
            precision: 3,
            scaleLabels: false,
            onDaily: false,
            onWeekly: true,
            onMonthly: false,
            onQuarterly: false,
          );
      expect(IndicatorConfig.fromJson(c.toJson()), c);
    });

    test('older saves read with the defaults', () {
      final json = d(IndicatorKind.sma).toJson()
        ..remove('styles')
        ..remove('precision')
        ..remove('scaleLabels')
        ..remove('onDaily')
        ..remove('onWeekly');
      final c = IndicatorConfig.fromJson(json)!;
      expect(c.styles, isEmpty);
      expect(c.precision, -1);
      expect(c.scaleLabels, isTrue);
      expect(c.shownOn(BarSize.day), isTrue);
      expect(c.shownOn(BarSize.week), isTrue);
    });

    test('a style with no changes is dropped', () {
      final c = d(IndicatorKind.sma)
          .withStyle('main', const PlotStyle(width: 2))
          .withStyle('main', const PlotStyle());
      expect(c.styles, isEmpty);
    });

    test('Defaults resets style and visibility, not the inputs', () {
      final c = d(IndicatorKind.sma)
          .copyWith(length: 50, precision: 4, onWeekly: false)
          .withStyle('main', const PlotStyle(width: 3));
      final reset = c.withDefaultStyle();
      expect(reset.length, 50);
      expect(reset.styles, isEmpty);
      expect(reset.precision, -1);
      expect(reset.onWeekly, isTrue);
    });

    test('shown on the timeframes picked, never on none', () {
      final c = d(IndicatorKind.sma).copyWith(onWeekly: false);
      expect(c.shownOn(BarSize.day), isTrue);
      expect(c.shownOn(BarSize.week), isFalse);
      expect(c.problem, isNull);
      expect(c.copyWith(onDaily: false).problem, isNull);
      expect(
        c
            .copyWith(
              onIntraday: false,
              onDaily: false,
              onMonthly: false,
              onQuarterly: false,
            )
            .problem,
        isNotNull,
      );
      expect(c.shownOn(BarSize.month), isTrue);
      expect(c.copyWith(onQuarterly: false).shownOn(BarSize.quarter), isFalse);
      expect(c.copyWith(precision: 9).problem, isNotNull);
    });
  });
}
