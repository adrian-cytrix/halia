import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../bloc/assistant/assistant_bloc.dart';
import '../icons.dart';
import '../router/routes.dart';
import '../widgets/assistant_markdown.dart';
import 'assistant_settings_screen.dart';

/// Questions to start with, shown in an empty chat.
const assistantSuggestions = [
  'How much did I spend this month, and on what?',
  'Where could I cut back?',
  'How is my cash flow over the last few months?',
  'How long until my loans are paid off?',
];

/// Chat with an AI that reads the user's data through read-only tools.
class AssistantScreen extends StatelessWidget {
  const AssistantScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AssistantBloc, AssistantState>(
      listenWhen: (a, b) => b.failure != null && a.failure != b.failure,
      listener: (context, s) =>
          showMinimalSnackBar(context, s.failure!.userMessage),
      builder: (context, s) {
        final ready = s.loaded && s.hasKey && s.consent;
        return MinimalScaffold(
          scroll: !ready,
          topBar: MinimalAppBar(
            title: 'Ask AI',
            subtitle: s.loaded && s.hasKey
                ? '${s.provider.label} · ${s.model}'
                : null,
            actions: [
              if (ready && s.entries.isNotEmpty)
                MinimalIconButton(
                  LucideIcons.messageSquarePlus,
                  label: 'New chat',
                  onPressed: s.busy
                      ? null
                      : () => context.read<AssistantBloc>().add(
                          const AssistantChatCleared(),
                        ),
                ),
              if (ready)
                MinimalIconButton(
                  LucideIcons.settings2,
                  label: 'AI settings',
                  onPressed: () =>
                      context.pushNamed(Routes.assistantSettings.name),
                ),
            ],
          ),
          body: !s.loaded
              ? const MinimalLoadingState()
              : ready
              ? _Chat(state: s)
              : const AssistantSetup(),
        );
      },
    );
  }
}

class _Chat extends HookWidget {
  const _Chat({required this.state});

  final AssistantState state;

  @override
  Widget build(BuildContext context) {
    final draft = useTextEditingController();
    final scroll = useScrollController();
    final bloc = context.read<AssistantBloc>();
    final messages = state.messages;

    // A failed send gives the question back to edit or resend.
    useEffect(() {
      if (state.draft != null) draft.text = state.draft!;
      return null;
    }, [state.draft]);

    // Keep the newest message in view.
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) {
          scroll.animateTo(
            scroll.position.maxScrollExtent,
            duration: MinimalMotion.base,
            curve: MinimalMotion.out,
          );
        }
      });
      return null;
    }, [messages.length, state.busy]);

    void send(String text) => bloc.add(AssistantMessageSent(text));

    return Column(
      children: [
        Expanded(
          child: messages.isEmpty && !state.busy
              ? _Suggestions(onPick: send)
              : ListView(
                  controller: scroll,
                  padding: MinimalInsets.all16,
                  children: [
                    for (final m in messages)
                      m.fromUser
                          ? _UserBubble(text: m.text)
                          : _AssistantReply(text: m.text),
                    if (state.busy)
                      _Working(text: state.activity ?? 'Thinking…'),
                  ],
                ),
        ),
        Padding(
          padding: MinimalInsets.all16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MinimalComposer(
                controller: draft,
                hint: 'Ask about your money',
                busy: state.busy,
                enabled: !state.busy,
                autofocus: true,
                onSend: send,
              ),
              const MinimalGap(MinimalSpacing.s8),
              Text(
                'Your question and the figures it needs are sent to '
                '${state.provider.label}. Answers can be wrong; check '
                'them against your records.',
                style: context.minimalTheme.text.caption.copyWith(
                  color: context.minimalTheme.colors.mutedForeground,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: MinimalInsets.all16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const MinimalEmptyState(
            icon: LucideIcons.sparkles,
            title: 'Ask about your money',
            body:
                'The assistant looks up your accounts, spending, budgets, '
                'loans, stocks and assets to answer. It can only read; '
                'changes are made in Halia.',
          ),
          MinimalListSection(
            children: [
              for (final q in assistantSuggestions)
                MinimalListTile(
                  title: q,
                  icon: LucideIcons.messageCircle,
                  onTap: () => onPick(q),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: MinimalSpacing.s16,
        left: MinimalSpacing.s48,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: MinimalCard(
          flat: true,
          child: SelectableText(text, style: context.minimalTheme.text.body),
        ),
      ),
    );
  }
}

class _AssistantReply extends StatelessWidget {
  const _AssistantReply({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MinimalSpacing.s24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MinimalIcon(
            LucideIcons.sparkles,
            size: MinimalIconSize.i16,
            color: context.minimalTheme.colors.primary,
          ),
          const MinimalGap(MinimalSpacing.s12),
          Expanded(child: AssistantMarkdown(text)),
        ],
      ),
    );
  }
}

class _Working extends StatelessWidget {
  const _Working({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Row(
      children: [
        const MinimalCircularProgressIndicator(),
        const MinimalGap(MinimalSpacing.s12),
        Text(
          text,
          style: t.text.bodySmall.copyWith(color: t.colors.mutedForeground),
        ),
      ],
    );
  }
}
