/// Read the fields of an object sent by the API, any of them may be missing.
extension JsonFields on Map<String, dynamic> {
  String? string(String key) {
    final value = this[key];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  /// Label of an entry of a list, such as a status, in the language the member
  /// has chosen in Galette. Older versions only send the original one.
  String? label(String key) => switch (this[key]) {
    final Map<String, dynamic> value =>
      value.string('translated_label') ?? value.string('label'),
    _ => null,
  };

  DateTime? date(String key) => DateTime.tryParse(string(key) ?? '');
}
