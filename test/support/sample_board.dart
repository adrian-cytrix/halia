import 'package:halia/domain/models/market_board.dart';
import 'package:halia/domain/money/money.dart';

MarketQuote quote(
  String symbol, {
  MarketSector sector = MarketSector.services,
  String price = '10',
  String change = '0',
  int volume = 100,
  String turnover = '1000000',
  bool inIndex = false,
}) => MarketQuote(
  symbol: symbol,
  sector: sector,
  price: Decimal.parse(price),
  change: Decimal.parse(change),
  volume: volume,
  turnover: Decimal.parse(turnover),
  inIndex: inIndex,
);

/// Two up, one down, one flat and one that didn't trade.
final sampleBoard = MarketBoard(
  status: 'Open',
  fetchedAt: DateTime(2026, 12, 23, 10, 30),
  quotes: [
    quote('ICT', change: '0.2', turnover: '9000000', inIndex: true),
    quote('GLO', change: '0.1', turnover: '4000000', inIndex: true),
    quote(
      'BDO',
      sector: MarketSector.financials,
      change: '-0.5',
      turnover: '8000000',
      inIndex: true,
    ),
    quote('COL', sector: MarketSector.financials, turnover: '3000000'),
    quote('AAA', sector: MarketSector.holding, volume: 0, turnover: '0'),
  ],
);
