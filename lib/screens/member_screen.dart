import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api/member.dart';
import '../l10n/app_localizations.dart';
import '../session/session.dart';
import 'member_details.dart';
import 'sign_out.dart';

/// A member of the list, as Galette sent it along with the others.
class MemberScreen extends StatefulWidget {
  const MemberScreen({super.key, required this.session, required this.member});

  final Session session;
  final Member member;

  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> with CloseOnceSignedOut {
  @override
  Session get session => widget.session;

  @override
  Widget build(BuildContext context) {
    final margin = max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).member)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(margin, 4, margin, 28),
        children: [
          MemberCard(member: widget.member),
          ...memberSections(context, widget.member),
        ],
      ),
    );
  }
}
