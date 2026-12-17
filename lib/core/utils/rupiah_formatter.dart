import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

abstract final class RupiahFormatter {
  static final NumberFormat _idDecimal = NumberFormat('#,##0', 'id_ID');

  /// Formats integer currency strictly without floating point arithmetic.
  /// Example: 200000 -> "Rp200.000", signed +60000 -> "+Rp60.000", -20000 -> "−Rp20.000"
  static String format(
    int amount, {
    bool signed = false,
    String currency = 'IDR',
  }) {
    final prefix = currency.toUpperCase() == 'IDR' ? 'Rp' : '${currency.toUpperCase()} ';
    final absFormatted = _idDecimal.format(amount.abs());
    if (amount < 0) {
      return '−$prefix$absFormatted';
    }
    if (signed && amount > 0) {
      return '+$prefix$absFormatted';
    }
    return '$prefix$absFormatted';
  }

  /// Formats bare thousands for input display: 200000 -> "200.000".
  static String formatDigits(int amount) {
    if (amount <= 0) return '';
    return _idDecimal.format(amount);
  }

  /// Parses integer rupiah safely from formatted text ("Rp200.000" or "200.000" -> 200000).
  static int? tryParseInt(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    return int.tryParse(digits);
  }
}

/// Formats numeric input cleanly with Indonesian dot thousand separators
/// while keeping integer-only digits.
class RupiahInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(text: '');
    }
    // Cap at 12 digits (max 999 billion rupiah) to prevent int overflow
    final trimmed = digits.length > 12 ? digits.substring(0, 12) : digits;
    final parsed = int.tryParse(trimmed);
    if (parsed == null) return oldValue;
    final formatted = RupiahFormatter.formatDigits(parsed);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

