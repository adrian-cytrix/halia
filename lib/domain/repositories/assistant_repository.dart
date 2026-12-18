import '../assistant/ai_provider.dart';
import '../assistant/chat_entry.dart';
import '../assistant/finance_snapshot.dart';

/// The assistant's settings and API keys, kept only on this device (the
/// system's secure storage). Every method may throw a `Failure`.
abstract class AssistantSettingsRepository {
  Future<AiProvider> getProvider();
  Future<void> saveProvider(AiProvider provider);

  /// The model to use with [provider]; its default when none was chosen.
  Future<String> getModel(AiProvider provider);
  Future<void> saveModel(AiProvider provider, String model);

  /// The user's own API key for [provider], or null.
  Future<String?> getApiKey(AiProvider provider);
  Future<void> saveApiKey(AiProvider provider, String key);
  Future<void> deleteApiKey(AiProvider provider);

  /// Whether the user agreed that their data is sent to the AI service.
  Future<bool> getConsent();
  Future<void> saveConsent(bool consent);
}

/// One request to an AI service. Every method may throw a `Failure`.
abstract class AiChatClient {
  /// Sends the conversation and returns the model's next reply, which may
  /// ask for tools.
  Future<AssistantEntry> complete({
    required AiProvider provider,
    required String apiKey,
    required String model,
    required String system,
    required List<ChatEntry> history,
    required List<ToolSpec> tools,
  });
}

/// A read-only snapshot of the user's data for the assistant's tools.
abstract class FinanceSnapshotSource {
  Future<FinanceSnapshot> load();
}
