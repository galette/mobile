import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../api/galette_api.dart';
import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../session/session.dart';
import 'error_message.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.session, required this.api});

  final Session session;
  final GaletteApi api;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Member? _member;
  ApiError? _error;

  @override
  void initState() {
    super.initState();
    _member = widget.session.member;
    if (_member == null) {
      _load();
    }
  }

  Future<void> _load() async {
    Member? member;
    ApiError? error;
    try {
      member = await widget.api.getMe();
    } on ApiException catch (e) {
      error = e.error;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      // keep what is already shown when a refresh fails
      _member = member ?? _member;
      _error = error;
    });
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
    final member = _member;
    final error = _error;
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
                padding: const EdgeInsets.all(16),
                children: [
                  if (error != null)
                    _ErrorCard(
                      message: errorMessage(l10n, error),
                      // trying a refused token again is pointless
                      action: error == ApiError.unauthorized
                          ? l10n.signInAgain
                          : l10n.retry,
                      onPressed: error == ApiError.unauthorized
                          ? _signOut
                          : _retry,
                    ),
                  if (member != null) ..._details(context, member),
                ],
              ),
            ),
    );
  }

  List<Widget> _details(BuildContext context, Member member) {
    final l10n = AppLocalizations.of(context);
    final format = DateFormat.yMMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    );
    String? date(DateTime? value) =>
        value == null ? null : format.format(value);

    return [
      _Header(member: member, dueDate: date(member.dueDate)),
      _Section(
        title: l10n.sectionMembership,
        rows: [
          (l10n.number, member.number),
          (l10n.status, member.status),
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

class _Header extends StatelessWidget {
  const _Header({required this.member, required this.dueDate});

  final Member member;
  final String? dueDate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final due = member.dueStatus(DateTime.now());
    final late = due == DueStatus.expired || due == DueStatus.none;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          Text(
            member.displayName ?? '${l10n.member} ${member.id}',
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          if (!member.active)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.inactiveAccount,
                style: TextStyle(color: colors.error),
              ),
            ),
          if (due != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: late ? colors.errorContainer : colors.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                switch (due) {
                  DueStatus.free => l10n.dueFree,
                  DueStatus.upToDate => l10n.dueUntil(dueDate!),
                  DueStatus.expired => l10n.dueExpired(dueDate!),
                  DueStatus.none => l10n.dueNone,
                },
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: late
                      ? colors.onErrorContainer
                      : colors.onPrimaryContainer,
                ),
              ),
            ),
        ],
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
    final visible = [
      for (final (label, value) in rows)
        if (value != null) (label, value),
    ];
    if (visible.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final (label, value) in visible)
            ListTile(title: Text(value), subtitle: Text(label)),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.action,
    required this.onPressed,
  });

  final String message;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(message, style: TextStyle(color: colors.onErrorContainer)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onPressed, child: Text(action)),
          ],
        ),
      ),
    );
  }
}
