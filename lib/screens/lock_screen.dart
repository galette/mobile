import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../session/app_lock.dart';
import '../session/device_auth.dart';
import '../session/session.dart';
import 'galette_card.dart';
import 'sign_out.dart';

/// Puts the lock screen over every other one, which stay as they were left.
class LockGate extends StatelessWidget {
  const LockGate({
    super.key,
    required this.lock,
    required this.session,
    required this.child,
  });

  final AppLock lock;
  final Session session;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        final hidden = lock.locked || lock.covered;
        return Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: hidden,
              child: ExcludeFocus(
                excluding: hidden,
                child: TickerMode(enabled: !hidden, child: child),
              ),
            ),
            if (lock.locked)
              LockScreen(lock: lock, session: session)
            else if (lock.covered)
              const Scaffold(body: Center(child: _Logo())),
          ],
        );
      },
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.lock, required this.session});

  final AppLock lock;
  final Session session;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  late final AppLifecycleListener _lifecycle;
  AuthOutcome? _outcome;
  bool _asking = false;

  /// Ask by itself once per visit: closing the question must not bring it back.
  bool _askOnResume = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onShow: () => _askOnResume = !_asking,
      onResume: _onResume,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // the system cannot ask before the application is on screen
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _onResume();
      }
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _onResume() {
    if (mounted && _askOnResume) {
      _unlock();
    }
  }

  Future<void> _unlock() async {
    if (_asking) {
      return;
    }
    _askOnResume = false;
    _asking = true;
    final l10n = AppLocalizations.of(context);
    final outcome = await widget.lock.unlock(
      title: l10n.unlockTitle,
      reason: l10n.unlockReason,
      cancel: MaterialLocalizations.of(context).cancelButtonLabel,
    );
    _asking = false;
    if (mounted) {
      setState(() => _outcome = outcome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final message = switch (_outcome) {
      AuthOutcome.unavailable => l10n.unlockUnavailable,
      AuthOutcome.failed => l10n.unlockFailed,
      _ => null,
    };
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: theme.brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Container(
                padding: const EdgeInsets.all(24),
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Logo(),
                    const SizedBox(height: 36),
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.lockedTitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          message,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _unlock,
                      icon: const Icon(Icons.lock_open),
                      label: Text(l10n.unlock),
                    ),
                    // the only way out once the device has no lock any more
                    if (_outcome == AuthOutcome.unavailable) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => signOut(context, widget.session),
                        child: Text(l10n.signOut),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: GaletteCard.height,
      padding: const EdgeInsets.all(36),
      decoration: GaletteCard.decoration(Theme.of(context).brightness),
      child: const Image(
        image: AssetImage('assets/logo.png'),
        semanticLabel: 'Galette',
      ),
    );
  }
}
