import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'galette_api.dart';

/// Identifier of this application, the same on every Galette instance.
const oauthClientId = 'galette-mobile';
const oauthRedirectScheme = 'eu.galette';
const oauthRedirectUri = '$oauthRedirectScheme:/oauth';

/// The member, or Galette, refused the access.
class AuthorizationRefused implements Exception {
  const AuthorizationRefused();
}

/// One attempt to sign in: what is sent to the browser, and what is kept to
/// check that the answer matches.
class AuthorizationAttempt {
  AuthorizationAttempt(this.baseUrl)
    : _state = _random(),
      _verifier = _random(),
      _date = DateTime.now();

  AuthorizationAttempt.fromJson(Map<String, dynamic> json)
    : baseUrl = Uri.parse(json['url'] as String),
      _state = json['state'] as String,
      _verifier = json['verifier'] as String,
      _date = DateTime.parse(json['date'] as String);

  /// More than enough to type a password and a second factor.
  static const lifetime = Duration(minutes: 30);

  final Uri baseUrl;
  final String _state;
  final String _verifier;
  final DateTime _date;

  bool get isExpired => DateTime.now().difference(_date).abs() > lifetime;

  /// What is needed to go on, if the application is closed meanwhile.
  Map<String, dynamic> toJson() => {
    'url': baseUrl.toString(),
    'state': _state,
    'verifier': _verifier,
    'date': _date.toUtc().toIso8601String(),
  };

  static String _random() {
    final random = Random.secure();
    return _encode(List.generate(32, (_) => random.nextInt(256)));
  }

  static String _encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  Uri get url => Uri.parse('$baseUrl/oauth/authorize').replace(
    queryParameters: {
      'response_type': 'code',
      'client_id': oauthClientId,
      'redirect_uri': oauthRedirectUri,
      'scope': 'read',
      'state': _state,
      'code_challenge': _encode(sha256.convert(ascii.encode(_verifier)).bytes),
      'code_challenge_method': 'S256',
    },
  );

  /// Get the authorization code from the address the browser came back to.
  String readCode(String callback) {
    final Map<String, String> params;
    try {
      params = Uri.parse(callback).queryParameters;
    } on FormatException {
      throw const AuthorizationRefused();
    }
    final code = params['code'];
    // another application may open this address: the state proves it is ours
    if (params['state'] != _state || code == null || code.isEmpty) {
      throw const AuthorizationRefused();
    }
    return code;
  }
}

/// OAuth endpoints of the Galette REST API.
class OAuthApi {
  const OAuthApi(this._client, {this.timeout = defaultTimeout});

  final http.Client _client;
  final Duration timeout;

  /// Whether the instance lets applications sign members in.
  Future<bool> isAvailable(Uri baseUrl) async {
    final response = await _post(baseUrl, 'token', const {});
    return switch (response.statusCode) {
      // an incomplete request is refused, as long as something handles it
      400 || 401 => true,
      403 when isApiDisabled(response) => throw const ApiException(
        ApiError.disabled,
      ),
      429 => throw const ApiException(ApiError.throttled),
      >= 500 => throw const ApiException(ApiError.server),
      _ => false,
    };
  }

  Future<Credentials> exchange(AuthorizationAttempt attempt, String code) =>
      _token(attempt.baseUrl, {
        'grant_type': 'authorization_code',
        'redirect_uri': oauthRedirectUri,
        'code_verifier': attempt._verifier,
        'code': code,
      });

  Future<Credentials> refresh(Uri baseUrl, String refreshToken) => _token(
    baseUrl,
    {'grant_type': 'refresh_token', 'refresh_token': refreshToken},
  );

  /// Give the access up: the refresh token stands for all of it, even when it
  /// has just been renewed.
  Future<void> revoke(Credentials credentials) =>
      _post(credentials.baseUrl, 'revoke', {'token': credentials.refreshToken});

  Future<Credentials> _token(Uri baseUrl, Map<String, String> body) async {
    final response = await _post(baseUrl, 'token', body);
    // code or refresh token refused
    if (response.statusCode == 400) {
      throw const ApiException(ApiError.unauthorized);
    }
    final json = readJson(response);
    if (json case {
      'access_token': final String token,
      'refresh_token': final String refreshToken,
    }) {
      return Credentials(
        baseUrl: baseUrl,
        token: token,
        refreshToken: refreshToken,
      );
    }
    throw const ApiException(ApiError.unavailable);
  }

  Future<http.Response> _post(
    Uri baseUrl,
    String endpoint,
    Map<String, String> body,
  ) => sendRequest(
    _client,
    http.Request('POST', Uri.parse('$baseUrl/oauth/$endpoint'))
      ..headers['Accept'] = 'application/json'
      ..bodyFields = {'client_id': oauthClientId, ...body},
    timeout,
  );
}
