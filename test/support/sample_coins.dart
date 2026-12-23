import 'package:halia/domain/models/crypto_board.dart';
import 'package:halia/domain/money/money.dart';

CryptoQuote coin(
  String name, {
  String price = '1',
  double change = 0,
  String turnover = '5000000',
  String fullName = '',
}) => CryptoQuote(
  symbol: '${name}USDT',
  name: fullName,
  price: Decimal.parse(price),
  changePercent: change,
  turnover: Decimal.parse(turnover),
);

/// Two up, two down; TINY moved most but hardly traded.
final sampleCoins = CryptoBoard(
  fetchedAt: DateTime(2026, 12, 23, 19, 30),
  quotes: [
    coin('ETH', price: '3400.5', change: -1.2, turnover: '300000000'),
    coin(
      'BTC',
      fullName: 'Bitcoin',
      price: '97123.45',
      change: 0.32,
      turnover: '519127705.3',
    ),
    coin('PEPE', price: '0.00000853', change: 8.5, turnover: '20000000'),
    coin('SOL', price: '190.12', change: -4.1, turnover: '90000000'),
    coin('TINY', price: '0.5', change: 300, turnover: '900'),
  ],
);
