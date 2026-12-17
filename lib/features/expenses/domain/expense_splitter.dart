import '../../../core/errors/app_exception.dart';

/// Pure integer currency splitting domain logic.
/// Never uses floating point; all amounts are exact integer rupiah.
abstract final class ExpenseSplitter {
  /// Splits [amount] equally among [participantIds].
  /// Any remainder rupiah is distributed +1 deterministically after sorting IDs
  /// (e.g. Rp100 split among 3 people -> 34, 33, 33).
  static Map<String, int> splitEqually({
    required int amount,
    required List<String> participantIds,
  }) {
    if (amount <= 0) {
      throw const ValidationException('Nominal pengeluaran harus lebih dari Rp0.');
    }
    final uniqueIds = participantIds.toSet().toList()..sort();
    if (uniqueIds.isEmpty) {
      throw const ValidationException(
        'Pilih minimal satu anggota yang menanggung pengeluaran.',
      );
    }

    final count = uniqueIds.length;
    final baseShare = amount ~/ count;
    final remainder = amount % count;

    final result = <String, int>{};
    for (var i = 0; i < count; i++) {
      result[uniqueIds[i]] = baseShare + (i < remainder ? 1 : 0);
    }
    assert(result.values.fold<int>(0, (a, b) => a + b) == amount);
    return result;
  }

  /// Validates and normalizes custom integer shares.
  /// Ensures every share is non-negative, at least one participant has > 0,
  /// and the sum of all shares equals [amount].
  static Map<String, int> validateCustomShares({
    required int amount,
    required Map<String, int> sharesByMember,
  }) {
    if (amount <= 0) {
      throw const ValidationException('Nominal pengeluaran harus lebih dari Rp0.');
    }

    final nonZero = <String, int>{};
    var sum = 0;
    for (final entry in sharesByMember.entries) {
      if (entry.value < 0) {
        throw const ValidationException('Bagian nominal tidak boleh negatif.');
      }
      sum += entry.value;
      if (entry.value > 0) {
        nonZero[entry.key] = entry.value;
      }
    }

    if (nonZero.isEmpty) {
      throw const ValidationException(
        'Pilih minimal satu peserta dengan nominal lebih dari Rp0.',
      );
    }
    if (sum != amount) {
      throw ValidationException(
        'Total pembagian ($sum) harus sama dengan nominal pengeluaran ($amount).',
      );
    }
    return nonZero;
  }
}

