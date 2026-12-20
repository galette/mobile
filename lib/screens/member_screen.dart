import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../session/session.dart';
import 'error_card.dart';
import 'member_details.dart';
import 'member_list.dart';
import 'sign_out.dart';

/// The members of a list, one card at a time: swiping goes to the next one, or
/// back to the previous one.
class MemberScreen extends StatefulWidget {
  const MemberScreen({
    super.key,
    required this.session,
    required this.list,
    required this.index,
    this.onShown,
    this.title,
    this.position,
  });

  final Session session;
  final MemberList list;

  /// Position of the member shown first.
  final int index;

  /// Called with the position of each member shown.
  final ValueChanged<int>? onShown;

  /// Name of the list, members by default.
  final String? title;

  /// Position of a member in the list, read by screen readers: member
  /// [AppLocalizations.memberPosition] by default.
  final String Function(AppLocalizations l10n, int position, int count)?
  position;

  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> with CloseOnceSignedOut {
  /// How close to the last member received the next ones are asked for.
  static const _ahead = 3;

  static const _turn = Duration(milliseconds: 300);

  late final _pages = PageController(initialPage: widget.index);
  late int _index = widget.index;

  @override
  Session get session => widget.session;

  MemberList get _list => widget.list;

  @override
  void initState() {
    super.initState();
    // the list must not change while this screen is being built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _onShown(widget.index);
      }
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _onShown(int index) {
    setState(() => _index = index);
    widget.onShown?.call(index);
    if (index >= (_list.members?.length ?? 0) - _ahead) {
      _list.more();
    }
  }

  static String _memberPosition(
    AppLocalizations l10n,
    int position,
    int count,
  ) => l10n.memberPosition(position, count);

  void _turnTo(int index) =>
      _pages.animateToPage(index, duration: _turn, curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final margin = max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return ListenableBuilder(
      listenable: _list,
      builder: (context, _) {
        final members = _list.members ?? const [];
        // one more page while the next members are not received
        final pages = members.length + (_list.complete ? 0 : 1);
        final count = max(_list.total, pages);
        final describe = widget.position ?? _memberPosition;
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.title ?? l10n.members),
            actions: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                tooltip: l10n.previousMember,
                onPressed: _index > 0 ? () => _turnTo(_index - 1) : null,
              ),
              if (_index < members.length)
                Semantics(
                  label: describe(l10n, _index + 1, count),
                  excludeSemantics: true,
                  child: Text(
                    '${_index + 1} / $count',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                tooltip: l10n.nextMember,
                onPressed: _index < pages - 1
                    ? () => _turnTo(_index + 1)
                    : null,
              ),
            ],
          ),
          body: PageView.builder(
            controller: _pages,
            itemCount: pages,
            onPageChanged: _onShown,
            itemBuilder: (context, index) {
              final padding = EdgeInsets.fromLTRB(margin, 4, margin, 28);
              if (index < members.length) {
                final member = members[index];
                return ListView(
                  key: ValueKey(member.id),
                  padding: padding,
                  children: [
                    MemberCard(member: member),
                    ...memberSections(context, member),
                  ],
                );
              }
              final error = _list.error;
              return error == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: padding,
                      children: [
                        ErrorCard(
                          error: error,
                          hasData: false,
                          onRetry: _list.retry,
                          onSignInAgain: () => signOut(context, session),
                        ),
                      ],
                    );
            },
          ),
        );
      },
    );
  }
}
