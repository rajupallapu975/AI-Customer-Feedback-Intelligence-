import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../providers/dataset_providers.dart';
import '../../../providers/theme_and_shell_providers.dart';
import '../../../shared/widgets/saas_card.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _roleController;
  late final TextEditingController _workspaceController;
  late final TextEditingController _industryController;
  late final TextEditingController _apiUrlController;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _nameController = TextEditingController(text: s.profileName);
    _emailController = TextEditingController(text: s.profileEmail);
    _roleController = TextEditingController(text: s.profileRole);
    _workspaceController = TextEditingController(text: s.workspaceName);
    _industryController = TextEditingController(text: s.workspaceIndustry);
    _apiUrlController = TextEditingController(text: s.apiBaseUrl);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _roleController.dispose();
    _workspaceController.dispose();
    _industryController.dispose();
    _apiUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final padding = Responsive.pagePadding(context);

    return SingleChildScrollView(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                title: 'Settings',
                subtitle:
                    'Manage your profile, workspace configuration, notification rules, appearance, and dataset lifecycle.',
              ),
              const SizedBox(height: AppSpacing.lg),
              _SettingsSectionCard(
                icon: LucideIcons.user,
                title: 'Profile Settings',
                subtitle: 'Update your account display name and role.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ResponsiveTwoColumn(
                      first: TextField(
                        controller: _nameController,
                        decoration:
                            const InputDecoration(labelText: 'Full Name'),
                      ),
                      second: TextField(
                        controller: _emailController,
                        decoration:
                            const InputDecoration(labelText: 'Work Email'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _roleController,
                      decoration: const InputDecoration(labelText: 'Role'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: () {
                          ref.read(settingsProvider.notifier).updateProfile(
                                name: _nameController.text.trim(),
                                email: _emailController.text.trim(),
                                role: _roleController.text.trim(),
                              );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Profile settings saved.'),
                            ),
                          );
                        },
                        child: const Text('Save Profile'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _SettingsSectionCard(
                icon: LucideIcons.building2,
                title: 'Workspace Settings',
                subtitle:
                    'Configure organization metadata and future FastAPI backend endpoint.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ResponsiveTwoColumn(
                      first: TextField(
                        controller: _workspaceController,
                        decoration: const InputDecoration(
                          labelText: 'Workspace Name',
                        ),
                      ),
                      second: TextField(
                        controller: _industryController,
                        decoration: const InputDecoration(
                          labelText: 'Industry Segment',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _ResponsiveTwoColumn(
                      first: DropdownButtonFormField<String>(
                        initialValue: settings.timezone,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Timezone'),
                        items: const [
                          DropdownMenuItem(
                            value: 'UTC',
                            child: Text('UTC'),
                          ),
                          DropdownMenuItem(
                            value: 'America/New_York (EST)',
                            child: Text('America/New_York (EST)'),
                          ),
                          DropdownMenuItem(
                            value: 'Europe/London (GMT)',
                            child: Text('Europe/London (GMT)'),
                          ),
                          DropdownMenuItem(
                            value: 'Asia/Kolkata (IST)',
                            child: Text('Asia/Kolkata (IST)'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            ref
                                .read(settingsProvider.notifier)
                                .updateWorkspace(timezone: value);
                          }
                        },
                      ),
                      second: TextField(
                        controller: _apiUrlController,
                        decoration: const InputDecoration(
                          labelText: 'Backend FastAPI Endpoint URL',
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        onPressed: () {
                          ref.read(settingsProvider.notifier).updateWorkspace(
                                name: _workspaceController.text.trim(),
                                industry: _industryController.text.trim(),
                                apiBaseUrl: _apiUrlController.text.trim(),
                              );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Workspace settings updated.'),
                            ),
                          );
                        },
                        child: const Text('Update Workspace'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _SettingsSectionCard(
                icon: LucideIcons.bell,
                title: 'Notification Preferences',
                subtitle:
                    'Control alerts for negative sentiment spikes and scheduled digests.',
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Critical Issue Spike Alerts'),
                      subtitle: Text(
                        'Notify when negative volume spikes above ${settings.spikeThresholdPercent}% in 24h',
                      ),
                      value: settings.criticalSpikeAlerts,
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .toggleCriticalSpikeAlerts(v),
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Weekly Executive Digest'),
                      subtitle: const Text(
                        'Deliver Monday morning summary of top themes and NPS trend',
                      ),
                      value: settings.weeklyDigest,
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .toggleWeeklyDigest(v),
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Slack Channel Alerts'),
                      subtitle: const Text(
                        'Stream critical payment and outage tickets to #cx-intelligence',
                      ),
                      value: settings.slackAlerts,
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .toggleSlackAlerts(v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _SettingsSectionCard(
                icon: LucideIcons.slidersHorizontal,
                title: 'Appearance Settings',
                subtitle:
                    'Customize theme mode, layout density, and desktop navigation behavior.',
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Dark Mode'),
                      subtitle: const Text(
                        'Switch between crisp light canvas and low-glare dark workspace',
                      ),
                      value: settings.isDarkMode,
                      onChanged: (v) =>
                          ref.read(settingsProvider.notifier).toggleDarkMode(v),
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Compact Table Density'),
                      subtitle: const Text(
                        'Show tighter vertical padding in feedback data tables',
                      ),
                      value: settings.compactDensity,
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .toggleCompactDensity(v),
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Collapse Sidebar by Default'),
                      subtitle: const Text(
                        'Keep desktop navigation rail compact to maximize chart width',
                      ),
                      value: settings.collapseSidebarByDefault,
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .toggleCollapseSidebarByDefault(v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _SettingsSectionCard(
                icon: LucideIcons.database,
                title: 'Data Management',
                subtitle:
                    'Manage CSV deduplication, retention policies, and local mock workspace reset.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Auto-deduplicate CSV Uploads'),
                      subtitle: const Text(
                        'Ignore identical feedback text and timestamp entries during import',
                      ),
                      value: settings.autoDeduplicateCsv,
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .toggleAutoDeduplicateCsv(v),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: 240,
                      child: DropdownButtonFormField<int>(
                        initialValue: settings.retentionDays,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Data Retention Window',
                        ),
                        items: const [
                          DropdownMenuItem(value: 90, child: Text('90 days')),
                          DropdownMenuItem(value: 180, child: Text('180 days')),
                          DropdownMenuItem(value: 365, child: Text('1 year')),
                          DropdownMenuItem(value: 730, child: Text('2 years')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            ref
                                .read(settingsProvider.notifier)
                                .updateRetentionDays(v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    const Divider(),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Clear uploaded dataset, SQLite records, and ML/LLM artifacts from the backend',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await ref
                                .read(datasetProvider.notifier)
                                .clearDataset();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Cleared uploaded dataset and backend artifacts.',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(LucideIcons.trash2, size: 15),
                          label: const Text('Clear Dataset'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final theme = Theme.of(context);
    return SaasCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: semantic.primarySoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _ResponsiveTwoColumn extends StatelessWidget {
  const _ResponsiveTwoColumn({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
          return Column(
            children: [
              first,
              const SizedBox(height: AppSpacing.md),
              second,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: AppSpacing.md),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}
