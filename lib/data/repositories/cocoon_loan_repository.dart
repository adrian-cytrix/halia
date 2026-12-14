import 'package:cocoon/cocoon.dart';
import 'package:injectable/injectable.dart';

import '../../domain/clock.dart';
import '../../domain/failures.dart';
import '../../domain/models/loan.dart';
import '../../domain/models/loan_entry.dart';
import '../../domain/repositories/loan_repository.dart';
import '../cocoon/docs/expense_doc.dart';
import '../cocoon/docs/income_doc.dart';
import '../cocoon/docs/loan_doc.dart';
import '../cocoon/docs/loan_entry_doc.dart';
import '../core/combine_latest.dart';
import '../core/storage_guard.dart';
import '../mappers/loan_entry_mapper.dart';
import '../mappers/loan_mapper.dart';
import 'balance_adjust.dart';

@Scope('session')
@LazySingleton(as: LoanRepository)
final class CocoonLoanRepository implements LoanRepository {
  CocoonLoanRepository(this._db, this._clock);

  final Cocoon _db;
  final Clock _clock;

  CollectionRef<LoanDoc> get _loans => _db.collection(loans);
  CollectionRef<LoanEntryDoc> get _entries => _db.collection(loan_entries);

  static final _entLoan = key(LoanEntryDoc$.loanId);
  static final _entCurrency = key(LoanEntryDoc$.currency);
  static final _entKind = key(LoanEntryDoc$.kind);
  static final _expLoan = key(ExpenseDoc$.loanId);
  static final _expCurrency = key(ExpenseDoc$.currency);
  static final _expByLender = key(ExpenseDoc$.paidByLender);

  /// Entry totals per (loanId, currency, kind), computed in SQLite.
  Stream<Map<(String, String, String), int>> _entryTotals() => _entries
      .groupBy([_entLoan, _entCurrency, _entKind])
      .aggregate([sum(LoanEntryDoc$.amountMinor)])
      .watch()
      .map(
        (groups) => {
          for (final g in groups)
            (g.key(_entLoan), g.key(_entCurrency), g.key(_entKind)): g.getSum(
              LoanEntryDoc$.amountMinor,
            ),
        },
      );

  /// Totals of expenses a lender paid directly, per (loanId, currency).
  Stream<Map<(String, String), int>> _lenderPaidTotals() => _db
      .collection(expenses)
      .groupBy([_expLoan, _expCurrency, _expByLender])
      .aggregate([sum(ExpenseDoc$.amountMinor)])
      .watch()
      .map(
        (groups) => {
          for (final g in groups)
            if (g.key(_expByLender))
              (g.key(_expLoan), g.key(_expCurrency)): g.getSum(
                ExpenseDoc$.amountMinor,
              ),
        },
      );

  @override
  Stream<List<Loan>> watchLoans() => combineLatest3(
    _loans.orderBy(LoanDoc$.name).watch(),
    _entryTotals(),
    _lenderPaidTotals(),
    (
      QueryPage<LoanDoc> page,
      Map<(String, String, String), int> entries,
      Map<(String, String), int> lenderPaid,
    ) => [
      for (final s in page.docs)
        () {
          // Records in another currency than the loan's don't count.
          final c = s.data.currency;
          return s.toDomain(
            addedMinor:
                (entries[(s.id, c, LoanEntryKind.borrow.name)] ?? 0) +
                (lenderPaid[(s.id, c)] ?? 0),
            repaidMinor: entries[(s.id, c, LoanEntryKind.repay.name)] ?? 0,
          );
        }(),
    ],
  ).guarded('watchLoans');

  @override
  Stream<List<LoanEntry>> watchEntries() => _entries
      .orderBy(LoanEntryDoc$.occurredAt, descending: true)
      .watch()
      .map((page) => [for (final s in page.docs) s.toDomain()])
      .guarded('watchLoanEntries');

  void _validate(Loan loan) {
    if (loan.name.trim().isEmpty) {
      throw const ValidationFailure('Enter a name for the loan.');
    }
    if (loan.opening.isNegative) {
      throw const ValidationFailure("The starting balance can't be negative.");
    }
    final d = loan.dueDay;
    if (d != null && (d < 1 || d > 31)) {
      throw const ValidationFailure('The due day must be between 1 and 31.');
    }
  }

  @override
  Future<void> addLoan(Loan loan) async {
    _validate(loan);
    await guardStorage(
      'addLoan',
      () => _loans.doc(loan.id).set(loan.toDoc(now: _clock.now())),
    );
  }

  @override
  Future<void> updateLoan(Loan loan) async {
    _validate(loan);
    await guardStorage(
      'updateLoan',
      () => _db.runTransaction((tx) async {
        final ref = _loans.doc(loan.id);
        final current = await tx.get(ref);
        if (current == null) throw const NotFoundFailure('loan');
        if (current.data.currency != loan.currency.code) {
          throw const ValidationFailure("A loan's currency can't be changed.");
        }
        await tx.set(
          ref,
          loan.toDoc(now: _clock.now(), createdAt: current.data.createdAt),
        );
      }),
    );
  }

  @override
  Future<void> deleteLoan(String id) => guardStorage('deleteLoan', () async {
    final hasEntries =
        (await _entries
                .where(LoanEntryDoc$.loanId.isEqualTo(id))
                .limit(1)
                .get())
            .docs
            .isNotEmpty;
    final lenderPaid = await _db
        .collection(expenses)
        .where(ExpenseDoc$.loanId.isEqualTo(id))
        .get();
    if (hasEntries || lenderPaid.docs.any((s) => s.data.paidByLender)) {
      throw const ValidationFailure(
        'This loan has borrowing or payments. Delete those first.',
      );
    }
    // Old links from before loan entries carry no meaning now; clear them.
    final now = _clock.now().toUtc();
    final batch = _db.batch();
    for (final s in lenderPaid.docs) {
      batch.set(s.ref, s.data.copyWith(loanId: '', updatedAt: now));
    }
    batch.delete(_loans.doc(id));
    await batch.commit();
  });

  Future<LoanDoc> _loanIn(CocoonTransaction tx, String id) async {
    final loan = await tx.get(_loans.doc(id));
    if (loan == null) throw const NotFoundFailure('loan');
    return loan.data;
  }

  void _validateEntry(LoanEntry e) {
    if (!e.amount.isPositive) {
      throw const ValidationFailure('Enter an amount greater than zero.');
    }
    if (e.accountId.isEmpty) {
      throw const ValidationFailure('Choose an account.');
    }
  }

  @override
  Future<void> addEntry(LoanEntry entry) async {
    _validateEntry(entry);
    await guardStorage(
      'addLoanEntry',
      () => _db.runTransaction((tx) async {
        final loan = await _loanIn(tx, entry.loanId);
        if (loan.currency != entry.amount.currency.code) {
          throw ValidationFailure('This loan is in ${loan.currency}.');
        }
        final now = _clock.now();
        await adjustBalance(
          _db,
          tx,
          accountId: entry.accountId,
          deltaMinor: entry.signed.minor,
          currency: entry.amount.currency.code,
          now: now,
        );
        await tx.set(_entries.doc(entry.id), entry.toDoc(now: now));
      }),
    );
  }

  @override
  Future<void> updateEntry(LoanEntry entry) async {
    _validateEntry(entry);
    await guardStorage(
      'updateLoanEntry',
      () => _db.runTransaction((tx) async {
        final ref = _entries.doc(entry.id);
        final old = await tx.get(ref);
        if (old == null) throw const NotFoundFailure('loan entry');
        final now = _clock.now();
        final was = old.toDomain();
        await adjustBalance(
          _db,
          tx,
          accountId: was.accountId,
          deltaMinor: -was.signed.minor,
          currency: was.amount.currency.code,
          now: now,
          required: false,
        );
        await adjustBalance(
          _db,
          tx,
          accountId: entry.accountId,
          deltaMinor: entry.signed.minor,
          currency: entry.amount.currency.code,
          now: now,
        );
        await tx.set(ref, entry.toDoc(now: now, createdAt: old.data.createdAt));
      }),
    );
  }

  @override
  Future<void> deleteEntry(String id) => guardStorage(
    'deleteLoanEntry',
    () => _db.runTransaction((tx) async {
      final ref = _entries.doc(id);
      final old = await tx.get(ref);
      if (old == null) return;
      final was = old.toDomain();
      await adjustBalance(
        _db,
        tx,
        accountId: was.accountId,
        deltaMinor: -was.signed.minor,
        currency: was.amount.currency.code,
        now: _clock.now(),
        required: false,
      );
      await tx.delete(ref);
    }),
  );

  @override
  Future<void> convertRecords(
    String loanId, {
    required Set<String> expenseIds,
    required Set<String> incomeIds,
  }) => guardStorage(
    'convertRecords',
    () => _db.runTransaction((tx) async {
      final loan = await _loanIn(tx, loanId);
      final now = _clock.now().toUtc();
      for (final id in expenseIds) {
        final ref = _db.collection(expenses).doc(id);
        final d = await tx.get(ref);
        if (d == null) throw const NotFoundFailure('expense');
        if (d.data.paidByLender) {
          throw const ValidationFailure(
            'An expense the lender paid stays an expense.',
          );
        }
        if (d.data.currency != loan.currency) {
          throw ValidationFailure('This loan is in ${loan.currency}.');
        }
        await tx.set(
          _entries.doc('from-expense-$id'),
          LoanEntryDoc(
            loanId: loanId,
            kind: LoanEntryKind.repay.name,
            accountId: d.data.accountId,
            amountMinor: d.data.amountMinor,
            currency: d.data.currency,
            occurredAt: d.data.occurredAt,
            occurredOn: d.data.occurredOn,
            note: d.data.note,
            createdAt: d.data.createdAt,
            updatedAt: now,
          ),
        );
        await tx.delete(ref);
      }
      for (final id in incomeIds) {
        final ref = _db.collection(incomes).doc(id);
        final d = await tx.get(ref);
        if (d == null) throw const NotFoundFailure('income');
        if (d.data.currency != loan.currency) {
          throw ValidationFailure('This loan is in ${loan.currency}.');
        }
        await tx.set(
          _entries.doc('from-income-$id'),
          LoanEntryDoc(
            loanId: loanId,
            kind: LoanEntryKind.borrow.name,
            accountId: d.data.accountId,
            amountMinor: d.data.amountMinor,
            currency: d.data.currency,
            occurredAt: d.data.occurredAt,
            occurredOn: d.data.occurredOn,
            note: d.data.note,
            createdAt: d.data.createdAt,
            updatedAt: now,
          ),
        );
        await tx.delete(ref);
      }
    }),
  );
}
