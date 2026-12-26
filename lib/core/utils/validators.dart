/// Form validators with clear Bengali messages.
///
/// Each validator returns null when the value is valid, or the
/// Bengali error message to show under the field.
abstract final class Validators {
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  /// Required text field, for example a name.
  static String? required(String? value, {required String fieldName}) {
    if (value == null || value.trim().isEmpty) {
      return '$fieldName দিন';
    }
    return null;
  }

  /// Required, correctly formatted email address.
  static String? email(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'ইমেইল দিন';
    }
    if (!_emailPattern.hasMatch(trimmed)) {
      return 'সঠিক ইমেইল দিন';
    }
    return null;
  }

  /// Required password of at least 8 characters.
  static String? password(String? value) {
    if (value == null || value.isEmpty) {
      return 'পাসওয়ার্ড দিন';
    }
    if (value.length < 8) {
      return 'পাসওয়ার্ড কমপক্ষে ৮ অক্ষরের হতে হবে';
    }
    return null;
  }

  /// Confirmation must match the original password.
  static String? confirmPassword(String? value, {required String password}) {
    if (value == null || value.isEmpty) {
      return 'পাসওয়ার্ড আবার দিন';
    }
    if (value != password) {
      return 'পাসওয়ার্ড দুটি মিলছে না';
    }
    return null;
  }
}
