import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/dataset_models.dart';
import '../data/models/workspace_models.dart';
import 'chat_providers.dart';
import 'dashboard_providers.dart';
import 'dataset_providers.dart';
import 'feedback_providers.dart';
import 'reports_providers.dart';
import 'repository_providers.dart';
import 'theme_and_shell_providers.dart';

class ActiveWorkspaceIdNotifier extends Notifier<String> {
  @override
  String build() => 'ws-default';

  void setWorkspace(String workspaceId) {
    if (workspaceId.trim().isNotEmpty && state != workspaceId) {
      state = workspaceId;
    }
  }
}

final activeWorkspaceIdProvider =
    NotifierProvider<ActiveWorkspaceIdNotifier, String>(
  ActiveWorkspaceIdNotifier.new,
);

class WorkspacesNotifier extends AsyncNotifier<List<SellerWorkspace>> {
  @override
  Future<List<SellerWorkspace>> build() {
    return ref.read(workspaceRepositoryProvider).listWorkspaces();
  }

  Future<void> refresh() async {
    state = AsyncValue.data(
      await ref.read(workspaceRepositoryProvider).listWorkspaces(),
    );
  }

  Future<void> switchWorkspace(String workspaceId) async {
    ref.read(activeWorkspaceIdProvider.notifier).setWorkspace(workspaceId);
    _invalidateAllWorkspaceProviders();
    await refresh();
  }

  Future<SellerWorkspace> createWorkspace({
    required String name,
    String domain = 'General',
    String subdomain = 'Customer Feedback',
  }) async {
    final created = await ref.read(workspaceRepositoryProvider).createWorkspace(
          name: name,
          defaultDomain: domain,
          defaultSubdomain: subdomain,
        );
    ref.read(activeWorkspaceIdProvider.notifier).setWorkspace(created.id);
    _invalidateAllWorkspaceProviders();
    await refresh();
    return created;
  }

  Future<void> renameActiveWorkspace(String newName) async {
    final activeId = ref.read(activeWorkspaceIdProvider);
    await ref.read(workspaceRepositoryProvider).renameWorkspace(
          workspaceId: activeId,
          name: newName,
        );
    await refresh();
  }

  Future<void> deleteWorkspaceById(String workspaceId) async {
    await ref.read(workspaceRepositoryProvider).deleteWorkspace(workspaceId);
    if (ref.read(activeWorkspaceIdProvider) == workspaceId) {
      ref.read(activeWorkspaceIdProvider.notifier).setWorkspace('ws-default');
      _invalidateAllWorkspaceProviders();
    }
    await refresh();
  }

  Future<void> activateDataset(String datasetId) async {
    await ref.read(workspaceRepositoryProvider).activateDataset(datasetId);
    _invalidateAllWorkspaceProviders();
    await refresh();
  }

  void _invalidateAllWorkspaceProviders() {
    ref.invalidate(datasetProvider);
    ref.invalidate(workspaceDatasetsProvider);
    ref.invalidate(feedbackListProvider);
    ref.invalidate(feedbackExplorerProvider);
    ref.invalidate(dashboardOverviewProvider);
    ref.invalidate(aspectAnalyticsProvider);
    ref.invalidate(recommendationsProvider);
    ref.invalidate(reportsListProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(assistantChatProvider);
    ref.invalidate(knowledgePlaybookProvider);
    ref.invalidate(mlOverviewProvider);
    ref.invalidate(mlClustersProvider);
    ref.read(feedbackFilterProvider.notifier).clearAll();
  }
}

final workspacesProvider =
    AsyncNotifierProvider<WorkspacesNotifier, List<SellerWorkspace>>(
  WorkspacesNotifier.new,
);

final workspaceDatasetsProvider = FutureProvider<List<DatasetInfo>>((ref) async {
  ref.watch(activeWorkspaceIdProvider);
  return ref.read(workspaceRepositoryProvider).listDatasets();
});

final knowledgePlaybookProvider =
    FutureProvider<WorkspaceKnowledgePlaybook>((ref) async {
  ref.watch(activeWorkspaceIdProvider);
  return ref.read(workspaceRepositoryProvider).fetchPlaybook();
});

final mlOverviewProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.watch(activeWorkspaceIdProvider);
  return ref.read(workspaceRepositoryProvider).fetchMlOverview();
});

final mlClustersProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.watch(activeWorkspaceIdProvider);
  return ref.read(workspaceRepositoryProvider).fetchClusters();
});
