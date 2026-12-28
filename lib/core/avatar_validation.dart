/// Profile picture rules: image files only, at most ~5 MB.
/// Returns a Bengali error message, or null when acceptable.
abstract final class AvatarValidation {
  static const int maxBytes = 5 * 1024 * 1024;
  static const Set<String> allowedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  static String? validate({required int byteCount, required String extension}) {
    final ext = extension.toLowerCase().replaceAll('.', '');
    if (!allowedExtensions.contains(ext)) {
      return 'শুধু ছবি দেওয়া যাবে (JPG, PNG বা WEBP)।';
    }
    if (byteCount <= 0) {
      return 'ছবিটা পড়া যায়নি। অন্য ছবি বেছে নিন।';
    }
    if (byteCount > maxBytes) {
      return 'ছবি ৫ MB-এর বেশি বড়। ছোট ছবি বেছে নিন।';
    }
    return null;
  }
}
