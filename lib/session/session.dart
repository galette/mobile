import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api/contribution.dart';
import '../api/galette_api.dart';
import '../api/member.dart';
import '../api/oauth.dart';
import 'browser.dart';
import 'credentials_store.dart';

/// The token could not be stored on the device.
class StorageException implements Exception {
  const StorageException();
}

/// The instance does not let applications sign members in.
class OAuthUnavailable implements Exception {
  const OAuthUnavailable();
}

/// The instance the user is connected to, if any.
class Session extends ChangeNotifier {
  Session({
    required this._store,
    required this._client,
    this._browser = systemBrowser,
    this._lateAnswer = systemLateAnswer,
  });

  final CredentialsStore _store;
  final http.Client _client;
  final Browser _browser;
  final LateAnswer _lateAnswer;

  bool _restored = false;
  GaletteApi? _api;
  Member? _member;
  DateTime? _memberDate;
  bool _memberIsFresh = false;
  bool _seesMembers = false;
  Uri? _lastAddress;

  /// False until stored credentials have been looked for.
  bool get restored => _restored;

  /// Null when signed out.
  GaletteApi? get api => _api;

  /// The member signed in, as last sent by Galette: maybe during a previous
  /// launch. Null when never received.
  Member? get member => _member;

  /// When [member] was received.
  DateTime? get memberDate => _memberDate;

  /// Whether [member] was received since the application was started.
  bool get memberIsFresh => _memberIsFresh;

  /// Whether Galette lets the member signed in list others, as last checked by
  /// [checkMembersAccess].
  bool get seesMembers => _seesMembers;

  /// Last instance used, or tried, kept once signed out.
  Uri? get lastAddress => _lastAddress;

  Future<void> restore() async {
    try {
      _lastAddress = await _store.readAddress();
      final credentials = await _store.read();
      if (credentials != null) {
        _api = _createApi(credentials);
      }
    } catch (_) {
      // unreadable credentials (lost key, corrupted entry): sign in again
      _api = null;
    }
    if (_api != null) {
      try {
        final stored = await _store.readMember();
        _member = stored?.member;
        _memberDate = stored?.date;
      } catch (_) {
        // unreadable: Galette will send it again
      }
    }
    // closed while signing in: the address must not have to be typed again
    _lastAddress = (await _readAttempt())?.baseUrl ?? _lastAddress;
    _restored = true;
    notifyListeners();
  }

  GaletteApi _createApi(Credentials credentials) {
    late final GaletteApi api;
    api = GaletteApi(
      _client,
      credentials,
      onRefreshed: (renewed) async {
        // signed out meanwhile: nothing must be stored again
        if (!identical(api, _api)) {
          return;
        }
        try {
          await _store.write(renewed);
        } catch (_) {
          // still usable until the application is closed
        }
      },
    );
    return api;
  }

  /// Sign in on the instance itself, with the browser.
  Future<void> signInWithBrowser(Uri baseUrl) async {
    final oauth = OAuthApi(_client);
    final attempt = AuthorizationAttempt(await _findRoot(oauth, baseUrl));
    try {
      await _store.writeAttempt(attempt);
    } catch (_) {
      // only needed if the application is closed meanwhile
    }
    final String answer;
    try {
      answer = await _browser(attempt.url);
    } finally {
      await _clearAttempt();
    }
    await _finish(attempt, answer);
  }

  /// The answer of a browser opened before the application was closed by the
  /// system, if any. To be given to [resumeSignIn].
  Future<String?> takeLateAnswer() => _lateAnswer();

  /// Finish signing in, from the answer to the attempt left by a previous
  /// launch. Does nothing without any.
  Future<void> resumeSignIn(String answer) async {
    final attempt = await _readAttempt();
    if (attempt == null) {
      return;
    }
    // an attempt is only used once
    await _clearAttempt();
    await _finish(attempt, answer);
  }

  Future<void> _finish(AuthorizationAttempt attempt, String answer) async {
    final code = attempt.readCode(answer);
    await signIn(await OAuthApi(_client).exchange(attempt, code));
  }

  Future<AuthorizationAttempt?> _readAttempt() async {
    try {
      final attempt = await _store.readAttempt();
      if (attempt == null || !attempt.isExpired) {
        return attempt;
      }
    } catch (_) {
      // unreadable: of no use
    }
    await _clearAttempt();
    return null;
  }

  Future<void> _clearAttempt() async {
    try {
      await _store.clearAttempt();
    } catch (_) {
      // it expires, and the next one replaces it
    }
  }

  /// Find the instance from the address of any of its pages.
  Future<Uri> _findRoot(OAuthApi oauth, Uri address) async {
    var url = address;
    while (!await oauth.isAvailable(url)) {
      if (url.path.isEmpty) {
        throw const OAuthUnavailable();
      }
      url = url.replace(path: url.path.substring(0, url.path.lastIndexOf('/')));
    }
    return url;
  }

  /// Check credentials against the instance, then keep them.
  Future<void> signIn(Credentials credentials) async {
    final api = _createApi(credentials);
    final Member member;
    try {
      member = await api.getMe();
      try {
        // never show the card of someone else, left by an unreadable session
        await _store.clearMember();
        // maybe renewed already
        await _store.write(api.credentials);
      } catch (_) {
        throw const StorageException();
      }
    } catch (_) {
      // nobody would use this access
      unawaited(_revoke(api.credentials));
      rethrow;
    }
    _api = api;
    _seesMembers = false;
    _lastAddress = credentials.baseUrl;
    await _keepMember(member);
    notifyListeners();
  }

  /// Ask Galette for the member again.
  Future<void> refreshMember() async {
    final api = _api;
    if (api == null) {
      return;
    }
    final Member member;
    try {
      member = await api.getMe();
    } on ApiException catch (e) {
      if (e.error == ApiError.unauthorized || e.error == ApiError.forbidden) {
        await _withdrawMember(api);
      }
      rethrow;
    }
    // signed out meanwhile: nothing must be stored again
    if (identical(api, _api)) {
      await _keepMember(member);
      notifyListeners();
    }
  }

  /// The contributions of the member signed in, most recent first.
  ///
  /// They are not stored on the device.
  Future<List<Contribution>> getContributions() async {
    final api = _api;
    final member = _member;
    if (api == null || member == null) {
      return const [];
    }
    try {
      return await api.getContributions(member.id);
    } on ApiException catch (e) {
      // the card may still be allowed when contributions are not
      if (e.error == ApiError.unauthorized) {
        await _withdrawMember(api);
      }
      rethrow;
    }
  }

  /// Find out whether the member signed in is in charge of others.
  ///
  /// The API does not tell it, but refuses the list to anyone else. Any other
  /// failure changes nothing: it is not what the user asked for.
  Future<void> checkMembersAccess() async {
    final api = _api;
    if (api == null) {
      return;
    }
    var allowed = true;
    try {
      await api.getMembers(perPage: 1);
    } on ApiException catch (e) {
      if (e.error != ApiError.forbidden) {
        return;
      }
      allowed = false;
    }
    if (identical(api, _api) && allowed != _seesMembers) {
      _seesMembers = allowed;
      notifyListeners();
    }
  }

  /// Members the one signed in is in charge of. They are not stored on the
  /// device.
  Future<MembersPage> getMembers({String search = '', int page = 1}) =>
      _getOthers((api) => api.getMembers(search: search, page: page));

  /// Children of the member signed in. They are not stored on the device.
  Future<MembersPage> getChildren({int page = 1}) =>
      _getOthers((api) => api.getChildren(page: page));

  Future<MembersPage> _getOthers(
    Future<MembersPage> Function(GaletteApi api) get,
  ) async {
    final api = _api;
    if (api == null) {
      return (members: const <Member>[], total: 0);
    }
    try {
      return await get(api);
    } on ApiException catch (e) {
      if (e.error == ApiError.unauthorized) {
        await _withdrawMember(api);
      }
      rethrow;
    }
  }

  /// Access withdrawn: the card must not be shown any longer.
  Future<void> _withdrawMember(GaletteApi api) async {
    if (!identical(api, _api)) {
      return;
    }
    _forgetMember();
    try {
      await _store.clearMember();
    } catch (_) {
      // refused again at next launch
    }
    notifyListeners();
  }

  Future<void> _keepMember(Member member) async {
    final date = DateTime.now();
    _member = member;
    _memberDate = date;
    _memberIsFresh = true;
    try {
      await _store.writeMember((member: member, date: date));
    } catch (_) {
      // only missing at next launch, if offline
    }
  }

  void _forgetMember() {
    _member = null;
    _memberDate = null;
    _memberIsFresh = false;
    _seesMembers = false;
  }

  Future<void> signOut() async {
    final api = _api;
    // signed out, or about to be
    if (api == null) {
      return;
    }
    // first: an answer received from now on must not be stored
    _api = null;
    try {
      await _store.clear();
    } catch (_) {
      _api = api;
      throw const StorageException();
    }
    _forgetMember();
    notifyListeners();

    await _revoke(api.credentials);
  }

  Future<void> _revoke(Credentials credentials) async {
    try {
      await OAuthApi(_client).revoke(credentials);
    } on ApiException {
      // also works offline: the access expires by itself
    }
  }
}
