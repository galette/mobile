import 'package:flutter/foundation.dart';

import '../api/galette_api.dart';
import '../api/member.dart';

/// Asks for a [page] of the members matching [search].
typedef MembersFetch = Future<MembersPage> Function(String search, int page);

/// The members found so far, shared by the list and the cards opened from it.
class MemberList extends ChangeNotifier {
  MemberList(this._fetch);

  final MembersFetch _fetch;

  /// By identifier, as members may move from one page to the next meanwhile.
  /// Null until received.
  Map<int, Member>? _members;
  List<Member>? _shown;
  int _total = 0;
  int _page = 0;
  bool _complete = false;

  /// What was last searched, and what [members] were found with.
  String _searched = '';
  String _found = '';

  ApiError? _error;
  int _failedPage = 1;

  /// The request being waited for, if any: answers to others are outdated.
  Object? _request;
  bool _disposed = false;

  List<Member>? get members => _shown ??= _members?.values.toList();

  /// How many members Galette has found, some of them maybe not received yet.
  int get total => _total;

  /// Whether every member found has been received.
  bool get complete => _complete;

  String get searched => _searched;
  bool get loading => _request != null;

  /// Why the [failedPage] was not received.
  ApiError? get error => _error;
  int get failedPage => _failedPage;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Search again, from the first page.
  Future<void> search(String text) => _load(text.trim(), 1);

  /// Ask for the next members, unless they are being asked for, or there are
  /// no more, or the last attempt failed.
  Future<void> more() async {
    if (_request == null && _error == null && !_complete && _members != null) {
      await _load(_found, _page + 1);
    }
  }

  /// Ask again for what failed.
  Future<void> retry() =>
      _failedPage > 1 ? _load(_found, _failedPage) : _load(_searched, 1);

  Future<void> _load(String searched, int page) async {
    final request = Object();
    _request = request;
    _searched = searched;
    _error = null;
    notifyListeners();
    MembersPage? answer;
    ApiError? error;
    try {
      answer = await _fetch(searched, page);
    } on ApiException catch (e) {
      error = e.error;
    }
    if (_disposed || !identical(request, _request)) {
      return;
    }
    _request = null;
    _error = error;
    if (answer != null) {
      _members = {
        if (page > 1) ...?_members,
        for (final member in answer.members) member.id: member,
      };
      _page = page;
      _found = searched;
      _total = answer.total;
      _complete = answer.members.isEmpty || _members!.length >= _total;
    } else {
      _failedPage = page;
      // access withdrawn, or members that are not those searched: they must
      // not be shown any longer
      if (error == ApiError.unauthorized ||
          error == ApiError.forbidden ||
          searched != _found) {
        _members = null;
        _failedPage = 1;
      }
    }
    _shown = null;
    notifyListeners();
  }
}
