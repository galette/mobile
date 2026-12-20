import 'json_fields.dart';

enum ContributionKind { membership, donation }

/// A membership fee or a donation, as sent by the API.
class Contribution {
  const Contribution._(this._json);

  factory Contribution.fromJson(Map<String, dynamic> json) {
    if (json['id'] is! int) {
      throw const FormatException('Contribution without identifier');
    }
    return Contribution._(json);
  }

  final Map<String, dynamic> _json;

  int get id => _json['id'] as int;

  /// Null for a kind this version does not know.
  ContributionKind? get kind =>
      ContributionKind.values.asNameMap()[_json['kind']];

  /// As typed in Galette, not translated.
  String? get type => _json.label('type');

  num? get amount => switch (_json['amount']) {
    final num amount => amount,
    _ => null,
  };

  /// ISO 4217 code, null when the instance has none.
  String? get currency => _json.string('currency');

  int? get paymentTypeId => switch (_json['payment_type']) {
    {'id': final int id} => id,
    _ => null,
  };

  /// As typed in Galette, not translated.
  String? get paymentType => _json.label('payment_type');

  /// When it was recorded.
  DateTime? get date => _json.date('date');
  DateTime? get beginDate => _json.date('begin_date');

  /// Null for donations.
  DateTime? get endDate => _json.date('end_date');
}
