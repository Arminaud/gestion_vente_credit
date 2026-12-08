import "package:intl/intl.dart";

/// Utilitaires de formatage monétaire (Ariary) et calcul des jours ouvrés.
class CurrencyDateUtils {
  CurrencyDateUtils._();

  static final NumberFormat _ariaryFormat = NumberFormat("#,##0", "fr_FR");

  /// Formate un montant en Ariary : "1 250 000 Ar"
  static String formatAriary(double amount) {
    return "${_ariaryFormat.format(amount.round())} Ar";
  }

  /// Liste des jours fériés à Madagascar (à enrichir selon les besoins).
  /// Format : 'MM-DD' (année indépendante pour les fêtes fixes).
  static const List<String> fixedHolidays = [
    "01-01", // Nouvel An
    "03-29", // Commémoration des Martyrs
    "05-01", // Fête du Travail
    "06-26", // Fête Nationale
    "08-15", // Assomption
    "11-01", // Toussaint
    "12-25", // Noël
  ];

  /// Vérifie si une date est un jour férié (fixes + Pâques calculée approximative).
  static bool isHoliday(DateTime date) {
    final mmdd = "${date.month.toString().padLeft(2, "0")}-${date.day.toString().padLeft(2, "0")}";
    if (fixedHolidays.contains(mmdd)) return true;

    // Lundi de Pâques (approximation simple, peut être affinée)
    final easter = _calculateEaster(date.year);
    final easterMonday = easter.add(const Duration(days: 1));
    if (date.year == easterMonday.year &&
        date.month == easterMonday.month &&
        date.day == easterMonday.day) {
      return true;
    }
    return false;
  }

  /// Calcul approximatif de Pâques (algorithme de Meeus/Jones/Butcher simplifié).
  static DateTime _calculateEaster(int year) {
    final a = year % 19;
    final b = year ~/ 100;
    final c = year % 100;
    final d = b ~/ 4;
    final e = b % 4;
    final f = (b + 8) ~/ 25;
    final g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30;
    final i = c ~/ 4;
    final k = c % 4;
    final l = (32 + 2 * e + 2 * i - h - k) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final month = (h + l - 7 * m + 114) ~/ 31;
    final day = ((h + l - 7 * m + 114) % 31) + 1;
    return DateTime(year, month, day);
  }

  /// Calcule la date de fin en comptant [durationDays] jours ouvrés
  /// à partir de [startDate] (inclus). Ignore les dimanches et jours fériés.
  static DateTime calculateEndDate(DateTime startDate, int durationDays) {
    if (durationDays <= 0) return startDate;

    var current = DateTime(startDate.year, startDate.month, startDate.day);
    var counted = 0;

    // Si le jour de départ est déjà ouvré, on le compte.
    while (counted < durationDays) {
      if (current.weekday != DateTime.sunday && !isHoliday(current)) {
        counted++;
        if (counted == durationDays) break;
      }
      current = current.add(const Duration(days: 1));
    }
    return current;
  }

  /// Nombre de jours ouvrés entre deux dates (inclusif).
  static int countWorkingDays(DateTime start, DateTime end) {
    var count = 0;
    var current = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);

    while (!current.isAfter(last)) {
      if (current.weekday != DateTime.sunday && !isHoliday(current)) {
        count++;
      }
      current = current.add(const Duration(days: 1));
    }
    return count;
  }

  /// Parse une date ISO (YYYY-MM-DD) en DateTime local.
  static DateTime parseIsoDate(String iso) {
    final parts = iso.split("-");
    return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
  }

  /// Formate une DateTime en ISO date (YYYY-MM-DD).
  static String toIsoDate(DateTime date) {
    return "${date.year.toString().padLeft(4, "0")}-"
        "${date.month.toString().padLeft(2, "0")}-"
        "${date.day.toString().padLeft(2, "0")}";
  }

  static String formatDateFr(String isoDate) {
    final parts = isoDate.split("-");
    if (parts.length == 3) {
      final year = parts[0];
      final month = parts[1].padLeft(2, "0");
      final day = parts[2].padLeft(2, "0");
      return "$day/$month/$year";
    }

    final dt = DateTime.tryParse(isoDate);
    if (dt == null) return isoDate;
    final d = dt.day.toString().padLeft(2, "0");
    final m = dt.month.toString().padLeft(2, "0");
    return "$d/$m/${dt.year}";
  }
}
