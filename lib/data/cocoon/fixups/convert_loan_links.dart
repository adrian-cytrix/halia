import 'package:cocoon/cocoon.dart';

import '../../../domain/clock.dart';
import '../../repositories/cocoon_loan_repository.dart';
import '../docs/docs.dart';

/// One-time fix-up: borrowing and repayments used to be incomes and
/// expenses linked to a loan. They are loan entries now, so they no longer
/// count as earnings or spending. Each linked income becomes a borrowing
/// and each linked expense a repayment, with the same account, amount,
/// date and note; balances don't change. Expenses the lender paid stay
/// expenses. Links to loans that no longer exist are cleared.
abstract final class ConvertLoanLinks {
  static const doneFlag = 'converted_loan_links';

  static Future<void> runOnce(Cocoon db, {Clock clock = const Clock()}) async {
    if (await db.prefs.getBool(doneFlag) ?? false) return;
    final loanIds = {
      for (final s in (await db.collection(loans).get()).docs) s.id,
    };
    final byLoanExpenses = <String, Set<String>>{};
    final byLoanIncomes = <String, Set<String>>{};
    final orphanExpenses = <DocSnapshot<ExpenseDoc>>[];
    final orphanIncomes = <DocSnapshot<IncomeDoc>>[];
    for (final s in (await db.collection(expenses).get()).docs) {
      final l = s.data.loanId;
      if (l.isEmpty || s.data.paidByLender) continue;
      if (loanIds.contains(l)) {
        (byLoanExpenses[l] ??= {}).add(s.id);
      } else {
        orphanExpenses.add(s);
      }
    }
    for (final s in (await db.collection(incomes).get()).docs) {
      final l = s.data.loanId;
      if (l.isEmpty) continue;
      if (loanIds.contains(l)) {
        (byLoanIncomes[l] ??= {}).add(s.id);
      } else {
        orphanIncomes.add(s);
      }
    }
    final repo = CocoonLoanRepository(db, clock);
    for (final l in {...byLoanExpenses.keys, ...byLoanIncomes.keys}) {
      await repo.convertRecords(
        l,
        expenseIds: byLoanExpenses[l] ?? const {},
        incomeIds: byLoanIncomes[l] ?? const {},
      );
    }
    final now = clock.now().toUtc();
    final batch = db.batch();
    for (final s in orphanExpenses) {
      batch.set(s.ref, s.data.copyWith(loanId: '', updatedAt: now));
    }
    for (final s in orphanIncomes) {
      batch.set(s.ref, s.data.copyWith(loanId: '', updatedAt: now));
    }
    await batch.commit();
    await db.prefs.setBool(doneFlag, true);
  }
}
