import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/auth_api.dart';

/// The backup endpoints (docs/01 §5.3, §8). Interface so tests can use a fake server.
abstract class SyncApi {
  Future<Map<String, dynamic>> sync(String accessToken, Map<String, dynamic> body);
  Future<void> deleteAccount(String accessToken, String password);
}

class HttpSyncApi implements SyncApi {
  HttpSyncApi([Dio? dio]) : _dio = dio ?? newDio();

  final Dio _dio;

  Options _auth(String token) => Options(headers: {'Authorization': 'Bearer $token'});

  @override
  Future<Map<String, dynamic>> sync(String accessToken, Map<String, dynamic> body) =>
      apiCall(() => _dio.post<Map<String, dynamic>>('/sync', data: body, options: _auth(accessToken)));

  @override
  Future<void> deleteAccount(String accessToken, String password) =>
      apiCall(() => _dio.delete<Map<String, dynamic>>('/account', data: {'password': password}, options: _auth(accessToken)));
}

final syncApiProvider = Provider<SyncApi>((ref) => HttpSyncApi());
