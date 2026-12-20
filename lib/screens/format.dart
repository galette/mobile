import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

String _locale(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

String formatDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMMd(_locale(context)).format(date);

/// An amount, without any symbol when the [currency] is not known.
String formatAmount(BuildContext context, num amount, String? currency) =>
    (currency == null
            ? NumberFormat.decimalPatternDigits(
                locale: _locale(context),
                decimalDigits: 2,
              )
            : NumberFormat.simpleCurrency(
                locale: _locale(context),
                name: currency,
              ))
        .format(amount);
