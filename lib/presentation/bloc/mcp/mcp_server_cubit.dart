import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../domain/failures.dart';
import '../../../domain/repositories/assistant_repository.dart';

/// "Connect AI apps": Halia's own MCP server for Claude Desktop, ChatGPT,
/// Codex or Gemini on this computer. Off by default; when on, it runs for
/// as long as Halia is open.
@Scope('session')
@injectable
class McpServerCubit extends Cubit<McpServerState> {
  McpServerCubit(this._settings, this._host) : super(const McpServerState());

  final AssistantSettingsRepository _settings;
  final LocalMcpHost _host;

  /// Fixed so the AI apps' saved setup keeps working.
  static const port = 47811;

  /// Loads the setting and starts the server if it is on.
  Future<void> load() async {
    try {
      final enabled = await _settings.getMcpEnabled();
      final token = await _settings.getMcpToken();
      emit(McpServerState(loaded: true, enabled: enabled, token: token));
      if (enabled) await _start();
    } catch (e) {
      emit(state.copyWith(loaded: true, failure: toFailure(e)));
    }
  }

  Future<void> setEnabled(bool enabled) async {
    try {
      await _settings.saveMcpEnabled(enabled);
      if (enabled) {
        emit(state.copyWith(enabled: true));
        await _start();
      } else {
        await _host.stop();
        emit(state.copyWith(enabled: false, clearUrl: true));
      }
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  /// New token; apps set up with the old one must be updated.
  Future<void> renewToken() async {
    try {
      final token = await _settings.renewMcpToken();
      emit(state.copyWith(token: token));
      if (state.enabled) await _start();
    } catch (e) {
      emit(state.copyWith(failure: toFailure(e)));
    }
  }

  Future<void> _start() async {
    try {
      final url = await _host.start(port: port, token: state.token);
      emit(state.copyWith(url: url));
    } catch (e) {
      emit(state.copyWith(clearUrl: true, failure: toFailure(e)));
    }
  }

  @override
  Future<void> close() async {
    await _host.stop();
    return super.close();
  }
}

class McpServerState extends Equatable {
  const McpServerState({
    this.loaded = false,
    this.enabled = false,
    this.token = '',
    this.url,
    this.failure,
  });

  final bool loaded;
  final bool enabled;
  final String token;

  /// The endpoint while the server runs.
  final Uri? url;
  final Failure? failure;

  bool get running => url != null;

  McpServerState copyWith({
    bool? loaded,
    bool? enabled,
    String? token,
    Uri? url,
    bool clearUrl = false,
    Failure? failure,
  }) => McpServerState(
    loaded: loaded ?? this.loaded,
    enabled: enabled ?? this.enabled,
    token: token ?? this.token,
    url: clearUrl ? null : url ?? this.url,
    failure: failure,
  );

  @override
  List<Object?> get props => [loaded, enabled, token, url, failure];
}
