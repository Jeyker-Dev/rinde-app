import 'package:dio/dio.dart';

/// HTTP status and decoded JSON body of an API answer.
class SyncResponse {
  const SyncResponse(this.statusCode, this.body);

  final int statusCode;
  final Map<String, dynamic> body;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;
}

/// The request never got an HTTP answer (offline, timeout) or the server
/// failed (5xx). The write stays queued and the whole run stops.
class SyncNetworkException implements Exception {
  const SyncNetworkException([this.message = 'Network unavailable']);

  final String message;

  @override
  String toString() => 'SyncNetworkException: $message';
}

/// Port to `ahorra-api` used by the sync engine.
abstract interface class SyncApi {
  /// `PUT path` with a JSON body. Client errors (4xx) come back as a response;
  /// network failures and 5xx throw [SyncNetworkException].
  Future<SyncResponse> put(String path, Map<String, dynamic> body);

  /// `POST path` with a JSON body, with the same error contract as [put].
  Future<SyncResponse> post(String path, Map<String, dynamic> body);

  /// `PATCH path` with a JSON body, with the same error contract as [put].
  Future<SyncResponse> patch(String path, Map<String, dynamic> body);

  /// `DELETE path`, with the same error contract as [put].
  Future<SyncResponse> delete(String path);

  /// `GET /sync/changes?since=...`; throws [SyncNetworkException] on failure.
  Future<Map<String, dynamic>> changesSince(String? since);
}

/// [SyncApi] over the authenticated [Dio] client.
class DioSyncApi implements SyncApi {
  DioSyncApi(this._dio);

  final Dio _dio;

  @override
  Future<SyncResponse> put(String path, Map<String, dynamic> body) =>
      _send(() => _dio.put<Object?>(path, data: body));

  @override
  Future<SyncResponse> post(String path, Map<String, dynamic> body) =>
      _send(() => _dio.post<Object?>(path, data: body));

  @override
  Future<SyncResponse> patch(String path, Map<String, dynamic> body) =>
      _send(() => _dio.patch<Object?>(path, data: body));

  @override
  Future<SyncResponse> delete(String path) =>
      _send(() => _dio.delete<Object?>(path));

  @override
  Future<Map<String, dynamic>> changesSince(String? since) async {
    final response = await _send(
      () => _dio.get<Object?>(
        '/sync/changes',
        queryParameters: {'since': ?since},
      ),
    );
    if (!response.isSuccess) {
      throw SyncNetworkException(
        'Unexpected ${response.statusCode} from /sync/changes',
      );
    }
    return response.body;
  }

  Future<SyncResponse> _send(
    Future<Response<Object?>> Function() request,
  ) async {
    try {
      final response = await request();
      return SyncResponse(response.statusCode ?? 200, _asMap(response.data));
    } on DioException catch (error) {
      final response = error.response;
      final status = response?.statusCode;
      if (response == null || status == null || status >= 500) {
        throw SyncNetworkException(error.message ?? error.type.name);
      }
      return SyncResponse(status, _asMap(response.data));
    }
  }

  static Map<String, dynamic> _asMap(Object? data) =>
      data is Map<String, dynamic> ? data : const {};
}
