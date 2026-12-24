import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../data/core/combine_latest.dart';
import '../../../domain/clock.dart';
import '../../../domain/failures.dart';
import '../../../domain/ledger/account_ledger.dart';
import '../../../domain/ledger/reconcile_sheet.dart';
import '../../../domain/models/account.dart';
import '../../../domain/models/expense.dart';
import '../../../domain/models/income.dart';
import '../../../domain/models/loan_entry.dart';
import '../../../domain/models/reconciliation.dart';
import '../../../domain/models/stock_transaction.dart';
import '../../../domain/models/transfer.dart';
import '../../../domain/money/money.dart';
import '../../../domain/repositories/account_repository.dart';
import '../../../domain/repositories/expense_repository.dart';
import '../../../domain/repositories/income_repository.dart';
import '../../../domain/repositories/loan_repository.dart';
import '../../../domain/repositories/reconciliation_repository.dart';
import '../../../domain/repositories/stock_repository.dart';

part 'ledger_event.dart';
part 'ledger_state.dart';

/// One account's ledger and its reconciliation against bank statements.
/// Made for the ledger and reconcile pages, one per page.
@Scope('session')
@injectable
class LedgerBloc extends Bloc<LedgerEvent, LedgerState> {
  LedgerBloc(
    this._accounts,
    this._expenses,
    this._incomes,
    this._loans,
    this._stocks,
    this._reconciliations,
    this._clock,
  ) : super(const LedgerLoading()) {
    on<LoadLedger>(_onLoad, transformer: restartable());
    // One queue, so a tick can't land after the finish it belongs to.
    on<LedgerWrite>(_onWrite, transformer: sequential());
  }

  final AccountRepository _accounts;
  final ExpenseRepository _expenses;
  final IncomeRepository _incomes;
  final LoanRepository _loans;
  final StockRepository _stocks;
  final ReconciliationRepository _reconciliations;
  final Clock _clock;
  int _failureSeq = 0;

  Future<void> _onLoad(LoadLedger event, Emitter<LedgerState> emit) async {
    emit(const LedgerLoading());
    final id = event.accountId;
    final records =
        combineLatest3<
          List<Expense>,
          List<Income>,
          List<Transfer>,
          (List<Expense>, List<Income>, List<Transfer>)
        >(
          _expenses.watchAllExpenses(),
          _incomes.watchAllIncomes(),
          _accounts.watchTransfers(),
          (e, i, t) => (e, i, t),
        );
    final others =
        combineLatest3<
          List<LoanEntry>,
          List<StockTransaction>,
          List<Account>,
          (List<LoanEntry>, List<StockTransaction>, List<Account>)
        >(
          _loans.watchEntries(),
          _stocks.watchTransactions(),
          _accounts.watchAccounts(),
          (l, s, a) => (l, s, a),
        );
    final ticks =
        combineLatest2<
          List<Reconciliation>,
          List<ClearedEntry>,
          (List<Reconciliation>, List<ClearedEntry>)
        >(
          _reconciliations.watchReconciliations(id),
          _reconciliations.watchCleared(id),
          (r, c) => (r, c),
        );
    await emit.forEach<LedgerState>(
      combineLatest3(records, others, ticks, (r, o, t) {
        final account = o.$3.where((a) => a.id == id).firstOrNull;
        if (account == null) return const LedgerMissing();
        final ledger = AccountLedger.build(
          account: account,
          expenses: r.$1,
          incomes: r.$2,
          transfers: r.$3,
          loanEntries: o.$1,
          trades: o.$2,
          reconciliations: t.$1,
        );
        return LedgerLoaded(
          ReconcileSheet.build(
            ledger: ledger,
            reconciliations: t.$1,
            cleared: t.$2,
            today: _clock.now(),
          ),
        );
      }),
      onData: (s) => s,
      onError: (e, _) => LedgerError(toFailure(e)),
    );
  }

  Future<void> _onWrite(LedgerWrite event, Emitter<LedgerState> emit) async {
    final s = state;
    if (s is! LedgerLoaded) return;
    try {
      await _apply(event, s.sheet);
    } catch (e) {
      final now = state;
      if (now is LedgerLoaded) {
        emit(now.withFailure(toFailure(e), ++_failureSeq));
      }
    }
  }

  Future<void> _apply(LedgerWrite event, ReconcileSheet sheet) {
    Reconciliation open() =>
        sheet.open ??
        (throw const ValidationFailure('No reconciliation is in progress.'));
    switch (event) {
      case StartReconciling(:final statementDate, :final endingBalance):
        return _reconciliations.start(
          accountId: sheet.ledger.account.id,
          statementDate: statementDate,
          endingBalance: endingBalance,
        );
      case UpdateStatement(:final statementDate, :final endingBalance):
        return _reconciliations.updateStatement(
          open().id,
          statementDate: statementDate,
          endingBalance: endingBalance,
        );
      case TickEntries(:final keys, :final ticked):
        return _reconciliations.setCleared(open().id, [
          for (final e in sheet.candidates)
            if (keys.contains(e.key)) e,
        ], cleared: ticked);
      case FinishReconciling(:final adjust):
        final gap = sheet.difference ?? Money.zero(open().adjustment.currency);
        if (!gap.isZero && !adjust) {
          throw const ValidationFailure(
            "The ticked records don't add up to the statement yet.",
          );
        }
        return _reconciliations.finish(
          open().id,
          ticked: sheet.ticked,
          adjustment: gap,
        );
      case DiscardReconciling():
        return _reconciliations.discard(open().id);
      case ReopenReconciliation(:final id):
        return _reconciliations.reopen(id);
    }
  }
}
