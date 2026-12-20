import '../api/galette_api.dart';
import '../l10n/app_localizations.dart';

String errorMessage(AppLocalizations l10n, ApiError error) => switch (error) {
  ApiError.network => l10n.errorNetwork,
  ApiError.unauthorized => l10n.errorUnauthorized,
  ApiError.forbidden => l10n.errorForbidden,
  ApiError.disabled => l10n.errorDisabled,
  ApiError.unavailable => l10n.errorUnavailable,
  ApiError.throttled => l10n.errorThrottled,
  ApiError.server => l10n.errorServer,
};
