part of 'assistant_bloc.dart';

sealed class AssistantEvent extends Equatable {
  const AssistantEvent();

  @override
  List<Object?> get props => [];
}

/// Loads the saved service, model, key presence and consent.
final class AssistantStarted extends AssistantEvent {
  const AssistantStarted();
}

final class AssistantProviderSelected extends AssistantEvent {
  const AssistantProviderSelected(this.provider);

  final AiProvider provider;

  @override
  List<Object?> get props => [provider];
}

final class AssistantModelChanged extends AssistantEvent {
  const AssistantModelChanged(this.model);

  final String model;

  @override
  List<Object?> get props => [model];
}

/// Stores the user's key for the current service on this device.
final class AssistantKeySaved extends AssistantEvent {
  const AssistantKeySaved(this.key);

  final String key;

  @override
  List<Object?> get props => [key];
}

final class AssistantKeyRemoved extends AssistantEvent {
  const AssistantKeyRemoved();
}

/// The user agreed that their data is sent to the AI service.
final class AssistantConsentGiven extends AssistantEvent {
  const AssistantConsentGiven();
}

final class AssistantMessageSent extends AssistantEvent {
  const AssistantMessageSent(this.text);

  final String text;

  @override
  List<Object?> get props => [text];
}

final class AssistantChatCleared extends AssistantEvent {
  const AssistantChatCleared();
}
