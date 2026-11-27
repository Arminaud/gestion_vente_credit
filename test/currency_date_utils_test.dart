import "package:flutter_test/flutter_test.dart";
import "package:gestion_vente_credit/core/utils/currency_date_utils.dart";

void main() {
  group("CurrencyDateUtils", () {
    test("formatAriary formats correctly", () {
      expect(CurrencyDateUtils.formatAriary(1250000), contains("1"));
      expect(CurrencyDateUtils.formatAriary(1250000), contains("Ar"));
    });

    test("toIsoDate and parseIsoDate round-trip", () {
      final date = DateTime(2025, 3, 15);
      final iso = CurrencyDateUtils.toIsoDate(date);
      expect(iso, "2025-03-15");
      final parsed = CurrencyDateUtils.parseIsoDate(iso);
      expect(parsed.year, 2025);
      expect(parsed.month, 3);
      expect(parsed.day, 15);
    });

    test("calculateEndDate skips Sundays", () {
      // Start on a Monday 2025-01-06
      final start = DateTime(2025, 1, 6);
      // 5 working days → should land on Friday 2025-01-10
      final end = CurrencyDateUtils.calculateEndDate(start, 5);
      expect(end.year, 2025);
      expect(end.month, 1);
      expect(end.day, 10);
      expect(end.weekday, DateTime.friday);
    });

    test("calculateEndDate skips Sunday when starting near weekend", () {
      // Start Friday 2025-01-10, 3 working days → Mon 13, Tue 14, Wed 15
      final start = DateTime(2025, 1, 10);
      final end = CurrencyDateUtils.calculateEndDate(start, 3);
      expect(end.day, 15);
      expect(end.weekday, DateTime.wednesday);
    });

    test("isHoliday detects New Year", () {
      expect(CurrencyDateUtils.isHoliday(DateTime(2025, 1, 1)), true);
      expect(CurrencyDateUtils.isHoliday(DateTime(2025, 1, 2)), false);
    });
  });
}
