import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/galette_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';

void main() {
  group('parseInstanceUrl', () {
    for (final (input, expected) in [
      ('galette.example.org', 'https://galette.example.org'),
      (' https://example.org/galette/ ', 'https://example.org/galette'),
      ('https://example.org:8443', 'https://example.org:8443'),
      ('https://example.org/index.php/login', 'https://example.org'),
      ('https://example.org/g/api/v1/me?a=b#c', 'https://example.org/g'),
    ]) {
      test('accepts "$input"', () {
        expect(parseInstanceUrl(input).toString(), expected);
      });
    }

    for (final input in [
      '',
      'https://',
      'http://example.org',
      'ftp://example.org',
      'https://user:pass@example.org',
      'https://example.org:84433',
      'not an address',
    ]) {
      test('refuses "$input"', () => expect(parseInstanceUrl(input), isNull));
    }

    test('accepts http when allowed', () {
      expect(
        parseInstanceUrl('http://127.0.0.1:8320', allowHttp: true).toString(),
        'http://127.0.0.1:8320',
      );
    });
  });

  group('getMe', () {
    test('sends the token and reads the member', () async {
      late http.BaseRequest sent;
      final api = GaletteApi(
        MockClient((request) async {
          sent = request;
          return meResponse({'surname': 'Zoé', 'name': 'Durand'});
        }),
        credentials,
      );

      final member = await api.getMe();

      expect(member.displayName, 'Zoé Durand');
      expect(sent.url.toString(), 'https://galette.example.org/api/v1/me');
      expect(sent.headers['Authorization'], 'Bearer gal_test');
      expect(sent.followRedirects, isFalse);
    });

    for (final (status, error) in [
      (301, ApiError.unavailable),
      (401, ApiError.unauthorized),
      (403, ApiError.forbidden),
      (404, ApiError.unavailable),
      (429, ApiError.throttled),
      (503, ApiError.server),
    ]) {
      test('reports status $status as ${error.name}', () async {
        final api = GaletteApi(
          MockClient((_) async => http.Response('{}', status)),
          credentials,
        );
        await expectLater(api.getMe(), _throwsError(error));
      });
    }

    for (final body in ['<html></html>', '[]', '{}', '{"data": {}}']) {
      test('reports an unexpected body: $body', () async {
        final api = GaletteApi(
          MockClient((_) async => http.Response(body, 200)),
          credentials,
        );
        await expectLater(api.getMe(), _throwsError(ApiError.unavailable));
      });
    }

    for (final exception in <Exception>[
      http.ClientException('refused'),
      const HandshakeException('bad certificate'),
    ]) {
      test('reports ${exception.runtimeType} as a network error', () async {
        final api = GaletteApi(
          MockClient((_) async => throw exception),
          credentials,
        );
        await expectLater(api.getMe(), _throwsError(ApiError.network));
      });
    }

    test('gives up on a silent server', () async {
      final api = GaletteApi(
        MockClient((_) => Completer<http.Response>().future),
        credentials,
        timeout: const Duration(milliseconds: 10),
      );
      await expectLater(api.getMe(), _throwsError(ApiError.network));
    });
  });
}

Matcher _throwsError(ApiError error) => throwsA(
  isA<ApiException>().having((exception) => exception.error, 'error', error),
);
