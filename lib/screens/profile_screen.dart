import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api/galette_api.dart';
import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../session/app_lock.dart';
import '../session/session.dart';
import '../settings.dart';
import 'contributions_screen.dart';
import 'error_card.dart';
import 'format.dart';
import 'member_details.dart';
import 'member_list.dart';
import 'member_screen.dart';
import 'members_screen.dart';
import 'section.dart';
import 'settings_screen.dart';
import 'sign_out.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.session,
    required this.settings,
    required this.lock,
  });

  final Session session;
  final Settings settings;
  final AppLock lock;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// How old the card may be when coming back to the application.
  static const _maxAge = Duration(minutes: 5);

  late final AppLifecycleListener _lifecycle;
  ApiError? _error;
  Future<void>? _loading;

  /// Whether what to show first was decided.
  bool _started = false;

  /// Shown once received: instances older than the API for them, and failures,
  /// only leave the family out.
  late final _children = MemberList(
    (_, page) => widget.session.getChildren(page: page),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    if (widget.session.memberIsFresh) {
      unawaited(_checkMembersAccess());
      unawaited(_children.search(''));
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _children.dispose();
    super.dispose();
  }

  /// The application may stay in memory for days.
  void _onResume() {
    final date = widget.session.memberDate;
    if (_error != ApiError.unauthorized &&
        (date == null || DateTime.now().difference(date) > _maxAge)) {
      _load();
    }
  }

  // one at a time: an older answer must not replace a newer one
  Future<void> _load() =>
      _loading ??= _refresh().whenComplete(() => _loading = null);

  Future<void> _refresh() async {
    ApiError? error;
    try {
      await widget.session.refreshMember();
      // rights may have changed, but the card does not wait for it
      unawaited(_checkMembersAccess());
    } on ApiException catch (e) {
      error = e.error;
    }
    if (!mounted) {
      return;
    }
    setState(() => _error = error);
    if (error == null) {
      unawaited(_children.search(''));
    }
  }

  /// The first time, show the members if chosen. Without an answer, the card
  /// stays: it may be needed offline.
  Future<void> _checkMembersAccess() async {
    await widget.session.checkMembersAccess();
    if (_started || !mounted) {
      return;
    }
    _started = true;
    if (widget.settings.start == StartScreen.members &&
        widget.session.seesMembers &&
        widget.session.member != null) {
      _openMembers();
    }
  }

  void _openMembers() => _open(MembersScreen(session: widget.session));

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  void _openContributions() =>
      _open(ContributionsScreen(session: widget.session));

  Future<void> _open(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    // access withdrawn meanwhile: say so
    if (mounted && widget.session.member == null) {
      _retry();
    }
  }

  void _openChild(int index) => _open(
    MemberScreen(
      session: widget.session,
      list: _children,
      index: index,
      title: AppLocalizations.of(context).myFamily,
      position: (l10n, position, count) => l10n.childPosition(position, count),
    ),
  );

  Future<void> _signOut() => signOut(context, widget.session);

  void _openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(
        session: widget.session,
        settings: widget.settings,
        lock: widget.lock,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final member = widget.session.member;
    final error = _error;
    final margin = max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.myProfile),
        actions: [
          if (member != null && widget.session.seesMembers)
            IconButton(
              icon: const Icon(Icons.people_outline),
              tooltip: l10n.members,
              onPressed: _openMembers,
            ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: l10n.settings,
            onPressed: _openSettings,
          ),
        ],
      ),
      body: member == null && error == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(margin, 4, margin, 28),
                children: [
                  // the card comes first: it may be shown at an entrance
                  if (member != null) ..._card(context, member),
                  if (error != null) ...[
                    const SizedBox(height: 16),
                    ErrorCard(
                      error: error,
                      hasData: member != null,
                      onRetry: _retry,
                      onSignInAgain: _signOut,
                    ),
                  ],
                  if (member != null) _family(l10n),
                  if (member != null)
                    ...memberSections(
                      context,
                      member,
                      membershipLink: ListTile(
                        title: Text(l10n.myContributions),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _openContributions,
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  /// The children of the member, if any.
  Widget _family(AppLocalizations l10n) => ListenableBuilder(
    listenable: _children,
    builder: (context, _) {
      final children = _children.members ?? const [];
      if (children.isEmpty) {
        return const SizedBox.shrink();
      }
      return Section(
        title: l10n.myFamily,
        children: [
          for (final (i, child) in children.indexed)
            MemberTile(member: child, onTap: () => _openChild(i)),
        ],
      );
    },
  );

  /// The card, and how old what it says is.
  List<Widget> _card(BuildContext context, Member member) {
    final theme = Theme.of(context);
    final received = widget.session.memberDate?.toLocal();
    return [
      MemberCard(member: member),
      if (received != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            AppLocalizations.of(context).receivedOn(
              formatDate(context, received),
              MaterialLocalizations.of(context)
                  .formatTimeOfDay(TimeOfDay.fromDateTime(received)),
            ),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
    ];
  }
}
