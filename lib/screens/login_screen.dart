import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/galette_api.dart';
import '../api/oauth.dart';
import '../l10n/app_localizations.dart';
import '../session/browser.dart';
import '../session/session.dart';
import 'error_message.dart';
import 'galette_card.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});

  final Session session;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  // the last one used: signing in again must not require typing it
  late final _url = TextEditingController(
    text: widget.session.lastAddress?.toString(),
  );
  bool _busy = false;
  String? _error;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // the answer may come once this screen is already there
    _lifecycle = AppLifecycleListener(onResume: _resume);
    _resume();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _url.dispose();
    super.dispose();
  }

  Uri? _parseUrl(String value) =>
      parseInstanceUrl(value, allowHttp: kDebugMode);

  /// Go on with a sign-in interrupted by the system closing the application.
  Future<void> _resume() async {
    // the browser opened by this screen answers by itself
    if (_busy) {
      return;
    }
    final answer = await widget.session.takeLateAnswer();
    if (answer != null && mounted && !_busy) {
      await _signIn(() => widget.session.resumeSignIn(answer));
    }
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    final url = _parseUrl(_url.text)!;
    await _signIn(() => widget.session.signInWithBrowser(url));
  }

  Future<void> _signIn(Future<void> Function() action) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });

    String? error;
    try {
      await action();
    } on ApiException catch (e) {
      error = e.error == ApiError.unauthorized
          ? l10n.errorSignIn
          : errorMessage(l10n, e.error);
    } on StorageException {
      error = l10n.errorStorage;
    } on OAuthUnavailable {
      error = l10n.errorOAuthUnavailable;
    } on AuthorizationRefused {
      error = l10n.errorRefused;
    } on BrowserException {
      error = l10n.errorBrowser;
    } on BrowserCancelled {
      // the user knows
    } catch (_) {
      // whatever happened, the form must be usable again
      error = l10n.errorSignIn;
    }
    // once signed in, this screen has been replaced
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: theme.brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: SafeArea(
          child: SingleChildScrollView(
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(24),
                constraints: const BoxConstraints(maxWidth: 480),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: GaletteCard.height,
                        padding: const EdgeInsets.all(36),
                        decoration: GaletteCard.decoration(theme.brightness),
                        child: const Image(
                          image: AssetImage('assets/logo.png'),
                          semanticLabel: 'Galette',
                        ),
                      ),
                      const SizedBox(height: 36),
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.loginTitle,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const Key('url'),
                        controller: _url,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: l10n.instanceUrl,
                          hintText: l10n.instanceUrlHint,
                          errorMaxLines: 3,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return l10n.fieldRequired;
                          }
                          return _parseUrl(value) == null
                              ? l10n.invalidUrl
                              : null;
                        },
                      ),
                      if (_error case final error?) ...[
                        const SizedBox(height: 16),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            error,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: l10n.loading,
                                ),
                              )
                            : Text(l10n.signIn),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
