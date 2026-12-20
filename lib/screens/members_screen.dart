import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../session/session.dart';
import 'error_card.dart';
import 'member_details.dart';
import 'member_list.dart';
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

  late final _list = MemberList(session);
  final _search = TextEditingController();
  final _scroll = ScrollController();

  /// Rows on screen, to bring back the last member seen on a card.
  final _rows = <int, GlobalKey>{};
  Timer? _timer;

  @override
  Session get session => widget.session;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _find();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _list.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < _ahead) {
      _list.more();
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
    final text = _search.text.trim();
    if (text != _list.searched || _list.members == null) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    await _list.search(_search.text);
    if (mounted && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  Future<void> _open(int index) async {
    var shown = index;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberScreen(
          session: session,
          list: _list,
          index: index,
          onShown: (index) => shown = index,
        ),
      ),
    );
    if (mounted) {
      _reveal(shown);
    }
  }

  /// Bring a member that may be far below into view.
  ///
  /// Rows that are not built have no position: the list goes where it
  /// probably is, then again once rows around are built, closer each time.
  void _reveal(int index, [int attempts = 5]) {
    final members = _list.members;
    if (!mounted ||
        members == null ||
        index >= members.length ||
        !_scroll.hasClients) {
      return;
    }
    if (_rows[members[index].id]?.currentContext case final row?) {
      Scrollable.ensureVisible(row, alignment: 0.5);
      return;
    }
    if (attempts == 0) {
      return;
    }
    final position = _scroll.position;
    // rows have the same height, and the count comes first
    final row =
        (position.maxScrollExtent + position.viewportDimension) /
        (members.length + 1);
    _scroll.jumpTo(
      (row * (index + 1) - position.viewportDimension / 2).clamp(
        0,
        position.maxScrollExtent,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _reveal(index, attempts - 1),
    );
  }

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
          Expanded(
            child: ListenableBuilder(
              listenable: _list,
              builder: (context, _) => Column(
                children: [
                  // keeps its place, so that the list does not move
                  SizedBox(
                    height: 4,
                    child: _list.loading && _list.members != null
                        ? const LinearProgressIndicator()
                        : null,
                  ),
                  Expanded(child: _members(l10n, margin)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _members(AppLocalizations l10n, double margin) {
    final members = _list.members;
    final error = _list.error;
    if (members == null && error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final count = members?.length ?? 0;
    final errorCard = error == null
        ? null
        : ErrorCard(
            error: error,
            hasData: members != null,
            onRetry: _list.retry,
            onSignInAgain: () => signOut(context, session),
          );
    // beside the members that are missing
    final errorLast = errorCard != null && _list.failedPage > 1;
    return RefreshIndicator(
      onRefresh: _refresh,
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
            child = _MemberTile(
              key: _rows.putIfAbsent(member.id, GlobalKey.new),
              member: member,
              onTap: () => _open(index - 1),
            );
          } else if (errorCard != null && !errorLast) {
            child = errorCard;
          } else {
            child = Text(
              count == 0 ? l10n.membersNone : l10n.membersCount(_list.total),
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
  const _MemberTile({super.key, required this.member, required this.onTap});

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
