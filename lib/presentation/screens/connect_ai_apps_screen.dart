import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../bloc/mcp/mcp_server_cubit.dart';
import '../icons.dart';

/// Turns Halia's own MCP server on or off and shows how to add it to each
/// AI app. Uses the app's subscription; no API key.
class ConnectAiAppsScreen extends StatelessWidget {
  const ConnectAiAppsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<McpServerCubit, McpServerState>(
      listenWhen: (a, b) => b.failure != null && a.failure != b.failure,
      listener: (context, s) =>
          showMinimalSnackBar(context, s.failure!.userMessage),
      builder: (context, s) {
        final t = context.minimalTheme;
        final cubit = context.read<McpServerCubit>();
        final muted = t.text.bodySmall.copyWith(
          color: t.colors.mutedForeground,
        );
        final url = (s.url ?? _defaultUrl).toString();
        return MinimalScaffold(
          topBar: const MinimalAppBar(title: 'Connect AI apps'),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: MinimalInsets.horizontal16,
                child: Text(
                  'Ask Claude, ChatGPT, Codex or Gemini about your money in '
                  'their own app, on the plan you already have. No API key '
                  'is needed. While Halia is open, it lets AI apps on this '
                  'computer read your data (never change it). Figures the AI '
                  'reads are sent to that AI service as part of your chat.',
                  style: muted,
                ),
              ),
              const MinimalGap(MinimalSpacing.s8),
              MinimalListSection(
                children: [
                  MinimalListTile(
                    title: 'Let AI apps read my data',
                    subtitle: !s.enabled
                        ? 'Off'
                        : s.running
                        ? 'On while Halia is open · $url'
                        : 'Not running',
                    icon: LucideIcons.plugZap,
                    trailing: MinimalSwitch(
                      value: s.enabled,
                      label: 'Let AI apps read my data',
                      onChanged: s.loaded ? cubit.setEnabled : null,
                    ),
                  ),
                ],
              ),
              if (s.enabled) ...[
                const MinimalSectionHeader('Set up your AI app'),
                Padding(
                  padding: MinimalInsets.horizontal16,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Copy the setup for your app. It contains your '
                        "Halia token, so don't share it. Restart the AI app "
                        'after adding it, then ask "What did I spend on '
                        'this month?".',
                        style: muted,
                      ),
                      for (final guide in setupGuides(url, s.token)) ...[
                        const MinimalGap(MinimalSpacing.s16),
                        Text(guide.app, style: t.text.label),
                        const MinimalGap(MinimalSpacing.s4),
                        Text(guide.where, style: muted),
                        const MinimalGap(MinimalSpacing.s8),
                        MinimalCodeBlock(guide.code, label: guide.language),
                      ],
                      const MinimalGap(MinimalSpacing.s16),
                      Text(
                        'Claude Desktop without Node.js: use halia-mcp.exe '
                        'from the Halia releases page instead; it reads the '
                        'data file directly and needs no token.',
                        style: muted,
                      ),
                    ],
                  ),
                ),
                const MinimalSectionHeader('Token'),
                MinimalListSection(
                  children: [
                    MinimalListTile(
                      title: 'New token',
                      subtitle:
                          'Apps set up with the old token stop working until '
                          'you copy the new setup.',
                      icon: LucideIcons.refreshCw,
                      onTap: cubit.renewToken,
                    ),
                  ],
                ),
              ],
              const MinimalGap(MinimalSpacing.s24),
            ],
          ),
        );
      },
    );
  }

  static final _defaultUrl = Uri(
    scheme: 'http',
    host: '127.0.0.1',
    port: McpServerCubit.port,
    path: '/mcp',
  );
}

/// How to add Halia to one AI app.
typedef SetupGuide = ({String app, String where, String language, String code});

/// Copy-ready setup for each AI app that can reach a local MCP server.
List<SetupGuide> setupGuides(String url, String token) {
  const pretty = JsonEncoder.withIndent('  ');
  return [
    (
      app: 'Claude Desktop',
      where:
          'Settings > Developer > Edit Config, add this to '
          'claude_desktop_config.json. Needs Node.js (nodejs.org).',
      language: 'json',
      code: pretty.convert({
        'mcpServers': {
          'halia': {
            'command': 'npx',
            'args': [
              '-y',
              'mcp-remote',
              url,
              '--header',
              r'Authorization:${HALIA_AUTH}',
            ],
            'env': {'HALIA_AUTH': 'Bearer $token'},
          },
        },
      }),
    ),
    (
      app: 'ChatGPT desktop and Codex',
      where: r'Add this to %USERPROFILE%\.codex\config.toml.',
      language: 'toml',
      code:
          '[mcp_servers.halia]\n'
          'url = "$url"\n'
          'http_headers = { Authorization = "Bearer $token" }',
    ),
    (
      app: 'Claude Code',
      where: 'Run this in a terminal.',
      language: 'shell',
      code:
          'claude mcp add --transport http halia $url '
          '--header "Authorization: Bearer $token"',
    ),
    (
      app: 'Gemini CLI',
      where: r'Add this to %USERPROFILE%\.gemini\settings.json.',
      language: 'json',
      code: pretty.convert({
        'mcpServers': {
          'halia': {
            'httpUrl': url,
            'headers': {'Authorization': 'Bearer $token'},
          },
        },
      }),
    ),
  ];
}
