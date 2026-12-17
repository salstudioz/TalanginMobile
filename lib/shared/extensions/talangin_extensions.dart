import '../../core/utils/rupiah_formatter.dart';

extension IntCurrencyX on int {
  String toRupiah({bool signed = false, String currency = 'IDR'}) {
    return RupiahFormatter.format(this, signed: signed, currency: currency);
  }
}

extension StringX on String {
  String get normalizedUsername {
    var clean = trim().toLowerCase();
    if (clean.startsWith('@')) {
      clean = clean.substring(1);
    }
    return clean;
  }

  String get asHandle => startsWith('@') ? this : '@$this';

  String get initials {
    final parts = trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

