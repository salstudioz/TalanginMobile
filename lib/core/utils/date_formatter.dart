import 'package:intl/intl.dart';

abstract final class DateFormatter {
  static String formatShortDate(DateTime date) {
    return DateFormat('d MMM yyyy', 'id_ID').format(date.toLocal());
  }

  static String formatCompactDate(DateTime date) {
    return DateFormat('d MMM', 'id_ID').format(date.toLocal());
  }

  static String formatDateTime(DateTime date) {
    return DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(date.toLocal());
  }
}

