import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.email,
    required this.fullName,
    required this.organization,
    required this.department,
    required this.role,
    required this.phone,
    required this.designation,
  });

  final int id;
  final String username;
  final String email;
  final String fullName;
  final String? organization;
  final String? department;
  final String? role;
  final String phone;
  final String designation;

  String get displayName => fullName.trim().isEmpty ? username : fullName;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: _asInt(json['id']),
      username: _asString(json['username']),
      email: _asString(json['email']),
      fullName: _asString(json['full_name']),
      organization: _asNullableString(json['organization']),
      department: _asNullableString(json['department']),
      role: _asNullableString(json['role']),
      phone: _asString(json['phone']),
      designation: _asString(json['designation']),
    );
  }

  static int _asInt(Object? value) => value is int ? value : 0;

  static String _asString(Object? value) => value is String ? value : '';

  static String? _asNullableString(Object? value) {
    return value is String && value.trim().isNotEmpty ? value : null;
  }
}

class AuthSession {
  const AuthSession({required this.token, required this.profile});

  final String token;
  final UserProfile profile;
}

class AuthRepository {
  AuthRepository({required this.apiClient, required this.storage});

  final ApiClient apiClient;
  final TokenStorage storage;

  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    final tokenResponse = await apiClient.issueToken(
      username: username,
      password: password,
    );
    final token = tokenResponse['token'];

    if (token is! String || token.isEmpty) {
      throw const ApiException(
        statusCode: 500,
        message: 'The server did not return an API token.',
      );
    }

    final profile = UserProfile.fromJson(await apiClient.fetchProfile(token));
    await storage.writeToken(token);

    return AuthSession(token: token, profile: profile);
  }

  Future<AuthSession?> restoreSession() async {
    final token = await storage.readToken();
    if (token == null || token.isEmpty) return null;

    try {
      final profile = UserProfile.fromJson(await apiClient.fetchProfile(token));
      return AuthSession(token: token, profile: profile);
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await storage.deleteToken();
        return null;
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    final token = await storage.readToken();
    try {
      if (token != null && token.isNotEmpty) {
        await apiClient.revokeToken(token);
      }
    } finally {
      await storage.deleteToken();
    }
  }
}
