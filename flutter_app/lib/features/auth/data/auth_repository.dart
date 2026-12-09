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
  const AuthSession({
    required this.token,
    required this.profile,
    this.refreshToken,
  });

  final String token;
  final UserProfile profile;
  final String? refreshToken;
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

    final refreshToken = tokenResponse['refresh_token'];
    final profile = UserProfile.fromJson(await apiClient.fetchProfile(token));
    await storage.writeToken(token);
    if (refreshToken is String && refreshToken.isNotEmpty) {
      await storage.writeRefreshToken(refreshToken);
    }

    return AuthSession(
      token: token,
      profile: profile,
      refreshToken: refreshToken is String ? refreshToken : null,
    );
  }

  Future<AuthSession?> restoreSession() async {
    final token = await storage.readToken();
    if (token == null || token.isEmpty) return null;

    try {
      final profile = UserProfile.fromJson(await apiClient.fetchProfile(token));
      return AuthSession(
        token: token,
        profile: profile,
        refreshToken: await storage.readRefreshToken(),
      );
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        final refreshToken = await storage.readRefreshToken();
        if (refreshToken != null && refreshToken.isNotEmpty) {
          try {
            final response = await apiClient.refreshAccessToken(refreshToken);
            final refreshedToken = response['token'];
            final rotatedRefreshToken = response['refresh_token'];
            if (refreshedToken is String && refreshedToken.isNotEmpty) {
              await storage.writeToken(refreshedToken);
              if (rotatedRefreshToken is String &&
                  rotatedRefreshToken.isNotEmpty) {
                await storage.writeRefreshToken(rotatedRefreshToken);
              }
              final profile = UserProfile.fromJson(
                await apiClient.fetchProfile(refreshedToken),
              );
              return AuthSession(
                token: refreshedToken,
                profile: profile,
                refreshToken: rotatedRefreshToken is String
                    ? rotatedRefreshToken
                    : refreshToken,
              );
            }
          } on ApiException {
            // Fall through and clear invalid credentials below.
          }
        }
        await storage.deleteToken();
        await storage.deleteRefreshToken();
        return null;
      }
      if (error.statusCode == 403) {
        await storage.deleteToken();
        await storage.deleteRefreshToken();
        return null;
      }
      rethrow;
    }
  }

  Future<void> logout() async {
    final token = await storage.readToken();
    try {
      if (token != null && token.isNotEmpty) {
        await apiClient.logoutAll(token);
      }
    } finally {
      await storage.deleteToken();
      await storage.deleteRefreshToken();
    }
  }
}
