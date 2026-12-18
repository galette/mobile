import 'dart:convert';

import 'package:galette/api/galette_api.dart';
import 'package:galette/session/credentials_store.dart';
import 'package:http/http.dart' as http;

final credentials = Credentials(
  baseUrl: Uri.parse('https://galette.example.org'),
  token: 'gal_test',
);

class MemoryStore implements CredentialsStore {
  MemoryStore([this.value]);

  Credentials? value;
  bool failing = false;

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
  }

  @override
  Future<void> clear() async {
    _check();
    value = null;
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
