import '../models/savings_challenge.dart';

/// Ipon challenges. Every method may throw a `Failure`.
abstract class SavingsRepository {
  /// Every challenge with its ticks, latest start first.
  Stream<List<SavingsChallenge>> watchChallenges();

  /// Adds the challenge or replaces the one with its id; ticks are left
  /// alone. Once a box is ticked only the name and the accounts can change.
  Future<void> saveChallenge(SavingsChallenge challenge);

  /// Removes the challenge and its ticks. Transfers already made stay, and
  /// no balance changes.
  Future<void> deleteChallenge(String id);

  /// Ticks box [slot]. On a connected challenge this also moves its amount
  /// between the two accounts and records the transfer, in one transaction.
  Future<void> tick(String id, int slot);

  /// Clears box [slot] and takes back its transfer, if it made one.
  Future<void> untick(String id, int slot);
}
