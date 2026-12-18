import 'package:equatable/equatable.dart';

/// One entry of an assistant conversation, independent of the AI service.
sealed class ChatEntry extends Equatable {
  const ChatEntry();
}

/// What the user typed.
final class UserEntry extends ChatEntry {
  const UserEntry(this.text);

  final String text;

  @override
  List<Object?> get props => [text];
}

/// A reply from the model: text, tool calls, or both.
final class AssistantEntry extends ChatEntry {
  const AssistantEntry({this.text = '', this.toolCalls = const [], this.raw});

  final String text;
  final List<ToolCall> toolCalls;

  /// The service's own message, sent back unchanged on the next request so
  /// that reasoning and signatures survive (each client reads only its own).
  final Object? raw;

  @override
  List<Object?> get props => [text, toolCalls];
}

/// Results of the tools the model asked for, in one entry.
final class ToolResultsEntry extends ChatEntry {
  const ToolResultsEntry(this.results);

  final List<ToolResult> results;

  @override
  List<Object?> get props => [results];
}

class ToolCall extends Equatable {
  const ToolCall({required this.id, required this.name, required this.args});

  final String id;
  final String name;
  final Map<String, Object?> args;

  @override
  List<Object?> get props => [id, name, args];
}

class ToolResult extends Equatable {
  const ToolResult({
    required this.callId,
    required this.name,
    required this.content,
    this.isError = false,
  });

  final String callId;
  final String name;

  /// JSON text, or an error message when [isError].
  final String content;
  final bool isError;

  @override
  List<Object?> get props => [callId, name, content, isError];
}

/// A tool the model may call: name, description and JSON schema of its
/// arguments (kept to the subset every service accepts).
class ToolSpec {
  const ToolSpec({
    required this.name,
    required this.description,
    this.properties = const {},
  });

  final String name;
  final String description;
  final Map<String, Object?> properties;

  Map<String, Object?> get schema => {
    'type': 'object',
    'properties': properties,
  };
}
