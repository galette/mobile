import 'package:flutter_test/flutter_test.dart';
import 'package:galette/api/member.dart';

Member member(Map<String, dynamic> json) =>
    Member.fromJson({'id': 1, 'parent': null, ...json});

void main() {
  test('refuses a member without identifier', () {
    expect(() => Member.fromJson({}), throwsFormatException);
  });

  test('copes with hidden fields', () {
    final hidden = member({});
    expect(hidden.displayName, isNull);
    expect(hidden.fullAddress, isNull);
    expect(hidden.status, isNull);
    expect(hidden.active, isTrue);
    expect(hidden.dueStatus(DateTime(2026)), isNull);
  });

  test('prefers translated labels', () {
    final status = {'id': 4, 'label': 'Active member'};
    expect(member({'status': status}).status, 'Active member');
    expect(
      member({
        'status': {...status, 'translated_label': 'Membre actif'},
      }).status,
      'Membre actif',
    );
  });

  test('falls back on the company name', () {
    expect(member({'company_name': 'ACME'}).displayName, 'ACME');
  });

  test('builds the address', () {
    expect(
      member({
        'address': '1 rue Haute',
        'zipcode': '7000',
        'town': 'Mons',
        'region': '',
        'country': 'Belgique',
      }).fullAddress,
      '1 rue Haute\n7000 Mons\nBelgique',
    );
  });

  group('dueStatus', () {
    final now = DateTime(2026, 12, 18, 23, 30);
    for (final (json, expected) in [
      ({'due_free': true, 'due_date': null}, DueStatus.free),
      ({'due_free': false, 'due_date': null}, DueStatus.none),
      ({'due_date': '2026-12-17'}, DueStatus.expired),
      ({'due_date': '2026-12-18'}, DueStatus.upToDate),
      ({'due_date': '2027-01-01'}, DueStatus.upToDate),
    ]) {
      test('$json is ${expected.name}', () {
        expect(member(json).dueStatus(now), expected);
      });
    }
  });
}
