import "package:path/path.dart";
import "package:sqflite/sqflite.dart";
import "package:path_provider/path_provider.dart";

/// Gestionnaire central de la base SQLite.
class AppDatabase {
  static const _dbName = "gestion_vente_credit.db";
  static const _dbVersion = 2;

  static Database? _database;

  static Future<Database> get instance async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final documentsDirectory = await getApplicationDocumentsDirectory();
    final path = join(documentsDirectory.path, _dbName);

    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    // Table products
    await db.execute("""
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        is_pack INTEGER NOT NULL DEFAULT 0,
        purchase_price REAL NOT NULL,
        default_selling_price REAL NOT NULL,
        stock_available INTEGER NOT NULL DEFAULT 0
      )
    """);

    // Table clients
    await db.execute("""
      CREATE TABLE clients (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        note TEXT NOT NULL DEFAULT 'Satisfaisant',
        status TEXT NOT NULL DEFAULT 'Actif'
      )
    """);

    // Table sales
    await db.execute("""
      CREATE TABLE sales (
        id TEXT PRIMARY KEY,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        client_id TEXT NOT NULL,
        client_name TEXT NOT NULL,
        product_id TEXT NOT NULL,
        product_name TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        purchase_price_snapshot REAL NOT NULL,
        custom_unit_margin REAL NOT NULL,
        unit_selling_price REAL NOT NULL,
        total_selling_price REAL NOT NULL,
        duration_days INTEGER NOT NULL,
        daily_installment REAL NOT NULL,
        total_paid REAL NOT NULL DEFAULT 0,
        FOREIGN KEY (client_id) REFERENCES clients (id),
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    """);

    // Table daily_payments
    await db.execute("""
      CREATE TABLE daily_payments (
        id TEXT PRIMARY KEY,
        sale_id TEXT NOT NULL,
        client_name TEXT NOT NULL,
        product_name TEXT NOT NULL,
        payment_date TEXT NOT NULL,
        amount_paid REAL NOT NULL,
        margin_earned REAL NOT NULL,
        FOREIGN KEY (sale_id) REFERENCES sales (id)
      )
    """);

    // Table cash_journal
    await db.execute("""
      CREATE TABLE cash_journal (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        operation_type TEXT NOT NULL,
        funding_source TEXT NOT NULL,
        label TEXT NOT NULL,
        amount_in REAL NOT NULL DEFAULT 0,
        amount_out REAL NOT NULL DEFAULT 0
      )
    """);

    // Index utiles
    await db.execute("CREATE INDEX idx_sales_client ON sales(client_id)");
    await db.execute("CREATE INDEX idx_sales_status ON sales(total_paid, total_selling_price)");
    await db.execute("CREATE INDEX idx_payments_sale ON daily_payments(sale_id)");
    await db.execute("CREATE INDEX idx_cash_date ON cash_journal(date)");
  }

  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE clients ADD COLUMN note TEXT NOT NULL DEFAULT 'Satisfaisant'",
      );
      await db.execute(
        "ALTER TABLE clients ADD COLUMN status TEXT NOT NULL DEFAULT 'Actif'",
      );
    }
  }

  /// Ferme la base (utile pour les tests).
  static Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
