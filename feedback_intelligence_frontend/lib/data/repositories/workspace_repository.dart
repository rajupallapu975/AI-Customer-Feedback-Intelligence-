import '../../core/constants/api_config.dart';
import '../models/dataset_models.dart';
import '../models/workspace_models.dart';
import 'api_client.dart';

/// Repository for multi-workspace management, Business Knowledge Playbook, Clusters & ML Lab.
class ApiWorkspaceRepository {
  const ApiWorkspaceRepository(this._client);

  final ApiClient _client;

  Future<List<SellerWorkspace>> listWorkspaces() async {
    try {
      final json = await _client.getJson(ApiConfig.workspacesEndpoint);
      final raw = json['workspaces'] as List<dynamic>? ?? const [];
      if (raw.isEmpty) {
        return const [
          SellerWorkspace(
            id: 'ws-default',
            name: 'Default Workspace',
            slug: 'default-workspace',
            defaultDomain: 'General',
            defaultSubdomain: 'Customer Feedback',
          ),
        ];
      }
      return raw
          .map((e) => SellerWorkspace.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [
        SellerWorkspace(
          id: 'ws-default',
          name: 'Default Workspace',
          slug: 'default-workspace',
          defaultDomain: 'General',
          defaultSubdomain: 'Customer Feedback',
        ),
      ];
    }
  }

  Future<SellerWorkspace> createWorkspace({
    required String name,
    String defaultDomain = 'General',
    String defaultSubdomain = 'Customer Feedback',
  }) async {
    final json = await _client.postJson(
      ApiConfig.workspacesEndpoint,
      body: {
        'name': name,
        'default_domain': defaultDomain,
        'default_subdomain': defaultSubdomain,
      },
    );
    return SellerWorkspace.fromJson(
      json['workspace'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<SellerWorkspace> renameWorkspace({
    required String workspaceId,
    required String name,
    String? defaultDomain,
    String? defaultSubdomain,
  }) async {
    final json = await _client.patchJson(
      '${ApiConfig.workspacesEndpoint}/$workspaceId',
      body: {
        'name': name,
        'default_domain': ?defaultDomain,
        'default_subdomain': ?defaultSubdomain,
      },
    );
    return SellerWorkspace.fromJson(
      json['workspace'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<void> deleteWorkspace(String workspaceId) async {
    await _client.deleteJson('${ApiConfig.workspacesEndpoint}/$workspaceId');
  }

  Future<List<DatasetInfo>> listDatasets() async {
    try {
      final json = await _client.getJson(ApiConfig.datasetsListEndpoint);
      final raw = json['datasets'] as List<dynamic>? ?? const [];
      return raw
          .map((e) => DatasetInfo.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> activateDataset(String datasetId) async {
    await _client.postJson(
      '${ApiConfig.datasetsListEndpoint}/$datasetId/activate',
      body: const {},
    );
  }

  Future<void> deleteDataset(String datasetId) async {
    await _client.deleteJson('${ApiConfig.datasetsListEndpoint}/$datasetId');
  }

  Future<WorkspaceKnowledgePlaybook> fetchPlaybook() async {
    final json = await _client.getJson(ApiConfig.knowledgeEndpoint);
    return WorkspaceKnowledgePlaybook.fromJson(json);
  }

  Future<WorkspaceKnowledgePlaybook> updatePlaybook(
    WorkspaceKnowledgePlaybook playbook,
  ) async {
    final json = await _client.putJson(
      ApiConfig.knowledgeEndpoint,
      body: playbook.toJson(),
    );
    return WorkspaceKnowledgePlaybook.fromJson(json);
  }

  Future<WorkspaceKnowledgePlaybook> addLearnedRule({
    required String kind,
    required String text,
  }) async {
    final json = await _client.postJson(
      ApiConfig.knowledgeRulesEndpoint,
      body: {'kind': kind, 'text': text},
    );
    return WorkspaceKnowledgePlaybook.fromJson(json);
  }

  Future<Map<String, dynamic>> fetchMlOverview() {
    return _client.getJson(ApiConfig.mlOverviewEndpoint);
  }

  Future<Map<String, dynamic>> fetchClusters() {
    return _client.getJson(ApiConfig.mlClustersEndpoint);
  }

  Future<Map<String, dynamic>> retrainModels({
    List<String>? tasks,
    bool forcePromote = false,
  }) {
    return _client.postJson(
      ApiConfig.mlRetrainEndpoint,
      body: {
        'tasks': ?tasks,
        'force_promote': forcePromote,
        'refresh_predictions': true,
      },
    );
  }

  Future<void> activateModelVersion(String versionId) async {
    await _client.postJson(
      '${ApiConfig.mlModelsEndpoint}/$versionId/activate',
      body: const {},
    );
  }

  Future<List<Map<String, dynamic>>> sampleGoldCandidates({int size = 25}) async {
    final json = await _client.getJson(
      ApiConfig.mlAnnotationsSampleEndpoint,
      queryParams: {'size': '$size'},
    );
    return (json['items'] as List<dynamic>? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<int> saveAnnotations(List<Map<String, dynamic>> annotations) async {
    final json = await _client.postJson(
      ApiConfig.mlAnnotationsEndpoint,
      body: {'annotations': annotations},
    );
    return (json['saved_count'] as num?)?.toInt() ?? 0;
  }
}
