import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../session/app_lock.dart';
import '../session/device_auth.dart';
import '../session/session.dart';
import '../settings.dart';
import 'section.dart';
import 'sign_out.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.session,
    required this.settings,
    required this.lock,
  });

  final Session session;
  final Settings settings;
  final AppLock lock;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with CloseOnceSignedOut {
  // kept: still on screen while it closes, once signed out
  late final _address = widget.session.api?.credentials.baseUrl.toString();

  @override
  Session get session => widget.session;

  Future<void> _setLock(bool enabled) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String? message;
    try {
      final outcome = await widget.lock.setEnabled(
        enabled,
        title: enabled ? l10n.lock : l10n.lockDisable,
        reason: l10n.unlockReason,
        cancel: MaterialLocalizations.of(context).cancelButtonLabel,
      );
      message = switch (outcome) {
        AuthOutcome.unavailable => l10n.lockUnavailable,
        AuthOutcome.failed => l10n.authFailed,
        _ => null,
      };
    } on StorageException {
      message = l10n.errorStorage;
    }
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final margin = max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(margin, 0, margin, 28),
        children: [
          ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) => RadioGroup<ThemeMode>(
              groupValue: widget.settings.themeMode,
              onChanged: (mode) => widget.settings.setThemeMode(mode!),
              child: Section(
                title: l10n.sectionAppearance,
                children: [
                  for (final (mode, label) in [
                    (ThemeMode.system, l10n.themeSystem),
                    (ThemeMode.light, l10n.themeLight),
                    (ThemeMode.dark, l10n.themeDark),
                  ])
                    RadioListTile(value: mode, title: Text(label)),
                ],
              ),
            ),
          ),
          // only for those who may choose
          ListenableBuilder(
            listenable: Listenable.merge([widget.settings, widget.session]),
            builder: (context, _) => !widget.session.seesMembers
                ? const SizedBox.shrink()
                : RadioGroup<StartScreen>(
                    groupValue: widget.settings.start,
                    onChanged: (start) => widget.settings.setStart(start!),
                    child: Section(
                      title: l10n.sectionStart,
                      children: [
                        for (final (start, label) in [
                          (StartScreen.profile, l10n.myProfile),
                          (StartScreen.members, l10n.members),
                        ])
                          RadioListTile(value: start, title: Text(label)),
                      ],
                    ),
                  ),
          ),
          ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) => Section(
              title: l10n.sectionSecurity,
              children: [
                SwitchListTile(
                  value: widget.settings.lock,
                  onChanged: _setLock,
                  title: Text(l10n.lock),
                  subtitle: Text(l10n.lockHelp(AppLock.delay.inMinutes)),
                ),
              ],
            ),
          ),
          Section(
            title: l10n.sectionAccount,
            children: [
              if (_address case final address?)
                SectionValue(label: l10n.instanceUrl, value: address),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(l10n.signOut),
                onTap: () => signOut(context, widget.session),
              ),
            ],
          ),
          Section(
            title: l10n.sectionAbout,
            children: [
              SectionValue(label: l10n.version, value: appVersion),
              SectionValue(
                label: l10n.sourceCode,
                value: 'github.com/galette/mobile',
              ),
              ListTile(
                title: Text(l10n.licenses),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Galette',
                  applicationVersion: appVersion,
                  applicationLegalese: l10n.legalese,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
