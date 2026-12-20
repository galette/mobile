import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/galette_api.dart';
import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../session/session.dart';
import '../theme.dart';
import 'error_message.dart';
import 'galette_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.session});

  final Session session;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// How old the card may be when coming back to the application.
  static const _maxAge = Duration(minutes: 5);

  late final AppLifecycleListener _lifecycle;
  ApiError? _error;
  Future<void>? _loading;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    if (!widget.session.memberIsFresh) {
      _load();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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
    } on ApiException catch (e) {
      error = e.error;
    }
    if (!mounted) {
      return;
    }
    setState(() => _error = error);
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  Future<void> _signOut() async {
    final message = AppLocalizations.of(context).errorStorage;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.session.signOut();
    } on StorageException {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final member = widget.session.member;
    final error = _error;
    // being offline is nothing to worry about once there is a card to show
    final offline = member != null && error == ApiError.network;
    final margin = max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.myProfile),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: l10n.signOut,
            onPressed: _signOut,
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
                    _ErrorCard(
                      message: offline
                          ? l10n.offline
                          : errorMessage(l10n, error),
                      calm: offline,
                      // trying a refused token again is pointless
                      action: error == ApiError.unauthorized
                          ? l10n.signInAgain
                          : l10n.retry,
                      onPressed: error == ApiError.unauthorized
                          ? _signOut
                          : _retry,
                    ),
                  ],
                  if (member != null) ..._details(context, member),
                ],
              ),
            ),
    );
  }

  String? _date(BuildContext context, DateTime? value) => value == null
      ? null
      : DateFormat.yMMMMd(Localizations.localeOf(context).toLanguageTag())
            .format(value);

  /// The card, and how old what it says is.
  List<Widget> _card(BuildContext context, Member member) {
    final theme = Theme.of(context);
    final received = widget.session.memberDate?.toLocal();
    return [
      _MemberCard(member: member, dueDate: _date(context, member.dueDate)),
      if (received != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            AppLocalizations.of(context).receivedOn(
              _date(context, received)!,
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

  List<Widget> _details(BuildContext context, Member member) {
    final l10n = AppLocalizations.of(context);
    String? date(DateTime? value) => _date(context, value);

    return [
      _Section(
        title: l10n.sectionMembership,
        rows: [
          (l10n.number, member.number),
          (l10n.creationDate, date(member.creationDate)),
        ],
      ),
      _Section(
        title: l10n.sectionContact,
        rows: [
          (l10n.email, member.email),
          (l10n.phone, member.phone),
          (l10n.mobilePhone, member.mobilePhone),
          (l10n.address, member.fullAddress),
        ],
      ),
      _Section(
        title: l10n.sectionIdentity,
        rows: [
          (l10n.companyName, member.companyName),
          (l10n.nickname, member.nickname),
          (l10n.login, member.login),
          (l10n.birthdate, date(member.birthdate)),
          (l10n.job, member.job),
        ],
      ),
    ];
  }
}

/// The membership card: name, status, and state of the dues.
class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.member, required this.dueDate});

  final Member member;
  final String? dueDate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final due = member.dueStatus(DateTime.now());
    final facts = [
      if (member.status case final status?) (l10n.status, status),
      if (due == DueStatus.upToDate) (l10n.validUntil, dueDate!),
      if (due == DueStatus.expired) (l10n.expiredSince, dueDate!),
    ];
    return GaletteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (due != null)
                _Badge(
                  label: switch (due) {
                    DueStatus.free => l10n.dueFree,
                    DueStatus.upToDate => l10n.dueUpToDate,
                    DueStatus.expired => l10n.dueExpired,
                    DueStatus.none => l10n.dueNone,
                  },
                  late: due == DueStatus.expired || due == DueStatus.none,
                ),
              if (!member.active)
                _Badge(label: l10n.inactiveAccount, late: true),
            ],
          ),
          // keeps long names off the biscuit
          const SizedBox(height: 48),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  member.displayName ?? '${l10n.member} ${member.id}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    height: 1.1,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (facts.isNotEmpty) const SizedBox(height: 14),
              Wrap(
                spacing: 32,
                runSpacing: 8,
                children: [
                  for (final (label, value) in facts)
                    MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              color: Color(0xFFC9CDD0),
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            value,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.late});

  final String label;
  final bool late;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: late ? GaletteColors.dueLate : GaletteColors.dueOk,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: late ? GaletteColors.onDueLate : GaletteColors.onDueOk,
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// A titled list of values; those that are missing are left out.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.rows});

  final String title;
  final List<(String, String?)> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final visible = [
      for (final (label, value) in rows)
        if (value != null) (label, value),
    ];
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (label, value)) in visible.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    child: MergeSemantics(
                      // a value too long to sit beside its label goes below
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 20,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 15,
                              height: 1.45,
                            ),
                          ),
                          Text(
                            value,
                            style: const TextStyle(fontSize: 16, height: 1.36),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.calm,
    required this.action,
    required this.onPressed,
  });

  final String message;
  final bool calm;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: calm ? null : colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: calm ? colors.onSurface : colors.onErrorContainer,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onPressed, child: Text(action)),
          ],
        ),
      ),
    );
  }
}
