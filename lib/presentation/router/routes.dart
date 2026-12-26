/// Every named route. Navigate with `context.goNamed(Routes.x.name)` or
/// `context.pushNamed(...)`; entities travel as ids in path parameters.
enum Routes {
  dashboard('/dashboard'),
  wallet('/wallet'),
  history('/history'),
  stocks('/stocks'),
  settings('/settings'),

  addAccount('/wallet/accounts/new'),
  editAccount('/wallet/accounts/:accountId/edit'),
  accountLedger('/wallet/accounts/:accountId/ledger'),
  reconcile('/wallet/accounts/:accountId/reconcile'),
  transfer('/wallet/transfer'),
  editTransfer('/transfers/:transferId/edit'),

  addExpense('/expenses/new'),
  editExpense('/expenses/:expenseId/edit'),
  addIncome('/incomes/new'),
  editIncome('/incomes/:incomeId/edit'),

  budgets('/budgets'),
  addBudget('/budgets/new'),
  budget('/budgets/:budgetId'),
  editBudget('/budgets/:budgetId/edit'),

  loans('/loans'),
  addLoan('/loans/new'),
  loan('/loans/:loanId'),
  editLoan('/loans/:loanId/edit'),
  linkLoanRecords('/loans/:loanId/link'),
  payLoan('/loans/:loanId/pay'),
  borrowOnLoan('/loans/:loanId/borrow'),
  editLoanEntry('/loan-entries/:entryId/edit'),

  assets('/assets'),
  addAsset('/assets/new'),
  asset('/assets/:assetId'),
  editAsset('/assets/:assetId/edit'),
  sellAsset('/assets/:assetId/sell'),

  addIpon('/ipon/new'),
  iponChallenge('/ipon/:challengeId'),
  editIpon('/ipon/:challengeId/edit'),

  analytics('/analytics'),
  assistant('/assistant'),
  assistantSettings('/assistant/settings'),
  connectAiApps('/settings/ai-apps'),
  trade('/stocks/trade'),
  editTrade('/stocks/trades/:tradeId/edit'),
  cashDividend('/stocks/dividend'),
  stockChart('/stocks/:symbol/chart'),
  cryptoChart('/crypto/:symbol/chart'),

  expenseCategories('/settings/categories/expenses'),
  incomeCategories('/settings/categories/incomes');

  const Routes(this.path);

  final String path;
}
