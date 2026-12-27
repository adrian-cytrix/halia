import 'dart:io';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minimal_ui/minimal_ui.dart';

import '../../domain/models/backup_summary.dart';
import '../../domain/money/money.dart';
import '../bloc/backup/backup_cubit.dart';
import '../bloc/session/session_cubit.dart';
import '../bloc/settings/settings_bloc.dart';
import '../icons.dart';
import '../router/routes.dart';

const _presetLabels = {
  'standard': 'Standard',
  'graphite': 'Graphite',
  'ember': 'Ember',
  'cobalt': 'Cobalt',
  'lagoon': 'Lagoon',
  'midnight': 'Midnight',
  'olive': 'Olive',
  'sunset': 'Sunset',
};

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SettingsBloc>().state;
    final bloc = context.read<SettingsBloc>();
    // PHP first, then the rest.
    final currencies = [
      'PHP',
      ...Currency.values.keys.where((c) => c != 'PHP'),
    ];

    return MinimalScaffold(
      topBar: const MinimalAppBar(title: 'Settings'),
      body: MinimalForm(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Same side inset as the list sections below.
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: MinimalSpacing.s16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MinimalFormSection(
                    title: 'Money',
                    footer:
                        'Used for new accounts and budgets, and for totals. '
                        'Existing records keep their own currency.',
                    children: [
                      MinimalSelect<String>(
                        label: 'Default currency',
                        value: state.currency,
                        icon: LucideIcons.coins,
                        options: [
                          for (final c in currencies) MinimalSelectOption(c, c),
                        ],
                        onChanged: (v) => bloc.add(UpdateCurrency(v)),
                      ),
                    ],
                  ),
                  const MinimalGap(MinimalSpacing.s16),
                  MinimalFormSection(
                    title: 'Appearance',
                    children: [
                      MinimalSelect<String>(
                        label: 'Theme',
                        value: state.themePreset,
                        icon: LucideIcons.palette,
                        options: [
                          for (final MapEntry(:key, :value)
                              in _presetLabels.entries)
                            MinimalSelectOption(key, value),
                        ],
                        onChanged: (v) => bloc.add(UpdateThemePreset(v)),
                      ),
                      MinimalSegmentedButton<String>(
                        label: 'Mode',
                        value: state.themeMode,
                        expand: true,
                        segments: const [
                          MinimalButtonSegment(
                            'system',
                            'System',
                            icon: LucideIcons.monitor,
                          ),
                          MinimalButtonSegment(
                            'light',
                            'Light',
                            icon: LucideIcons.sun,
                          ),
                          MinimalButtonSegment(
                            'dark',
                            'Dark',
                            icon: LucideIcons.moon,
                          ),
                        ],
                        onChanged: (v) => bloc.add(UpdateThemeMode(v)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const MinimalGap(MinimalSpacing.s8),
            const MinimalSectionHeader('Categories'),
            MinimalListSection(
              children: [
                MinimalListTile(
                  title: 'Expense categories',
                  subtitle: 'Add, rename, recolour or hide',
                  icon: LucideIcons.tags,
                  chevron: true,
                  onTap: () => context.pushNamed(Routes.expenseCategories.name),
                ),
                MinimalListTile(
                  title: 'Income categories',
                  subtitle: 'Add, rename, recolour or hide',
                  icon: LucideIcons.tags,
                  chevron: true,
                  onTap: () => context.pushNamed(Routes.incomeCategories.name),
                ),
              ],
            ),
            const MinimalSectionHeader('AI assistant'),
            MinimalListSection(
              children: [
                MinimalListTile(
                  title: 'Ask AI',
                  subtitle:
                      'Chat about your money with Claude, ChatGPT or Gemini',
                  icon: LucideIcons.sparkles,
                  chevron: true,
                  onTap: () => context.pushNamed(Routes.assistant.name),
                ),
                // It serves desktop AI apps on the same computer.
                if (!Platform.isAndroid && !Platform.isIOS)
                  MinimalListTile(
                    title: 'Connect AI apps',
                    subtitle: 'Use Claude, ChatGPT or Gemini on your plan, no API key',
                    icon: LucideIcons.plugZap,
                    chevron: true,
                    onTap: () => context.pushNamed(Routes.connectAiApps.name),
                  ),
                MinimalListTile(
                  title: 'AI settings',
                  subtitle: 'Service, model and your API key',
                  icon: LucideIcons.keyRound,
                  chevron: true,
                  onTap: () => context.pushNamed(Routes.assistantSettings.name),
                ),
              ],
            ),
            const MinimalSectionHeader('Data'),
            const _BackupSection(),
            const MinimalGap(MinimalSpacing.s16),
            MinimalListSection(
              children: [
                MinimalListTile(
                  title: 'Delete my data on this device',
                  subtitle: 'There is no cloud copy.',
                  icon: LucideIcons.trash2,
                  destructive: true,
                  onTap: () => _confirmDeleteData(context),
                ),
              ],
            ),
            const MinimalGap(MinimalSpacing.s24),
            const _AppBadge(),
            const MinimalGap(MinimalSpacing.s24),
          ],
        ),
      ),
    );
  }
}

/// "Back up my data" and "Restore a backup": how data moves to a new phone
/// or computer, since there is no cloud copy.
class _BackupSection extends StatelessWidget {
  const _BackupSection();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<BackupCubit, BackupState>(
      listener: (context, state) {
        switch (state) {
          case BackupSaved():
            showMinimalSnackBar(context, 'Backup saved.');
          case BackupFailed(:final failure):
            showMinimalSnackBar(context, failure.userMessage);
          case BackupOpened(:final summary):
            _confirmRestore(context, summary);
          case BackupIdle() || BackupBusy():
            break;
        }
      },
      builder: (context, state) {
        final cubit = context.read<BackupCubit>();
        final enabled = state is! BackupBusy;
        return MinimalListSection(
          children: [
            MinimalListTile(
              title: 'Back up my data',
              subtitle:
                  'Records, receipts and payslips in one file. Not encrypted, '
                  'so keep it somewhere private.',
              icon: LucideIcons.download,
              enabled: enabled,
              onTap: cubit.save,
            ),
            MinimalListTile(
              title: 'Restore a backup',
              subtitle: 'Bring your data here from another device',
              icon: LucideIcons.upload,
              enabled: enabled,
              onTap: cubit.open,
            ),
          ],
        );
      },
    );
  }
}

/// Asks before the backup replaces what is on this device.
Future<void> _confirmRestore(BuildContext context, BackupSummary backup) async {
  final session = context.read<SessionCubit>();
  final cubit = context.read<BackupCubit>();
  final made = DateFormat('d MMM yyyy, h:mm a').format(backup.createdAt);
  final files = switch (backup.attachmentCount) {
    0 => 'no receipts or payslips',
    1 => '1 receipt or payslip',
    final n => '$n receipts and payslips',
  };
  final ok = await showMinimalDialog<bool>(
    context,
    builder: (_) => MinimalDialog(
      title: 'Replace the data on this device?',
      message:
          'The backup is from $made, with $files. It replaces everything in '
          'Halia on this device, including anything added here since. This '
          'cannot be undone. API keys are not in backups.',
      confirmLabel: 'Replace',
      cancelLabel: 'Cancel',
      destructive: true,
    ),
  );
  if (ok ?? false) {
    await session.restoreBackup();
  } else {
    await cubit.discard();
  }
}

/// Asks before wiping the on-device database; there is no cloud copy.
Future<void> _confirmDeleteData(BuildContext context) async {
  final session = context.read<SessionCubit>();
  final ok = await showMinimalDialog<bool>(
    context,
    builder: (_) => const MinimalDialog(
      title: 'Delete all data?',
      message:
          'This removes every account, expense, income, budget and trade from '
          'this device. There is no cloud copy, so it cannot be undone.',
      confirmLabel: 'Delete',
      cancelLabel: 'Cancel',
      destructive: true,
    ),
  );
  if (ok ?? false) await session.deleteLocalData();
}

/// The app's logo and name, at the foot of Settings.
class _AppBadge extends StatelessWidget {
  const _AppBadge();

  @override
  Widget build(BuildContext context) {
    final t = context.minimalTheme;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.asset(
            'assets/brand/halia_logo_256.png',
            width: 72,
            height: 72,
            semanticLabel: 'Halia logo',
          ),
        ),
        const MinimalGap(MinimalSpacing.s8),
        Text('Halia', style: t.text.body),
        Text(
          'Your money, on this device',
          style: t.text.caption.copyWith(color: t.colors.mutedForeground),
        ),
      ],
    );
  }
}
