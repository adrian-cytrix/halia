part of 'savings_bloc.dart';

sealed class SavingsEvent extends Equatable {
  const SavingsEvent();

  @override
  List<Object?> get props => [];
}

final class LoadSavings extends SavingsEvent {
  const LoadSavings();
}

/// Adds or replaces an ipon challenge. Never moves cash.
final class SaveChallenge extends SavingsEvent {
  const SaveChallenge(this.challenge);

  final SavingsChallenge challenge;

  @override
  List<Object?> get props => [challenge];
}

final class DeleteChallenge extends SavingsEvent {
  const DeleteChallenge(this.id);

  final String id;

  @override
  List<Object?> get props => [id];
}

/// Ticks or clears box [slot]; moves its amount on a connected challenge.
final class TickSavings extends SavingsEvent {
  const TickSavings(this.id, this.slot, {required this.ticked});

  final String id;
  final int slot;
  final bool ticked;

  @override
  List<Object?> get props => [id, slot, ticked];
}
