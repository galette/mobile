import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api/contribution.dart';
import '../api/galette_api.dart';
import '../l10n/app_localizations.dart';
import '../session/session.dart';
import 'error_card.dart';
import 'format.dart';
import 'sign_out.dart';

/// The membership fees and donations of the member, most recent first.
class ContributionsScreen extends StatefulWidget {
  const ContributionsScreen({super.key, required this.session});

  final Session session;

  @override
  State<ContributionsScreen> createState() => _ContributionsScreenState();
}

class _ContributionsScreenState extends State<ContributionsScreen>
    with CloseOnceSignedOut {
  List<Contribution>? _contributions;
  ApiError? _error;
  Future<void>? _loading;

  @override
  Session get session => widget.session;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // one at a time: an older answer must not replace a newer one
  Future<void> _load() =>
      _loading ??= _refresh().whenComplete(() => _loading = null);

  Future<void> _refresh() async {
    var contributions = _contributions;
    ApiError? error;
    try {
      contributions = await session.getContributions();
    } on ApiException catch (e) {
      error = e.error;
      // access withdrawn: they must not be shown any longer
      if (error == ApiError.unauthorized || error == ApiError.forbidden) {
        contributions = null;
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _contributions = contributions;
      _error = error;
    });
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final contributions = _contributions;
    final error = _error;
    final margin = max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.myContributions)),
      body: contributions == null && error == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(margin, 4, margin, 28),
                children: [
                  if (error != null) ...[
                    ErrorCard(
                      error: error,
                      hasData: contributions != null,
                      onRetry: _retry,
                      onSignInAgain: () => signOut(context, session),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (contributions != null && contributions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Text(
                        l10n.contributionsNone,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final contribution in contributions ?? <Contribution>[])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ContributionCard(contribution),
                    ),
                ],
              ),
            ),
    );
  }
}

class _ContributionCard extends StatelessWidget {
  const _ContributionCard(this.contribution);

  final Contribution contribution;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final muted = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 15,
      height: 1.45,
    );
    const strong = TextStyle(fontSize: 18, fontWeight: FontWeight.bold);
    final kind = switch (contribution.kind) {
      ContributionKind.membership => l10n.kindMembership,
      ContributionKind.donation => l10n.kindDonation,
      null => null,
    };
    final type = contribution.type;
    final amount = contribution.amount;
    final begin = contribution.beginDate;
    final end = contribution.endDate;
    final recorded = contribution.date;
    final payment = [
      ?_paymentType(l10n),
      if (recorded != null) formatDate(context, recorded),
    ].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // an amount too long to sit beside the title goes below
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 20,
                children: [
                  Text(kind ?? type ?? l10n.contribution, style: strong),
                  if (amount != null)
                    Text(
                      formatAmount(context, amount, contribution.currency),
                      style: strong,
                    ),
                ],
              ),
              if (kind != null && type != null) Text(type, style: muted),
              if (begin != null && end != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    l10n.period(
                      formatDate(context, begin),
                      formatDate(context, end),
                    ),
                    style: const TextStyle(fontSize: 16, height: 1.36),
                  ),
                ),
              if (payment.isNotEmpty) Text(payment, style: muted),
            ],
          ),
        ),
      ),
    );
  }

  /// Galette has the same identifiers everywhere for its own payment types.
  String? _paymentType(AppLocalizations l10n) =>
      switch (contribution.paymentTypeId) {
        1 => l10n.paymentCash,
        2 => l10n.paymentCard,
        3 => l10n.paymentCheck,
        4 => l10n.paymentTransfer,
        6 => l10n.paymentOther,
        7 => l10n.paymentSchedule,
        _ => contribution.paymentType,
      };
}
