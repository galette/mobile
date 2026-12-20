import 'json_fields.dart';

/// State of a membership, computed from the fields sent by the API.
enum DueStatus {
  free,
  upToDate,
  expired,
  none;

  bool get isLate => this == expired || this == none;
}

/// A member, as sent by the API.
///
/// Galette only sends the fields the token owner is allowed to see: any of
/// them but [id] may be missing.
class Member {
  const Member._(this._json);

  factory Member.fromJson(Map<String, dynamic> json) {
    if (json['id'] is! int) {
      throw const FormatException('Member without identifier');
    }
    return Member._(json);
  }

  final Map<String, dynamic> _json;

  Map<String, dynamic> toJson() => _json;

  int get id => _json['id'] as int;
  String? get number => _json.string('number');
  String? get status => _json.label('status');
  String? get name => _json.string('name');
  String? get surname => _json.string('surname');
  String? get companyName => _json.string('company_name');
  String? get nickname => _json.string('nickname');
  String? get job => _json.string('job');
  String? get email => _json.string('email');
  String? get phone => _json.string('phone');
  String? get mobilePhone => _json.string('gsm');
  String? get login => _json.string('login');
  DateTime? get birthdate => _json.date('birthdate');
  DateTime? get creationDate => _json.date('creation_date');
  DateTime? get dueDate => _json.date('due_date');

  /// Only false when Galette says so: the field may not be visible.
  bool get active => _json['active'] != false;

  /// First name then last name, or company name; null when none is visible.
  String? get displayName {
    final fullName = [surname, name].nonNulls.join(' ');
    return fullName.isNotEmpty ? fullName : companyName;
  }

  /// Last name first, as lists are sorted.
  String? get sortedName {
    final fullName = [name, surname].nonNulls.join(' ');
    return fullName.isNotEmpty ? fullName : companyName;
  }

  /// Postal address, one element per line; null when there is none.
  String? get fullAddress {
    final town = [
      _json.string('zipcode'),
      _json.string('town'),
    ].nonNulls.join(' ');
    final lines = [
      _json.string('address'),
      if (town.isNotEmpty) town,
      _json.string('region'),
      _json.string('country'),
    ].nonNulls;
    return lines.isEmpty ? null : lines.join('\n');
  }

  /// Null when the token owner is not allowed to see the due date.
  DueStatus? dueStatus(DateTime now) {
    if (_json['due_free'] == true) {
      return DueStatus.free;
    }
    if (!_json.containsKey('due_date')) {
      return null;
    }
    final due = dueDate;
    if (due == null) {
      return DueStatus.none;
    }
    // the membership is still valid on its last day
    final today = DateTime(now.year, now.month, now.day);
    return due.isBefore(today) ? DueStatus.expired : DueStatus.upToDate;
  }
}
