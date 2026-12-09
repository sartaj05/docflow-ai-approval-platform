class DeepLinkTarget {
  const DeepLinkTarget.request({
    required this.requestId,
    this.openDocuments = false,
  });

  final int requestId;
  final bool openDocuments;

  static DeepLinkTarget? parse(Uri uri) {
    final routedUri = uri.fragment.startsWith('/')
        ? Uri.tryParse(uri.fragment)
        : uri;
    final segments = (routedUri?.pathSegments ?? uri.pathSegments)
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (segments.length >= 2 && segments.first == 'requests') {
      final requestId = int.tryParse(segments[1]);
      if (requestId == null) return null;
      return DeepLinkTarget.request(
        requestId: requestId,
        openDocuments: segments.length >= 3 && segments[2] == 'documents',
      );
    }
    final queryRequestId = int.tryParse(uri.queryParameters['request'] ?? '');
    if (queryRequestId != null) {
      return DeepLinkTarget.request(requestId: queryRequestId);
    }
    return null;
  }
}
