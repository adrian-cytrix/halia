import 'package:cocoon/cocoon.dart';
import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';

import 'data/cocoon/fixups/convert_loan_links.dart';
import 'data/cocoon/fixups/widen_price_scale.dart';
import 'data/cocoon/fixups/recover_past_transfers.dart';
import 'data/cocoon/fixups/relabel_to_php.dart';
import 'data/cocoon/user_database.dart';
import 'injection.config.dart';

final getIt = GetIt.instance;

const sessionScope = 'session';

@InjectableInit(
  initializerName: 'init', // default
  preferRelativeImports: true, // default
  asExtension: true, // default
)
void configureInjection() => getIt.init();

/// Opens the app's Cocoon file and pushes the `'session'` scope with the
/// Cocoon repositories and data blocs. Popping the scope closes the file.
Future<void> openSession() async {
  await closeSession();
  final db = await getIt<UserDatabase>().open();
  try {
    // One-time: records made while the default was USD become PHP.
    await RelabelToPhp.runOnce(db);
    // One-time: transfers made before they were recorded, from the log.
    await RecoverPastTransfers.runOnce(db);
    // One-time: loan incomes and expenses become borrowing and repayments.
    await ConvertLoanLinks.runOnce(db);
    // One-time: stock prices go from 4 to 12 stored decimals.
    await WidenPriceScale.runOnce(db);
    getIt.initSessionScope(dispose: db.close);
    // Registered into the session scope just pushed; every session
    // registration is lazy, so nothing has resolved Cocoon yet.
    getIt.registerSingleton<Cocoon>(db);
  } catch (_) {
    if (getIt.hasScope(sessionScope)) {
      await getIt.dropScope(sessionScope);
    } else {
      await db.close();
    }
    rethrow;
  }
}

/// Pops the `'session'` scope, which closes the Cocoon file.
Future<void> closeSession() async {
  if (getIt.hasScope(sessionScope)) await getIt.popScopesTill(sessionScope);
}
