import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../api/galette_api.dart';
import '../api/oauth.dart';
import '../l10n/app_localizations.dart';
import '../session/browser.dart';
import '../session/session.dart';
import 'error_message.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});

  final Session session;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _token = TextEditingController();
  bool _useToken = false;
  bool _showToken = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Uri? _parseUrl(String value) =>
      parseInstanceUrl(value, allowHttp: kDebugMode);

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    String? error;
    try {
      final url = _parseUrl(_url.text)!;
      await (_useToken
          ? widget.session.signIn(
              Credentials(baseUrl: url, token: _token.text.trim()),
            )
          : widget.session.signInWithBrowser(url));
    } on ApiException catch (e) {
      error = !_useToken && e.error == ApiError.unauthorized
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
      appBar: AppBar(title: Text(l10n.loginTitle)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      key: const Key('url'),
                      controller: _url,
                      enabled: !_busy,
                      keyboardType: TextInputType.url,
                      textInputAction: _useToken
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onFieldSubmitted: _useToken ? null : (_) => _submit(),
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: l10n.instanceUrl,
                        hintText: l10n.instanceUrlHint,
                        errorMaxLines: 3,
                        border: const OutlineInputBorder(),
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
                    if (_useToken) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('token'),
                        controller: _token,
                        enabled: !_busy,
                        obscureText: !_showToken,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: l10n.apiToken,
                          helperText: l10n.apiTokenHelp,
                          helperMaxLines: 3,
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _showToken
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            tooltip: _showToken
                                ? l10n.hideToken
                                : l10n.showToken,
                            onPressed: () =>
                                setState(() => _showToken = !_showToken),
                          ),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? l10n.fieldRequired
                            : null,
                      ),
                    ],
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
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.signIn),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _useToken = !_useToken;
                              _error = null;
                            }),
                      child: Text(_useToken ? l10n.useBrowser : l10n.useToken),
                    ),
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
