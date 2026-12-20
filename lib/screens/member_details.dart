import 'package:material_ui/material_ui.dart';

import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../theme.dart';
import 'format.dart';
import 'galette_card.dart';
import 'section.dart';

String dueLabel(AppLocalizations l10n, DueStatus due) => switch (due) {
  DueStatus.free => l10n.dueFree,
  DueStatus.upToDate => l10n.dueUpToDate,
  DueStatus.expired => l10n.dueExpired,
  DueStatus.none => l10n.dueNone,
};

/// What the card does not say. Missing values are left out, and so are
/// sections without any.
List<Widget> memberSections(
  BuildContext context,
  Member member, {
  Widget? membershipLink,
}) {
  final l10n = AppLocalizations.of(context);
  String? date(DateTime? value) =>
      value == null ? null : formatDate(context, value);
  List<Widget> section(
    String title,
    List<(String, String?)> rows, [
    Widget? link,
  ]) {
    final values = [
      for (final (label, value) in rows)
        if (value != null) SectionValue(label: label, value: value),
      ?link,
    ];
    return [if (values.isNotEmpty) Section(title: title, children: values)];
  }

  return [
    ...section(l10n.sectionMembership, [
      (l10n.number, member.number),
      (l10n.creationDate, date(member.creationDate)),
    ], membershipLink),
    ...section(l10n.sectionContact, [
      (l10n.email, member.email),
      (l10n.phone, member.phone),
      (l10n.mobilePhone, member.mobilePhone),
      (l10n.address, member.fullAddress),
    ]),
    ...section(l10n.sectionIdentity, [
      (l10n.companyName, member.companyName),
      (l10n.nickname, member.nickname),
      (l10n.login, member.login),
      (l10n.birthdate, date(member.birthdate)),
      (l10n.job, member.job),
    ]),
  ];
}

/// The membership card: name, status, and state of the dues.
class MemberCard extends StatelessWidget {
  const MemberCard({super.key, required this.member});

  final Member member;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final due = member.dueStatus(DateTime.now());
    final facts = [
      if (member.status case final status?) (l10n.status, status),
      if (due == DueStatus.upToDate)
        (l10n.validUntil, formatDate(context, member.dueDate!)),
      if (due == DueStatus.expired)
        (l10n.expiredSince, formatDate(context, member.dueDate!)),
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
                _Badge(label: dueLabel(l10n, due), late: due.isLate),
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
