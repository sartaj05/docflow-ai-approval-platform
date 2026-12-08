class RequestWatcher {
  const RequestWatcher({
    required this.userId,
    required this.name,
    required this.username,
    required this.role,
    required this.since,
  });

  final int userId;
  final String name;
  final String username;
  final String? role;
  final DateTime? since;

  factory RequestWatcher.fromJson(Map<String, dynamic> json) {
    return RequestWatcher(
      userId: _asInt(json['user_id']),
      name: _asString(json['name']),
      username: _asString(json['username']),
      role: _asNullableString(json['role']),
      since: _asDate(json['since']),
    );
  }
}

class WatchState {
  const WatchState({
    required this.requestId,
    required this.watching,
    required this.activeWatcherCount,
  });

  final int requestId;
  final bool watching;
  final int activeWatcherCount;

  factory WatchState.fromJson(Map<String, dynamic> json) {
    return WatchState(
      requestId: _asInt(json['request_id']),
      watching: json['watching'] == true,
      activeWatcherCount: _asInt(json['active_watcher_count']),
    );
  }
}

class WatchPreferences {
  const WatchPreferences({required this.values});

  final Map<String, bool> values;

  factory WatchPreferences.fromJson(Map<String, dynamic> json) {
    return WatchPreferences(
      values: {
        for (final entry in json.entries)
          if (entry.value is bool) entry.key: entry.value as bool,
      },
    );
  }

  bool get(String key) => values[key] ?? false;
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

String _asString(Object? value) => value is String ? value : '';

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

DateTime? _asDate(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
