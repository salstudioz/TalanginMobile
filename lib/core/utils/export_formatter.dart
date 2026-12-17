import '../../features/balances/models/balance_models.dart';
import '../../features/expenses/models/expense_models.dart';
import '../../features/groups/models/group_models.dart';
import '../../features/settlements/models/settlement_models.dart';
import 'date_formatter.dart';
import 'rupiah_formatter.dart';

/// Builds a plain-text ledger summary or CSV export of a group's expenses & balances.
abstract final class ExportFormatter {
  static String buildLedgerSummary({
    required GroupModel group,
    required GroupBalanceSummary summary,
    required List<ExpenseWithShares> expenses,
    required List<SettlementModel> settlements,
    required Map<String, String> memberNames,
  }) {
    final buf = StringBuffer();
    buf.writeln('talangin. — Ringkasan ${group.name}');
    buf.writeln('Dicetak: ${DateFormatter.formatDateTime(DateTime.now())}');
    buf.writeln('Total pengeluaran: ${RupiahFormatter.format(summary.totalGroupExpense, currency: group.currency)}');
    buf.writeln('');
    buf.writeln('SALDO ANGGOTA');
    for (final m in summary.memberBalances) {
      buf.writeln(
        '- ${m.displayName} (@${m.username}): '
        'Dibayar ${RupiahFormatter.format(m.totalPaid, currency: group.currency)}, '
        'Tanggungan ${RupiahFormatter.format(m.totalShare, currency: group.currency)}, '
        'Saldo ${RupiahFormatter.format(m.netBalance, signed: true, currency: group.currency)}',
      );
    }
    buf.writeln('');
    buf.writeln('REKOMENDASI TRANSFER');
    if (summary.recommendedTransfers.isEmpty) {
      buf.writeln('- Semua saldo seimbang (Rp0).');
    } else {
      for (final t in summary.recommendedTransfers) {
        buf.writeln(
          '- ${t.fromDisplayName} -> ${t.toDisplayName}: '
          '${RupiahFormatter.format(t.amount, currency: group.currency)}',
        );
      }
    }
    buf.writeln('');
    buf.writeln('DAFTAR PENGELUARAN (${expenses.length})');
    for (final item in expenses) {
      final payer = memberNames[item.expense.paidBy] ?? item.expense.paidBy;
      buf.writeln(
        '- ${DateFormatter.formatCompactDate(item.expense.date)} | '
        '${item.expense.title} | '
        '${RupiahFormatter.format(item.expense.amount, currency: group.currency)} '
        '(Dibayar: $payer)',
      );
    }
    if (settlements.isNotEmpty) {
      buf.writeln('');
      buf.writeln('RIWAYAT PELUNASAN (${settlements.length})');
      for (final s in settlements) {
        final from = memberNames[s.fromMember] ?? s.fromMember;
        final to = memberNames[s.toMember] ?? s.toMember;
        buf.writeln(
          '- $from -> $to: '
          '${RupiahFormatter.format(s.paidAmount, currency: group.currency)} / '
          '${RupiahFormatter.format(s.amount, currency: group.currency)} '
          '[${s.status.label}]',
        );
      }
    }
    return buf.toString().trimRight();
  }

  static String buildExpensesCsv({
    required GroupModel group,
    required List<ExpenseWithShares> expenses,
    required Map<String, String> memberNames,
  }) {
    final buf = StringBuffer();
    buf.writeln('tanggal,judul,nominal_idr,dibayar_oleh,metode,peserta,catatan');
    for (final item in expenses) {
      final e = item.expense;
      final payer = memberNames[e.paidBy] ?? e.paidBy;
      final participants = item.shares
          .map((s) => '${memberNames[s.memberId] ?? s.memberId}:${s.shareAmount}')
          .join('; ');
      buf.writeln([
        e.date.toIso8601String().split('T').first,
        _csvCell(e.title),
        e.amount.toString(),
        _csvCell(payer),
        e.splitMethod.value,
        _csvCell(participants),
        _csvCell(e.note ?? ''),
      ].join(','));
    }
    return buf.toString();
  }

  static String _csvCell(String raw) {
    final escaped = raw.replaceAll('"', '""');
    return '"$escaped"';
  }
}

