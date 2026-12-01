import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/api_config.dart';
import '../data/models/report_and_settings_models.dart';
import 'repository_providers.dart';

class SettingsNotifier extends Notifier<AppSettingsData> {
  @override
  AppSettingsData build() {
    return AppSettingsData(
      profileName: 'Workspace Analyst',
      profileEmail: 'analyst@workspace.local',
      profileRole: 'Feedback Intelligence Analyst',
      workspaceName: 'Local NLP Workspace',
      workspaceIndustry: 'Customer Experience',
      timezone: 'UTC',
      apiBaseUrl: ApiConfig.defaultBaseUrl,
      criticalSpikeAlerts: true,
      weeklyDigest: true,
      slackAlerts: false,
      spikeThresholdPercent: 15,
      isDarkMode: false,
      compactDensity: false,
      collapseSidebarByDefault: false,
      autoDeduplicateCsv: true,
      retentionDays: 365,
    );
  }

  void updateProfile({
    String? name,
    String? email,
    String? role,
  }) {
    state = state.copyWith(
      profileName: name,
      profileEmail: email,
      profileRole: role,
    );
  }

  void updateWorkspace({
    String? name,
    String? industry,
    String? timezone,
    String? apiBaseUrl,
  }) {
    state = state.copyWith(
      workspaceName: name,
      workspaceIndustry: industry,
      timezone: timezone,
      apiBaseUrl: apiBaseUrl,
    );
  }

  void toggleCriticalSpikeAlerts(bool value) =>
      state = state.copyWith(criticalSpikeAlerts: value);

  void toggleWeeklyDigest(bool value) =>
      state = state.copyWith(weeklyDigest: value);

  void toggleSlackAlerts(bool value) =>
      state = state.copyWith(slackAlerts: value);

  void updateSpikeThreshold(int percent) =>
      state = state.copyWith(spikeThresholdPercent: percent);

  void toggleDarkMode(bool isDark) {
    state = state.copyWith(isDarkMode: isDark);
  }

  void toggleCompactDensity(bool value) =>
      state = state.copyWith(compactDensity: value);

  void toggleCollapseSidebarByDefault(bool value) {
    state = state.copyWith(collapseSidebarByDefault: value);
    ref.read(sidebarCollapsedProvider.notifier).setCollapsed(value);
  }

  void toggleAutoDeduplicateCsv(bool value) =>
      state = state.copyWith(autoDeduplicateCsv: value);

  void updateRetentionDays(int days) =>
      state = state.copyWith(retentionDays: days);
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettingsData>(SettingsNotifier.new);

final themeModeProvider = Provider<ThemeMode>((ref) {
  final isDark = ref.watch(settingsProvider.select((s) => s.isDarkMode));
  return isDark ? ThemeMode.dark : ThemeMode.light;
});

class SidebarCollapsedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  void setCollapsed(bool value) => state = value;
}

final sidebarCollapsedProvider =
    NotifierProvider<SidebarCollapsedNotifier, bool>(
  SidebarCollapsedNotifier.new,
);

class NotificationsNotifier extends AsyncNotifier<List<AppNotificationItem>> {
  @override
  Future<List<AppNotificationItem>> build() async {
    try {
      return await ref.read(analyticsRepositoryProvider).fetchNotifications();
    } catch (_) {
      return const [];
    }
  }

  Future<void> refresh() async {
    state = AsyncValue.data(await build());
  }

  void markAllRead() {
    final current = state.value ?? const [];
    state = AsyncValue.data([
      for (final item in current) item.copyWith(isUnread: false),
    ]);
  }

  void markRead(String id) {
    final current = state.value ?? const [];
    state = AsyncValue.data([
      for (final item in current)
        if (item.id == id) item.copyWith(isUnread: false) else item,
    ]);
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, List<AppNotificationItem>>(
  NotificationsNotifier.new,
);
