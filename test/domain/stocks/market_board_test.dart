import 'package:flutter_test/flutter_test.dart';
import 'package:halia/domain/models/market_board.dart';

import '../../support/sample_board.dart';

void main() {
  test('breadth counts traded stocks and keeps untraded ones apart', () {
    final b = MarketBreadth.of(sampleBoard.quotes);
    expect((b.advances, b.declines, b.unchanged, b.untraded), (2, 1, 1, 1));
    expect(b.traded, 4);
    expect(b.ratio, 2);
  });

  test('no decliners means no ratio', () {
    expect(MarketBreadth.of([quote('A', change: '1')]).ratio, isNull);
    expect(MarketBreadth.of(const []).traded, 0);
  });

  test('change percent is over the previous close', () {
    expect(quote('A', price: '11', change: '1').changePercent, 10);
    // Nothing to compare with.
    expect(quote('A', price: '1', change: '1').changePercent, 0);
  });
}
