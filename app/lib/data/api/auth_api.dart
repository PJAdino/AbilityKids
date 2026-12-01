import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';

/// An API failure with the server's error code (docs/01 §5.3), or `network`
/// when the server couldn't be reached at all.
class ApiException implements Exception {
  const ApiException(this.code, [this.message = '', this.status]);

  final String code;
  final String message;

  /// HTTP status, when the server answered.
  final int? status;

  bool get unauthorized => status == 401;

  /// Plain words for a parent. Never shows technical detail.
  String get friendly => switch (code) {
        'network' => "Can't reach AbilityKids. Check the internet connection and try again.",
        'email_taken' => 'That email already has an account. Log in instead.',
        'invalid_credentials' => "That email and password don't match.",
        'email_not_verified' => 'Please confirm your email first.',
        'invalid_code' => "That code isn't right, or it has expired. Check the email or send a new code.",
        'too_many_attempts' || 'rate_limited' => 'Too many tries. Please wait a few minutes.',
        'consent_required' => 'Please read and accept the privacy notice.',
        'needs_login' => 'Please log in again to back up progress.',
        'validation_error' => 'Please check the details and try again.',
        _ => 'Something went wrong. Please try again.',
      };

  @override
  String toString() => 'ApiException($code)';
}

class Tokens {
  const Tokens({required this.access, required this.refresh, required this.parentId, required this.email});

  final String access;
  final String refresh;
  final String parentId;
  final String email;
}

/// The account endpoints. Interface so tests can use a fake.
abstract class AuthApi {
  Future<void> register({required String email, required String password});
  Future<void> verifyEmail({required String email, required String code});
  Future<void> resendCode({required String email});
  Future<Tokens> login({required String email, required String password, required String deviceId});
  Future<void> logout({required String accessToken, required String refreshToken});

  /// Swaps a refresh token for new tokens (the old one stops working).
  Future<Tokens> refresh({required String refreshToken});
}

class HttpAuthApi implements AuthApi {
  HttpAuthApi([Dio? dio]) : _dio = dio ?? newDio();

  final Dio _dio;

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, {String? bearer}) =>
      apiCall(() => _dio.post<Map<String, dynamic>>(
            path,
            data: body,
            options: Options(headers: bearer == null ? null : {'Authorization': 'Bearer $bearer'}),
          ));

  @override
  Future<void> register({required String email, required String password}) => _post('/auth/register', {
        'email': email,
        'password': password,
        'confirms_adult_and_guardian': true,
        'consent_notice_version': AppConfig.consentNoticeVersion,
      });

  @override
  Future<void> verifyEmail({required String email, required String code}) =>
      _post('/auth/verify-email', {'email': email, 'code': code});

  @override
  Future<void> resendCode({required String email}) => _post('/auth/resend-verification', {'email': email});

  @override
  Future<Tokens> login({required String email, required String password, required String deviceId}) async =>
      _tokens(await _post('/auth/login', {'email': email, 'password': password, 'device_id': deviceId}));

  @override
  Future<Tokens> refresh({required String refreshToken}) async =>
      _tokens(await _post('/auth/refresh', {'refresh_token': refreshToken}));

  static Tokens _tokens(Map<String, dynamic> j) {
    final parent = j['parent'] as Map<String, dynamic>;
    return Tokens(
      access: j['access_token'] as String,
      refresh: j['refresh_token'] as String,
      parentId: parent['id'] as String,
      email: parent['email'] as String,
    );
  }

  @override
  Future<void> logout({required String accessToken, required String refreshToken}) =>
      _post('/auth/logout', {'refresh_token': refreshToken}, bearer: accessToken);
}

/// Runs a request and turns failures into [ApiException]s with the server's code.
Future<Map<String, dynamic>> apiCall(Future<Response<Map<String, dynamic>>> Function() request) async {
  try {
    final res = await request();
    return res.data ?? const {};
  } on DioException catch (e) {
    final data = e.response?.data;
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      throw ApiException('${err['code']}', '${err['message'] ?? ''}', e.response?.statusCode);
    }
    if (e.response == null) throw const ApiException('network');
    throw ApiException('http_${e.response!.statusCode}', '', e.response!.statusCode);
  }
}

Dio newDio() => Dio(BaseOptions(
      baseUrl: '${AppConfig.apiBaseUrl}/api/v1',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      contentType: 'application/json',
    ));

final authApiProvider = Provider<AuthApi>((ref) => HttpAuthApi());
