/// Form validators with clear Bengali messages.
///
/// Each validator returns null when the value is valid, or the
/// Bengali error message to show under the field.
abstract final class Validators {
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  static final RegExp _messCodePattern = RegExp(r'^[A-Za-z0-9-]{4,12}$');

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
      return 'পাসওয়ার্ড কমপক্ষে 8 অক্ষরের হতে হবে';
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

  /// Required mess name.
  static String? messName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'মেসের নাম দিন';
    }
    return null;
  }

  /// Mess invitation code: 4-12 letters, digits or hyphens.
  ///
  /// Format only; whether the code exists is checked by the
  /// backend when Supabase is connected.
  static String? messCode(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'মেস কোড দিন';
    }
    if (!_messCodePattern.hasMatch(trimmed)) {
      return 'সঠিক মেস কোড দিন';
    }
    return null;
  }
}
