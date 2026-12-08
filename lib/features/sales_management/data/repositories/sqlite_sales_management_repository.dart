import "package:sqflite/sqflite.dart";
import "../../../../core/database/app_database.dart";
import "../../domain/entities/product.dart";
import "../../domain/entities/client.dart";
import "../../domain/entities/sale.dart";
import "../../domain/entities/daily_payment.dart";
import "../../domain/entities/cash_transaction.dart";
import "../../domain/entities/stock_movement.dart";
import "../../domain/repositories/sales_management_repository.dart";
import "../models/sqlite_models.dart";

/// Implémentation SQLite du repository.
class SqliteSalesManagementRepository implements SalesManagementRepository {
  Future<Database> get _db => AppDatabase.instance;

  // ==================== PRODUCTS ====================
  @override
  Future<List<Product>> getAllProducts() async {
    final db = await _db;
    final maps = await db.query("products", orderBy: "name ASC");
    return maps.map(ProductMapper.fromMap).toList();
  }

  @override
  Future<Product?> getProductById(String id) async {
    final db = await _db;
    final maps = await db.query("products", where: "id = ?", whereArgs: [id]);
    if (maps.isEmpty) return null;
    return ProductMapper.fromMap(maps.first);
  }

  @override
  Future<void> insertProduct(Product product) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.insert("products", {...product.toMap(), "sync_status": "pending", "updated_at": now},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> updateProduct(Product product) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.update("products", {...product.toMap(), "sync_status": "pending", "updated_at": now},
        where: "id = ?", whereArgs: [product.id]);
  }

  @override
  Future<void> deleteProduct(String id) async {
    final db = await _db;
    await db.delete("products", where: "id = ?", whereArgs: [id]);
  }

  // ==================== CLIENTS ====================
  @override
  Future<List<Client>> getAllClients() async {
    final db = await _db;
    final maps = await db.query("clients", orderBy: "name ASC");
    return maps.map(ClientMapper.fromMap).toList();
  }

  @override
  Future<Client?> getClientById(String id) async {
    final db = await _db;
    final maps = await db.query("clients", where: "id = ?", whereArgs: [id]);
    if (maps.isEmpty) return null;
    return ClientMapper.fromMap(maps.first);
  }

  @override
  Future<void> insertClient(Client client) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.insert("clients", {...client.toMap(), "sync_status": "pending", "updated_at": now},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> updateClient(Client client) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.update("clients", {...client.toMap(), "sync_status": "pending", "updated_at": now},
        where: "id = ?", whereArgs: [client.id]);
  }

  @override
  Future<void> deleteClient(String id) async {
    final db = await _db;
    await db.delete("clients", where: "id = ?", whereArgs: [id]);
  }

  // ==================== SALES ====================
  static const String _saleWithProductSelect = """
    SELECT
      s.*,
      COALESCE(
        NULLIF(TRIM(p.name), ''),
        NULLIF(TRIM(s.product_name), ''),
        ''
      ) AS product_name
    FROM sales s
    LEFT JOIN products p ON p.id = s.product_id
  """;
  @override
  /*Future<List<Sale>> getAllSales() async {
    final db = await _db;
    final maps = await db.query("sales", orderBy: "start_date DESC");
    return maps.map(SaleMapper.fromMap).toList();
  }*/
  Future<List<Sale>> getAllSales() async {
    print("getAllSales");
    final db = await _db;
    final maps = await db.rawQuery("""
      $_saleWithProductSelect
      ORDER BY s.start_date DESC
    """);
    return maps.map(SaleMapper.fromMap).toList();
  }

  @override
  Future<List<Sale>> getActiveSales() async {
    final db = await _db;
    final maps = await db.rawQuery("""
      SELECT * FROM sales
      WHERE total_paid < total_selling_price - 0.01
      ORDER BY start_date DESC
    """);
    return maps.map(SaleMapper.fromMap).toList();
  }

  @override
  Future<List<Sale>> getSalesByClient(String clientId) async {
    final db = await _db;
    final maps = await db.query(
      "sales",
      where: "client_id = ?",
      whereArgs: [clientId],
      orderBy: "start_date DESC",
    );
    return maps.map(SaleMapper.fromMap).toList();
  }

  @override
  Future<Sale?> getSaleById(String id) async {
    print("getSaleById");
    final db = await _db;
    final maps = await db.query("sales", where: "id = ?", whereArgs: [id]);
    if (maps.isEmpty) return null;
    return SaleMapper.fromMap(maps.first);
  }

  @override
  Future<void> insertSale(Sale sale) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.insert("sales", {...sale.toMap(), "sync_status": "pending", "updated_at": now},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> updateSale(Sale sale) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.update("sales", {...sale.toMap(), "sync_status": "pending", "updated_at": now},
        where: "id = ?", whereArgs: [sale.id]);
  }

  @override
  Future<void> deleteSale(String id) async {
    final db = await _db;
    await db.delete("sales", where: "id = ?", whereArgs: [id]);
  }

  // ==================== DAILY PAYMENTS ====================
  @override
  Future<List<DailyPayment>> getPaymentsBySale(String saleId) async {
    final db = await _db;
    final maps = await db.query(
      "daily_payments",
      where: "sale_id = ?",
      whereArgs: [saleId],
      orderBy: "payment_date DESC",
    );
    return maps.map(DailyPaymentMapper.fromMap).toList();
  }

  @override
  Future<List<DailyPayment>> getAllPayments() async {
    final db = await _db;
    final maps =
        await db.query("daily_payments", orderBy: "payment_date DESC");
    return maps.map(DailyPaymentMapper.fromMap).toList();
  }

  @override
  Future<void> insertPayment(DailyPayment payment) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.insert("daily_payments", {...payment.toMap(), "sync_status": "pending", "updated_at": now},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> updatePayment(DailyPayment payment) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.update("daily_payments", {...payment.toMap(), "sync_status": "pending", "updated_at": now},
        where: "id = ?", whereArgs: [payment.id]);
  }

  @override
  Future<void> deletePaymentsBySale(String saleId) async {
    final db = await _db;
    await db.delete("daily_payments", where: "sale_id = ?", whereArgs: [saleId]);
  }

  // ==================== CASH JOURNAL ====================
  @override
  Future<List<CashTransaction>> getAllCashTransactions() async {
    final db = await _db;
    final maps = await db.query("cash_journal", orderBy: "date DESC, id DESC");
    return maps.map(CashTransactionMapper.fromMap).toList();
  }

  @override
  Future<List<CashTransaction>> getCashTransactionsByDateRange(
      String start, String end) async {
    final db = await _db;
    final maps = await db.query(
      "cash_journal",
      where: "date >= ? AND date <= ?",
      whereArgs: [start, end],
      orderBy: "date DESC, id DESC",
    );
    return maps.map(CashTransactionMapper.fromMap).toList();
  }

  @override
  Future<void> insertCashTransaction(CashTransaction transaction) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.insert("cash_journal", {...transaction.toMap(), "sync_status": "pending", "updated_at": now},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> updateCashTransaction(CashTransaction transaction) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.update("cash_journal", {...transaction.toMap(), "sync_status": "pending", "updated_at": now},
        where: "id = ?", whereArgs: [transaction.id]);
  }

  @override
  Future<void> deleteCashTransaction(String id) async {
    final db = await _db;
    await db.delete("cash_journal", where: "id = ?", whereArgs: [id]);
  }

  @override
  Future<double> getCashBalance() async {
    final db = await _db;
    final result = await db.rawQuery("""
      SELECT
        COALESCE(SUM(amount_in), 0) - COALESCE(SUM(amount_out), 0) AS balance
      FROM cash_journal
    """);
    return (result.first["balance"] as num?)?.toDouble() ?? 0.0;
  }

  @override
  Future<double> getTotalOwnCapitalInvested() async {
    final db = await _db;
    final result = await db.rawQuery("""
      SELECT COALESCE(SUM(amount_in), 0) AS total
      FROM cash_journal
      WHERE operation_type = 'Apport Capital'
        AND funding_source = 'Fonds propres'
    """);
    return (result.first["total"] as num?)?.toDouble() ?? 0.0;
  }

  @override
  Future<double> getTotalReinvestedFromRepayments() async {
    final db = await _db;
    final result = await db.rawQuery("""
      SELECT COALESCE(SUM(amount_out), 0) AS total
      FROM cash_journal
      WHERE operation_type = 'Achat Stock'
        AND funding_source = 'Caisse Remboursements'
    """);
    return (result.first["total"] as num?)?.toDouble() ?? 0.0;
  }

  @override
  Future<double> getTotalMarginEarned() async {
    final db = await _db;
    final result = await db.rawQuery("""
      SELECT COALESCE(SUM(margin_earned), 0) AS total
      FROM daily_payments
    """);
    return (result.first["total"] as num?)?.toDouble() ?? 0.0;
  }

  @override
  Future<double> getTotalRemainingToCollect() async {
    final db = await _db;
    final result = await db.rawQuery("""
      SELECT COALESCE(SUM(total_selling_price - total_paid), 0) AS total
      FROM sales
      WHERE total_paid < total_selling_price - 0.01
    """);
    return (result.first["total"] as num?)?.toDouble() ?? 0.0;
  }

  // ==================== STOCK MOVEMENTS ====================
  @override
  Future<List<StockMovement>> getAllStockMovements() async {
    final db = await _db;
    final maps = await db.rawQuery("""
      SELECT
        sm.*,
        COALESCE(
          NULLIF(TRIM(p.name), ''),
          NULLIF(TRIM(sm.product_name), ''),
          ''
        ) AS resolved_product_name
      FROM stock_movements sm
      LEFT JOIN products p ON p.id = sm.product_id
      WHERE sm.is_deleted = 0
      ORDER BY sm.date DESC, sm.id DESC
    """);
    return maps.map(StockMovementMapper.fromMap).toList();
  }

  @override
  Future<List<StockMovement>> getStockMovementsByProduct(String productId) async {
    final db = await _db;
    final maps = await db.rawQuery("""
      SELECT
        sm.*,
        COALESCE(
          NULLIF(TRIM(p.name), ''),
          NULLIF(TRIM(sm.product_name), ''),
          ''
        ) AS resolved_product_name
      FROM stock_movements sm
      LEFT JOIN products p ON p.id = sm.product_id
      WHERE sm.product_id = ? AND sm.is_deleted = 0
      ORDER BY sm.date DESC, sm.id DESC
    """, [productId]);
    return maps.map(StockMovementMapper.fromMap).toList();
  }

  @override
  Future<StockMovement?> getStockMovementById(String id) async {
    final db = await _db;
    final maps = await db.rawQuery("""
      SELECT
        sm.*,
        COALESCE(
          NULLIF(TRIM(p.name), ''),
          NULLIF(TRIM(sm.product_name), ''),
          ''
        ) AS resolved_product_name
      FROM stock_movements sm
      LEFT JOIN products p ON p.id = sm.product_id
      WHERE sm.id = ?
      LIMIT 1
    """, [id]);
    if (maps.isEmpty) return null;
    return StockMovementMapper.fromMap(maps.first);
  }

  @override
  Future<void> insertStockMovement(StockMovement movement) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.insert(
      "stock_movements",
      {
        ...movement.toMap(),
        "sync_status": "pending",
        "updated_at": now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> updateStockMovement(StockMovement movement) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    await db.update(
      "stock_movements",
      {
        ...movement.toMap(),
        "sync_status": "pending",
        "updated_at": now,
      },
      where: "id = ?",
      whereArgs: [movement.id],
    );
  }

  @override
  Future<void> deleteStockMovement(String id) async {
    final db = await _db;
    await db.delete(
      "stock_movements",
      where: "id = ?",
      whereArgs: [id],
    );
  }
}
