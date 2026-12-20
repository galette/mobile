import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api/galette_api.dart';
import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../session/session.dart';
import 'error_card.dart';
import 'member_details.dart';
import 'member_screen.dart';
import 'sign_out.dart';

/// The members the one signed in is in charge of, to find one of them.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key, required this.session});

  final Session session;

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> with CloseOnceSignedOut {
  /// How long to wait for the next letter before searching.
  static const _typing = Duration(milliseconds: 400);

  /// How far from the end of the list the next members are asked for.
  static const _ahead = 600.0;

  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _timer;

  /// Null until received; by identifier, as members may move from one page to
  /// the next meanwhile.
  Map<int, Member>? _members;
  int _total = 0;
  int _page = 0;
  bool _complete = false;

  /// What was last searched, and what [_members] were found with.
  String _searched = '';
  String _found = '';

  /// Why [_failedPage] was not received.
  ApiError? _error;
  int _failedPage = 1;

  /// The request being waited for, if any: answers to others are outdated.
  Object? _request;

  @override
  Session get session => widget.session;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_request == null &&
        _error == null &&
        !_complete &&
        _scroll.position.extentAfter < _ahead) {
      _load(page: _page + 1);
    }
  }

  void _onType(String _) {
    // the button that clears the field comes and goes
    setState(() {});
    _timer?.cancel();
    _timer = Timer(_typing, _find);
  }

  void _clear() {
    _search.clear();
    _find();
  }

  void _find() {
    _timer?.cancel();
    if (_search.text.trim() != _searched) {
      _load();
    }
  }

  Future<void> _load({int page = 1}) async {
    final request = Object();
    // the next members are those of the list, whatever is being typed
    final searched = page > 1 ? _found : _search.text.trim();
    setState(() {
      _request = request;
      _searched = searched;
      _error = null;
    });
    MembersPage? answer;
    ApiError? error;
    try {
      answer = await session.getMembers(search: searched, page: page);
    } on ApiException catch (e) {
      error = e.error;
    }
    if (!mounted || !identical(request, _request)) {
      return;
    }
    setState(() {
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
    });
    if (page == 1 && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  void _open(Member member) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MemberScreen(session: session, member: member),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final margin = max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.members)),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(margin, 4, margin, 12),
            child: TextField(
              controller: _search,
              autocorrect: false,
              textInputAction: TextInputAction.search,
              onChanged: _onType,
              onSubmitted: (_) => _find(),
              decoration: InputDecoration(
                hintText: l10n.membersSearch,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: l10n.membersSearchClear,
                        onPressed: _clear,
                      ),
              ),
            ),
          ),
          // keeps its place, so that the list does not move
          SizedBox(
            height: 4,
            child: _request != null && _members != null
                ? const LinearProgressIndicator()
                : null,
          ),
          Expanded(child: _list(l10n, margin)),
        ],
      ),
    );
  }

  Widget _list(AppLocalizations l10n, double margin) {
    final members = _members?.values.toList();
    final error = _error;
    if (members == null && error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final count = members?.length ?? 0;
    final errorCard = error == null
        ? null
        : ErrorCard(
            error: error,
            hasData: members != null,
            onRetry: () => _load(page: _failedPage),
            onSignInAgain: () => signOut(context, session),
          );
    // beside the members that are missing
    final errorLast = errorCard != null && _failedPage > 1;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(margin, 8, margin, 28),
        itemCount: 1 + count + (errorLast ? 1 : 0),
        itemBuilder: (context, index) {
          final Widget child;
          if (index > count) {
            child = errorCard!;
          } else if (index > 0) {
            final member = members![index - 1];
            child = _MemberTile(member: member, onTap: () => _open(member));
          } else if (errorCard != null && !errorLast) {
            child = errorCard;
          } else {
            child = Text(
              count == 0 ? l10n.membersNone : l10n.membersCount(_total),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: child,
          );
        },
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.member, required this.onTap});

  final Member member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final due = member.dueStatus(DateTime.now());
    final status = member.status;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        title: Text(
          member.sortedName ?? '${l10n.member} ${member.id}',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        subtitle: Text.rich(
          TextSpan(
            children: [
              if (status != null) TextSpan(text: status),
              if (status != null && due != null) const TextSpan(text: ' · '),
              if (due != null)
                TextSpan(
                  text: dueLabel(l10n, due),
                  style: due.isLate ? TextStyle(color: colors.error) : null,
                ),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
