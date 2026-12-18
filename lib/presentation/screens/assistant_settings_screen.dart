import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/assistant/ai_provider.dart';
import '../bloc/assistant/assistant_bloc.dart';
import '../icons.dart';

/// AI service, model and API key, reached from the chat's settings button.
class AssistantSettingsScreen extends StatelessWidget {
  const AssistantSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MinimalScaffold(
      topBar: const MinimalAppBar(title: 'AI settings'),
      body: AssistantSetup(onSaved: () => context.pop()),
    );
  }
}

/// The setup form: which AI service, which model, the user's own key, and
/// agreement that their data is sent to that service.
class AssistantSetup extends HookWidget {
  const AssistantSetup({super.key, this.onSaved});

  /// Called after saving; the chat screen leaves it null and simply shows
  /// the chat once set up.
  final VoidCallback? onSaved;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AssistantBloc>().state;
    final bloc = context.read<AssistantBloc>();
    final t = context.minimalTheme;
    final model = useTextEditingController(text: s.model);
    final key = useTextEditingController();
    final agreed = useState(s.consent);
    final keyError = useState<String?>(null);

    // Switching service shows that service's saved model.
    useEffect(() {
      model.text = s.model;
      key.clear();
      keyError.value = null;
      return null;
    }, [s.provider, s.model]);
    useEffect(() {
      agreed.value = s.consent;
      return null;
    }, [s.consent]);

    void save() {
      final typedKey = key.text.trim();
      if (typedKey.isEmpty && !s.hasKey) {
        keyError.value = 'Paste your ${s.provider.label} API key.';
        return;
      }
      if (!agreed.value) return;
      if (model.text.trim().isNotEmpty && model.text.trim() != s.model) {
        bloc.add(AssistantModelChanged(model.text));
      }
      if (typedKey.isNotEmpty) bloc.add(AssistantKeySaved(typedKey));
      if (!s.consent) bloc.add(const AssistantConsentGiven());
      key.clear();
      onSaved?.call();
    }

    final muted = t.text.bodySmall.copyWith(color: t.colors.mutedForeground);

    return MinimalForm(
      child: Padding(
        padding: MinimalInsets.horizontal16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Chat with an AI about your spending, budgets, loans and '
              'stocks. It needs an API key from the AI service, which bills '
              'you directly for what you use; a chat subscription such as '
              'Claude Pro or ChatGPT Plus does not include API use. Halia '
              'never sees your key.',
              style: muted,
            ),
            const MinimalGap(MinimalSpacing.s16),
            MinimalFormSection(
              title: 'AI service',
              children: [
                MinimalSelect<AiProvider>(
                  label: 'Service',
                  value: s.provider,
                  icon: LucideIcons.sparkles,
                  options: [
                    for (final p in AiProvider.values)
                      MinimalSelectOption(p, p.label),
                  ],
                  onChanged: (p) => bloc.add(AssistantProviderSelected(p)),
                ),
                MinimalTextField(
                  label: 'Model',
                  controller: model,
                  mono: true,
                  autocorrect: false,
                  helper: 'Tap one below or type any model your account has.',
                ),
              ],
            ),
            const MinimalGap(MinimalSpacing.s8),
            Wrap(
              spacing: MinimalSpacing.s8,
              runSpacing: MinimalSpacing.s4,
              children: [
                for (final m in s.provider.suggestedModels)
                  ListenableBuilder(
                    listenable: model,
                    builder: (_, _) => MinimalChip(
                      m,
                      selected: model.text.trim() == m,
                      onPressed: () => model.text = m,
                    ),
                  ),
              ],
            ),
            const MinimalGap(MinimalSpacing.s16),
            MinimalFormSection(
              title: 'API key',
              footer:
                  'Stored only on this device, in the system keychain. It is '
                  'never put in your Halia data or its backups.',
              children: [
                if (s.hasKey)
                  MinimalListTile(
                    title: 'A key is saved on this device',
                    subtitle: 'Paste a new one below to replace it.',
                    icon: LucideIcons.keyRound,
                    trailing: MinimalButton(
                      'Remove',
                      variant: MinimalButtonVariant.ghost,
                      onPressed: () => bloc.add(const AssistantKeyRemoved()),
                    ),
                  ),
                MinimalTextField(
                  label: s.hasKey ? 'New API key' : 'API key',
                  hint: s.provider.keyHint,
                  controller: key,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  mono: true,
                  error: keyError.value,
                  onChanged: (_) => keyError.value = null,
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: MinimalLink(
                    'Get a ${s.provider.label} key',
                    external: true,
                    onPressed: () => launchUrl(Uri.parse(s.provider.keyUrl)),
                  ),
                ),
              ],
            ),
            const MinimalGap(MinimalSpacing.s16),
            MinimalFormSection(
              title: 'Your data',
              children: [
                Text(
                  'To answer, the AI looks up figures from your records '
                  '(amounts, dates, categories, account names and notes) and '
                  'they are sent to ${s.provider.label} with your questions, '
                  "under that service's own privacy terms. It can only read "
                  'your data, never change it. Chats are not saved.',
                  style: muted,
                ),
                Row(
                  children: [
                    MinimalCheckbox(
                      value: agreed.value,
                      label: 'I understand and want to use the AI assistant',
                      onChanged: (v) => agreed.value = v,
                    ),
                    const MinimalGap(MinimalSpacing.s8),
                    Flexible(
                      child: GestureDetector(
                        onTap: () => agreed.value = !agreed.value,
                        child: Text(
                          'I understand and want to use the AI assistant',
                          style: t.text.body,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const MinimalGap(MinimalSpacing.s24),
            MinimalButton(
              s.hasKey && s.consent ? 'Save' : 'Start chatting',
              onPressed: agreed.value ? save : null,
            ),
            const MinimalGap(MinimalSpacing.s24),
          ],
        ),
      ),
    );
  }
}
