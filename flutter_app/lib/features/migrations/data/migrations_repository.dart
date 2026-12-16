import '../../../core/network/api_client.dart';

class MigrationsRepository {
  const MigrationsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<List<DataMigrationJob>> fetchJobs() async {
    final response = await apiClient.fetchDataMigrationJobs(token);
    return response.map(DataMigrationJob.fromJson).toList(growable: false);
  }

  Future<DataMigrationJob> create({
    required String kind,
    required Map<String, dynamic> payload,
    required bool dryRun,
  }) async {
    final response = await apiClient.createDataMigration(
      token: token,
      kind: kind,
      payload: payload,
      dryRun: dryRun,
    );
    return DataMigrationJob.fromJson(response);
  }

  Future<DataMigrationJob> restore(int jobId) async {
    final response = await apiClient.restoreDataMigration(
      token: token,
      jobId: jobId,
    );
    return DataMigrationJob.fromJson(response);
  }
}

class DataMigrationJob {
  const DataMigrationJob({
    required this.id,
    required this.kind,
    required this.status,
    required this.dryRun,
    required this.recordCounts,
    required this.checksum,
    required this.errorMessage,
    required this.artifact,
    required this.createdAt,
    required this.startedAt,
    required this.completedAt,
  });

  final int id;
  final String kind;
  final String status;
  final bool dryRun;
  final Map<String, dynamic> recordCounts;
  final String checksum;
  final String errorMessage;
  final Map<String, dynamic> artifact;
  final DateTime? createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;

  bool get canRestore => kind == 'EXPORT' && status == 'COMPLETED';

  factory DataMigrationJob.fromJson(Map<String, dynamic> json) {
    return DataMigrationJob(
      id: _asInt(json['id']),
      kind: _asString(json['kind']),
      status: _asString(json['status']),
      dryRun: json['dry_run'] == true,
      recordCounts: _asMap(json['record_counts']),
      checksum: _asString(json['checksum']),
      errorMessage: _asString(json['error_message']),
      artifact: _asMap(json['artifact']),
      createdAt: _asDateTime(json['created_at']),
      startedAt: _asDateTime(json['started_at']),
      completedAt: _asDateTime(json['completed_at']),
    );
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;
String _asString(Object? value) => value is String ? value : '';
Map<String, dynamic> _asMap(Object? value) => value is Map<String, dynamic> ? value : const {};
DateTime? _asDateTime(Object? value) => value is String ? DateTime.tryParse(value) : null;
