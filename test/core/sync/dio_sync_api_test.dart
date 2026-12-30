import 'dart:convert';
import 'dart:typed_data';

import 'package:ahorra_app/core/sync/sync_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.onFetch);

  final Future<ResponseBody> Function(RequestOptions) onFetch;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? _,
    Future<void>? _,
  ) {
    requests.add(options);
    return onFetch(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

DioSyncApi _api(_Adapter adapter) => DioSyncApi(
  Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = adapter,
);

void main() {
  test('a 4xx comes back as a response with its detail', () async {
    final api = _api(
      _Adapter((_) async => _json(409, {'detail': 'Expense was deleted'})),
    );

    final response = await api.put('/expenses/e1', {'amount': '10.00'});

    expect(response.statusCode, 409);
    expect(response.body['detail'], 'Expense was deleted');
  });

  test('a 5xx or no answer is reported as offline', () async {
    final serverError = _api(
      _Adapter((_) async => _json(503, {'detail': 'down'})),
    );
    final noNetwork = _api(
      _Adapter(
        (options) async => throw DioException.connectionError(
          requestOptions: options,
          reason: 'unreachable',
        ),
      ),
    );

    await expectLater(
      serverError.delete('/expenses/e1'),
      throwsA(isA<SyncNetworkException>()),
    );
    await expectLater(
      noNetwork.changesSince(null),
      throwsA(isA<SyncNetworkException>()),
    );
  });

  test(
    'changes are requested with the cursor only when there is one',
    () async {
      final adapter = _Adapter(
        (_) async => _json(200, {'next_cursor': '2026-11-28T12:00:00Z'}),
      );
      final api = _api(adapter);

      await api.changesSince(null);
      await api.changesSince('2026-11-28T12:00:00Z');

      expect(
        adapter.requests[0].uri.toString(),
        'https://api.test/sync/changes',
      );
      expect(
        adapter.requests[1].queryParameters['since'],
        '2026-11-28T12:00:00Z',
      );
    },
  );

  test('post sends POST with JSON body and returns SyncResponse', () async {
    final adapter = _Adapter(
      (_) async => _json(200, {'id': 'item-1', 'status': 'bought'}),
    );
    final api = _api(adapter);

    final response = await api.post('/shopping/lists/list-1/items/item-1/buy', {
      'price': '1.40',
      'currency': 'usd',
    });

    expect(adapter.requests.single.method, 'POST');
    expect(
      adapter.requests.single.uri.toString(),
      'https://api.test/shopping/lists/list-1/items/item-1/buy',
    );
    expect(adapter.requests.single.data, {'price': '1.40', 'currency': 'usd'});
    expect(response.isSuccess, isTrue);
    expect(response.body['status'], 'bought');
  });

  test('patch sends PATCH with JSON body and returns SyncResponse', () async {
    final adapter = _Adapter(
      (_) async => _json(200, {'id': 'acc-1', 'name': 'Cash USD'}),
    );
    final api = _api(adapter);

    final response = await api.patch('/accounts/acc-1', {'name': 'Cash USD'});

    expect(adapter.requests.single.method, 'PATCH');
    expect(
      adapter.requests.single.uri.toString(),
      'https://api.test/accounts/acc-1',
    );
    expect(adapter.requests.single.data, {'name': 'Cash USD'});
    expect(response.isSuccess, isTrue);
    expect(response.body['name'], 'Cash USD');
  });
}
