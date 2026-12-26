import 'package:cocoon/cocoon.dart';

import '../../domain/models/savings_challenge.dart';
import '../../domain/money/money.dart';
import '../cocoon/docs/savings_challenge_doc.dart';
import '../cocoon/docs/savings_tick_doc.dart';
import 'date_mapping.dart';

DateTime _day(int on) => DateTime(on ~/ 10000, on ~/ 100 % 100, on % 100);

extension SavingsChallengeDocToDomain on DocSnapshot<SavingsChallengeDoc> {
  SavingsChallenge toDomain([Map<int, SavingsTick> ticks = const {}]) {
    final currency = Currency.of(data.currency);
    return SavingsChallenge(
      id: id,
      name: data.name,
      method: data.method,
      currency: currency,
      startOn: _day(data.startOn),
      endOn: _day(data.endOn),
      frequency: data.frequency,
      amount: data.amountMinor == 0
          ? null
          : Money.fromMinor(data.amountMinor, currency),
      step: data.stepMinor == 0
          ? null
          : Money.fromMinor(data.stepMinor, currency),
      seed: data.seed,
      fromAccountId: data.fromAccountId,
      toAccountId: data.toAccountId,
      ticks: ticks,
    );
  }
}

extension SavingsTickDocToDomain on SavingsTickDoc {
  SavingsTick toDomain() => SavingsTick(
    amount: Money.fromMinor(amountMinor, Currency.of(currency)),
    moved: moved,
  );
}

extension SavingsChallengeToDoc on SavingsChallenge {
  SavingsChallengeDoc toDoc({required DateTime now, DateTime? createdAt}) =>
      SavingsChallengeDoc(
        name: name.trim(),
        method: method,
        currency: currency.code,
        startOn: localYyyymmdd(startOn),
        endOn: localYyyymmdd(endOn),
        frequency: frequency,
        amountMinor: amount.minor,
        stepMinor: step.minor,
        seed: seed,
        fromAccountId: fromAccountId,
        toAccountId: toAccountId,
        createdAt: (createdAt ?? now).toUtc(),
        updatedAt: now.toUtc(),
      );
}
