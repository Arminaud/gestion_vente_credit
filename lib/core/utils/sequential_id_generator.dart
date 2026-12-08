import "package:sqflite/sqflite.dart";
import "../database/app_database.dart";

/// Générateur d'identifiants séquentiels alignés sur les formats Google Sheets :
/// - Clients : C-001, C-002, ...
/// - Produits : P-001, P-002, ... (ou PACK-001, PACK-002, ...)
/// - Ventes : V-001, V-002, ...
/// - Achats : ACH-001, ACH-002, ...
/// - Mouvements de caisse : MVT-001, MVT-002, ...
/// - Mouvements de stock internes : STK-001, STK-002, ...
/// - Paiements : PAY-001, PAY-002, ...
class SequentialIdGenerator {
  static Future<String> nextClientId({Database? db}) async {
    return _nextPrefixedId(
      db: db,
      table: "clients",
      prefix: "C-",
      minDigits: 3,
    );
  }

  static Future<String> nextProductId({
    required bool isPack,
    Database? db,
  }) async {
    return _nextPrefixedId(
      db: db,
      table: "products",
      prefix: isPack ? "PACK-" : "P-",
      minDigits: 3,
    );
  }

  static Future<String> nextSaleId({Database? db}) async {
    return _nextPrefixedId(
      db: db,
      table: "sales",
      prefix: "V-",
      minDigits: 3,
    );
  }

  static Future<String> nextPurchaseId({Database? db}) async {
    return _nextPrefixedId(
      db: db,
      table: "stock_movements",
      prefix: "ACH-",
      minDigits: 3,
    );
  }

  static Future<String> nextStockMovementId({Database? db}) async {
    return _nextPrefixedId(
      db: db,
      table: "stock_movements",
      prefix: "STK-",
      minDigits: 3,
    );
  }

  static Future<String> nextCashTransactionId({
    Database? db,
    int offset = 0,
  }) async {
    return _nextPrefixedId(
      db: db,
      table: "cash_journal",
      prefix: "MVT-",
      minDigits: 3,
      offset: offset,
    );
  }

  static Future<String> nextPaymentId({Database? db}) async {
    return _nextPrefixedId(
      db: db,
      table: "daily_payments",
      prefix: "PAY-",
      minDigits: 3,
    );
  }

  static Future<String> _nextPrefixedId({
    Database? db,
    required String table,
    required String prefix,
    int minDigits = 3,
    int offset = 0,
  }) async {
    final database = db ?? await AppDatabase.instance;
    final rows = await database.query(
      table,
      columns: ["id"],
      where: "id LIKE ?",
      whereArgs: ["$prefix%"],
    );

    final regex = RegExp("^${RegExp.escape(prefix)}(\\d+)\$", caseSensitive: false);
    int maxNum = 0;

    for (final row in rows) {
      final id = (row["id"] ?? "").toString().trim();
      final match = regex.firstMatch(id);
      if (match != null) {
        final numVal = int.tryParse(match.group(1) ?? "") ?? 0;
        if (numVal > maxNum) {
          maxNum = numVal;
        }
      }
    }

    final nextNum = maxNum + 1 + offset;
    final formatted = nextNum.toString().padLeft(minDigits, "0");
    return "$prefix$formatted";
  }
}
