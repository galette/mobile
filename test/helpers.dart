import 'dart:convert';

import 'package:galette/api/galette_api.dart';
import 'package:galette/api/oauth.dart';
import 'package:galette/session/credentials_store.dart';
import 'package:http/http.dart' as http;

final credentials = Credentials(
  baseUrl: Uri.parse('https://galette.example.org'),
  token: 'gal_test',
  refreshToken: 'refresh_test',
);

final oauthCredentials = Credentials(
  baseUrl: Uri.parse('https://galette.example.org'),
  token: 'gal_old',
  refreshToken: 'refresh_old',
);

http.Response tokenResponse(String suffix) => http.Response(
  jsonEncode({
    'token_type': 'Bearer',
    'expires_in': 3600,
    'access_token': 'gal_$suffix',
    'refresh_token': 'refresh_$suffix',
  }),
  200,
);

/// The member agrees.
Future<String> agree(Uri url) async =>
    Uri.parse(url.queryParameters['redirect_uri']!)
        .replace(
          queryParameters: {
            'code': 'the-code',
            'state': url.queryParameters['state'],
          },
        )
        .toString();

class MemoryStore implements CredentialsStore {
  MemoryStore([this.value, this.member]) : address = value?.baseUrl;

  Credentials? value;
  Uri? address;
  StoredMember? member;
  Map<String, dynamic>? attempt;
  bool failing = false;
  bool memberFailing = false;

  void _check() {
    if (failing) {
      throw Exception('storage');
    }
  }

  @override
  Future<Credentials?> read() async {
    _check();
    return value;
  }

  @override
  Future<void> write(Credentials credentials) async {
    _check();
    value = credentials;
    address = credentials.baseUrl;
  }

  @override
  Future<void> clear() async {
    _check();
    value = null;
    member = null;
  }

  @override
  Future<StoredMember?> readMember() async {
    _check();
    return member;
  }

  @override
  Future<void> writeMember(StoredMember stored) async {
    _check();
    if (memberFailing) {
      throw Exception('storage');
    }
    member = stored;
  }

  @override
  Future<void> clearMember() async {
    _check();
    member = null;
  }

  @override
  Future<AuthorizationAttempt?> readAttempt() async {
    _check();
    return attempt == null ? null : AuthorizationAttempt.fromJson(attempt!);
  }

  @override
  Future<void> writeAttempt(AuthorizationAttempt attempt) async {
    _check();
    this.attempt = attempt.toJson();
  }

  @override
  Future<void> clearAttempt() async {
    _check();
    attempt = null;
  }

  @override
  Future<Uri?> readAddress() async {
    _check();
    return address;
  }
}

http.Response meResponse(Map<String, dynamic> member) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'data': {'id': 1, 'parent': null, ...member},
      'meta': {
        'token': {
          'id': 1,
          'name': 'test',
          'scopes': ['read'],
          'expiration_date': null,
        },
      },
    }),
  ),
  200,
  headers: {'content-type': 'application/json'},
);
