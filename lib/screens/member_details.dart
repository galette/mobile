import 'package:material_ui/material_ui.dart';

import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../theme.dart';
import 'format.dart';
import 'galette_card.dart';
import 'links.dart';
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
  // a phone number is a button that dials it,
  Widget? phone(String label, String? number) {
    if (number == null) {
      return null;
    }
    final link = phoneLink(number);
    return SectionValue(
      label: label,
      value: number,
      icon: Icons.call_outlined,
      tapHint: l10n.call,
      onTap: link == null ? null : () => dial(context, link),
    );
  }

  // and an email address writes to it
  Widget? email(String? address) {
    if (address == null) {
      return null;
    }
    final link = mailLink(address);
    return SectionValue(
      label: l10n.email,
      value: address,
      icon: Icons.mail_outlined,
      tapHint: l10n.write,
      onTap: link == null ? null : () => write(context, link),
    );
  }

  Widget? value(String label, String? value) =>
      value == null ? null : SectionValue(label: label, value: value);
  List<Widget> section(String title, List<Widget?> rows, [Widget? link]) {
    final values = [...rows.nonNulls, ?link];
    return [if (values.isNotEmpty) Section(title: title, children: values)];
  }

  return [
    ...section(l10n.sectionMembership, [
      value(l10n.number, member.number),
      value(l10n.creationDate, date(member.creationDate)),
    ], membershipLink),
    ...section(l10n.sectionContact, [
      email(member.email),
      phone(l10n.phone, member.phone),
      phone(l10n.mobilePhone, member.mobilePhone),
      value(l10n.address, member.fullAddress),
    ]),
    ...section(l10n.sectionIdentity, [
      value(l10n.companyName, member.companyName),
      value(l10n.nickname, member.nickname),
      value(l10n.login, member.login),
      value(l10n.birthdate, date(member.birthdate)),
      value(l10n.job, member.job),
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

/// A member in a list: name, status and dues.
class MemberTile extends StatelessWidget {
  const MemberTile({super.key, required this.member, required this.onTap});

  final Member member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final due = member.dueStatus(DateTime.now());
    final status = member.status;
    return ListTile(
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
    );
  }
}
