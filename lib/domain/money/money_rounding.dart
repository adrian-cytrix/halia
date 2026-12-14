/// Explicit rounding modes for money computations.
enum MoneyRounding {
  /// Banker's rounding; the default for computed values.
  halfEven,

  /// Half away from zero.
  halfUp,

  /// Toward zero.
  down,
}
