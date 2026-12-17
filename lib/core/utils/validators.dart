abstract final class Validators {
  static final RegExp _usernameRegex = RegExp(r'^[a-z0-9_]{3,24}$');
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static bool isEmail(String raw) => _emailRegex.hasMatch(raw.trim());

  static String? validateEmail(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return 'Email wajib diisi.';
    if (!_emailRegex.hasMatch(value)) return 'Format email tidak valid.';
    return null;
  }

  static String? validateEmailOrUsername(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return 'Email atau username wajib diisi.';
    if (!value.startsWith('@') && value.contains('@')) {
      return validateEmail(value);
    }
    return validateUsername(value);
  }

  static String? validatePassword(String? raw) {
    final value = raw ?? '';
    if (value.length < 6) return 'Kata sandi minimal 6 karakter.';
    return null;
  }

  static String? validateUsername(String? raw) {
    var value = (raw ?? '').trim().toLowerCase();
    if (value.startsWith('@')) value = value.substring(1);
    if (value.isEmpty) return 'Username wajib diisi.';
    if (!_usernameRegex.hasMatch(value)) {
      return 'Gunakan 3–24 huruf kecil, angka, atau garis bawah (_).';
    }
    return null;
  }

  static String? validateDisplayName(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return 'Nama tampilan wajib diisi.';
    if (value.length < 2) return 'Nama minimal 2 karakter.';
    return null;
  }

  static String? validateRequiredText(String? raw, String fieldName) {
    if ((raw?.trim() ?? '').isEmpty) return '$fieldName wajib diisi.';
    return null;
  }
}

