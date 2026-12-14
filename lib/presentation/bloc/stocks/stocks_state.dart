import 'package:equatable/equatable.dart';

import '../../../domain/failures.dart';
import '../../../domain/models/market_mover.dart';
import '../../../domain/models/stock_data.dart';
import '../../../domain/models/stock_transaction.dart';
import '../../../domain/money/money.dart';
import '../../../domain/stocks/portfolio.dart';

class StocksState extends Equatable {
  StocksState({
    this.isLoading = false,
    this.failure,
    this.currentStock,
    List<StockTransaction> portfolioTransactions = const [],
    this.latestPrices = const {},
    this.marketMovers,
    this.marketMoversLoading = false,
    this.marketMoversFailure,
    this.tradeSeq = 0,
  }) : portfolioTransactions = List.unmodifiable(portfolioTransactions);

  final bool isLoading;
  final Failure? failure;
  final StockData? currentStock;
  final List<StockTransaction> portfolioTransactions;

  /// Latest per-share prices at [kPriceScale].
  final Map<String, Decimal> latestPrices;
  final MarketMoversData? marketMovers;
  final bool marketMoversLoading;
  final Failure? marketMoversFailure;

  /// Bumped after each recorded trade.
  final int tradeSeq;

  String? get error => failure?.userMessage;
  String? get marketMoversError => marketMoversFailure?.userMessage;

  late final Portfolio portfolio = Portfolio(portfolioTransactions);

  Map<String, int> get portfolioHoldings => portfolio.holdings;
  Map<String, Decimal> get averageCostBasis => portfolio.averageCost;
  Money get unrealizedGainLossYTD => portfolio.unrealizedGainLoss(latestPrices);
  Money get realizedGainLossYTD => portfolio.realizedGainLossYtd;
  Money get totalInvested => portfolio.totalInvested;

  StocksState copyWith({
    bool? isLoading,
    Failure? failure,
    StockData? currentStock,
    List<StockTransaction>? portfolioTransactions,
    Map<String, Decimal>? latestPrices,
    MarketMoversData? marketMovers,
    bool? marketMoversLoading,
    Failure? marketMoversFailure,
    int? tradeSeq,
  }) {
    return StocksState(
      isLoading: isLoading ?? this.isLoading,
      failure: failure,
      currentStock: currentStock ?? this.currentStock,
      portfolioTransactions:
          portfolioTransactions ?? this.portfolioTransactions,
      latestPrices: latestPrices ?? this.latestPrices,
      marketMovers: marketMovers ?? this.marketMovers,
      marketMoversLoading: marketMoversLoading ?? this.marketMoversLoading,
      marketMoversFailure: marketMoversFailure,
      tradeSeq: tradeSeq ?? this.tradeSeq,
    );
  }

  @override
  List<Object?> get props => [
    isLoading,
    failure,
    currentStock,
    portfolioTransactions,
    latestPrices,
    marketMovers,
    marketMoversLoading,
    marketMoversFailure,
    tradeSeq,
  ];
}
