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

  /// Whether Halia serves its MCP endpoint to AI apps while it is open.
  Future<bool> getMcpEnabled();
  Future<void> saveMcpEnabled(bool enabled);

  /// The secret AI apps send to the MCP endpoint; created on first use.
  Future<String> getMcpToken();

  /// Replaces the token, so apps set up with the old one stop working.
  Future<String> renewMcpToken();
}

/// Halia's own MCP server for AI apps on this computer, on 127.0.0.1 only.
/// Every method may throw a `Failure`.
abstract class LocalMcpHost {
  /// Starts serving (restarting if running) and returns the endpoint URL.
  Future<Uri> start({required int port, required String token});
  Future<void> stop();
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
