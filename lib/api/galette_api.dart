import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'member.dart';

enum ApiError {
  network,
  unauthorized,
  forbidden,
  unavailable,
  throttled,
  server,
}

class ApiException implements Exception {
  const ApiException(this.error);

  final ApiError error;

  @override
  String toString() => 'ApiException: ${error.name}';
}

/// Address of an instance and the personal access token to use on it.
class Credentials {
  const Credentials({required this.baseUrl, required this.token});

  /// Root of the instance, without any trailing slash.
  final Uri baseUrl;
  final String token;
}

/// Get the root of an instance from what the user typed or pasted.
///
/// The token is sent with every request: plain http is refused, unless
/// [allowHttp] is set, for development. Returns null for unusable addresses.
Uri? parseInstanceUrl(String input, {bool allowHttp = false}) {
  var text = input.trim();
  if (text.isEmpty) {
    return null;
  }
  if (!text.contains('://')) {
    text = 'https://$text';
  }
  final uri = Uri.tryParse(text);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.host.contains(RegExp(r'[\s%]')) ||
      uri.userInfo.isNotEmpty ||
      !(uri.isScheme('https') || (allowHttp && uri.isScheme('http')))) {
    return null;
  }
  final path = uri.path
      .replaceFirst(RegExp(r'/api/v1(/.*)?$'), '')
      .replaceFirst(RegExp(r'/index\.php(/.*)?$'), '')
      .replaceFirst(RegExp(r'/+$'), '');
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  );
}

/// Client of the Galette REST API.
class GaletteApi {
  const GaletteApi(
    this._client,
    this._credentials, {
    this.timeout = const Duration(seconds: 15),
  });

  final http.Client _client;
  final Credentials _credentials;
  final Duration timeout;

  /// The member who owns the token.
  Future<Member> getMe() async {
    final json = await _get('/me');
    try {
      return Member.fromJson(json['data'] as Map<String, dynamic>);
    } on TypeError {
      throw const ApiException(ApiError.unavailable);
    } on FormatException {
      throw const ApiException(ApiError.unavailable);
    }
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final request =
        http.Request('GET', Uri.parse('${_credentials.baseUrl}/api/v1$path'))
          // the token must not be sent anywhere else than the given address
          ..followRedirects = false
          ..headers.addAll({
            'Accept': 'application/json',
            'Authorization': 'Bearer ${_credentials.token}',
          });

    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException(ApiError.network);
    } on http.ClientException {
      throw const ApiException(ApiError.network);
    } on IOException {
      // TLS failures, that http does not wrap
      throw const ApiException(ApiError.network);
    }

    switch (response.statusCode) {
      case 200:
        break;
      case 401:
        throw const ApiException(ApiError.unauthorized);
      case 403:
        throw const ApiException(ApiError.forbidden);
      case 429:
        throw const ApiException(ApiError.throttled);
      case >= 500:
        throw const ApiException(ApiError.server);
      default:
        throw const ApiException(ApiError.unavailable);
    }

    try {
      return jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } on FormatException {
      throw const ApiException(ApiError.unavailable);
    } on TypeError {
      throw const ApiException(ApiError.unavailable);
    }
  }
}
