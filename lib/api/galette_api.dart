import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'contribution.dart';
import 'member.dart';
import 'oauth.dart';

enum ApiError {
  network,
  unauthorized,
  forbidden,

  /// Turned off by an administrator: the access works again once it is back.
  disabled,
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

/// Address of an instance and the tokens to use on it.
class Credentials {
  const Credentials({
    required this.baseUrl,
    required this.token,
    required this.refreshToken,
  });

  /// Root of the instance, without any trailing slash.
  final Uri baseUrl;
  final String token;

  /// Renews the token once expired.
  final String refreshToken;
}

/// Some of the members of a list, and how many there are in all.
typedef MembersPage = ({List<Member> members, int total});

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
      uri.port > 65535 ||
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

const defaultTimeout = Duration(seconds: 15);

/// How long a renewal may go on once nobody waits for it any longer.
const _renewalTimeout = Duration(minutes: 2);

/// Send a request, any failure to get an answer being a network error.
Future<http.Response> sendRequest(
  http.Client client,
  http.Request request,
  Duration timeout,
) async {
  // credentials must not be sent anywhere else than the given address
  request.followRedirects = false;
  try {
    return await client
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
}

/// Type of the problem answered while the API is disabled on an instance.
const _disabledType = 'tag:galette.eu,2026:api-disabled';

/// Whether a refusal only means that the API is disabled on the instance.
///
/// OAuth endpoints have their own errors, `unauthorized_client` in that case.
bool isApiDisabled(http.Response response) {
  if (response.statusCode != 403) {
    return false;
  }
  try {
    return switch (jsonDecode(utf8.decode(response.bodyBytes))) {
      {'type': _disabledType} || {'error': 'unauthorized_client'} => true,
      _ => false,
    };
  } on FormatException {
    return false;
  }
}

/// Read the object a successful response contains.
Map<String, dynamic> readJson(http.Response response) {
  switch (response.statusCode) {
    case 200:
      break;
    case 401:
      throw const ApiException(ApiError.unauthorized);
    case 403:
      throw ApiException(
        isApiDisabled(response) ? ApiError.disabled : ApiError.forbidden,
      );
    case 429:
      throw const ApiException(ApiError.throttled);
    case >= 500:
      throw const ApiException(ApiError.server);
    default:
      throw const ApiException(ApiError.unavailable);
  }

  try {
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  } on FormatException {
    throw const ApiException(ApiError.unavailable);
  } on TypeError {
    throw const ApiException(ApiError.unavailable);
  }
}

/// Client of the Galette REST API.
class GaletteApi {
  GaletteApi(
    this._client,
    this._credentials, {
    this.timeout = defaultTimeout,
    this.onRefreshed,
  });

  final http.Client _client;
  final Duration timeout;

  /// Called with the new credentials each time the token is renewed.
  final Future<void> Function(Credentials credentials)? onRefreshed;

  Credentials _credentials;
  Future<void>? _refreshing;

  Credentials get credentials => _credentials;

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

  /// The contributions of a single member, most recent first.
  ///
  /// Without [memberId], Galette also sends those of the children and of the
  /// members the token owner manages.
  Future<List<Contribution>> getContributions(int memberId) async {
    final contributions = <Contribution>[];
    for (var page = 1; ; page++) {
      final json = await _get(
        '/contributions?member=$memberId&per_page=100&page=$page',
      );
      try {
        final data = json['data'] as List<dynamic>;
        contributions.addAll(
          data.map((e) => Contribution.fromJson(e as Map<String, dynamic>)),
        );
        final total = (json['meta'] as Map<String, dynamic>)['total'] as int;
        if (data.isEmpty || contributions.length >= total) {
          return contributions;
        }
      } on TypeError {
        throw const ApiException(ApiError.unavailable);
      } on FormatException {
        throw const ApiException(ApiError.unavailable);
      }
    }
  }

  /// The members the token owner is in charge of, sorted by last name.
  ///
  /// [search] applies to their names. Others than staff members and group
  /// managers are refused, with [ApiError.forbidden].
  Future<MembersPage> getMembers({
    String search = '',
    int page = 1,
    int perPage = 50,
  }) async {
    final query = Uri(
      queryParameters: {
        if (search.isNotEmpty) 'q': search,
        'per_page': '$perPage',
        'page': '$page',
      },
    ).query;
    return _readMembers(await _get('/members?$query'));
  }

  /// The children of the token owner, sorted by last name.
  ///
  /// Instances older than this endpoint answer [ApiError.unavailable].
  Future<MembersPage> getChildren({int page = 1, int perPage = 50}) async =>
      _readMembers(await _get('/me/children?per_page=$perPage&page=$page'));

  MembersPage _readMembers(Map<String, dynamic> json) {
    try {
      return (
        members: [
          for (final member in json['data'] as List<dynamic>)
            Member.fromJson(member as Map<String, dynamic>),
        ],
        total: (json['meta'] as Map<String, dynamic>)['total'] as int,
      );
    } on TypeError {
      throw const ApiException(ApiError.unavailable);
    } on FormatException {
      throw const ApiException(ApiError.unavailable);
    }
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final used = _credentials;
    var response = await _send(path);
    if (response.statusCode == 401) {
      // a refresh token is used once: concurrent requests share the renewal
      if (identical(used, _credentials)) {
        final refreshing = _refreshing ??= _refresh().whenComplete(
          () => _refreshing = null,
        );
        // a late answer still counts: the refresh token is used up by then
        await refreshing.timeout(
          timeout,
          onTimeout: () => throw const ApiException(ApiError.network),
        );
      }
      response = await _send(path);
    }
    return readJson(response);
  }

  Future<void> _refresh() async {
    final renewed = await OAuthApi(
      _client,
      timeout: _renewalTimeout,
    ).refresh(_credentials.baseUrl, _credentials.refreshToken);
    _credentials = renewed;
    await onRefreshed?.call(renewed);
  }

  Future<http.Response> _send(String path) => sendRequest(
    _client,
    http.Request('GET', Uri.parse('${_credentials.baseUrl}/api/v1$path'))
      ..headers.addAll({
        'Accept': 'application/json',
        'Authorization': 'Bearer ${_credentials.token}',
      }),
    timeout,
  );
}
