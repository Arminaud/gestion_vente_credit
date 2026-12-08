import "package:flutter/foundation.dart";
import "../../domain/entities/product.dart";
import "../../domain/entities/client.dart";
import "../../domain/entities/sale.dart";
import "../../domain/entities/daily_payment.dart";
import "../../domain/entities/cash_transaction.dart";
import "../../domain/entities/stock_movement.dart";
import "../../domain/repositories/sales_management_repository.dart";
import "../../domain/usecases/create_sale_usecase.dart";
import "../../domain/usecases/update_sale_usecase.dart";
import "../../domain/usecases/record_daily_payment_usecase.dart";
import "../../domain/usecases/record_stock_purchase_usecase.dart";
import "../../domain/usecases/manage_stock_purchases_usecase.dart";
import "../../domain/usecases/manage_entities_usecase.dart";
import "../../domain/services/client_note_evaluator.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../../../core/sync/google_sheets_sync_service.dart";

/// Controller de présentation (ChangeNotifier) – simple state management.
class SalesController extends ChangeNotifier {
  final SalesManagementRepository repository;
  final GoogleSheetsSyncService? syncService;
  late final CreateSaleUseCase _createSale;
  late final UpdateSaleUseCase _updateSale;
  late final RecordDailyPaymentUseCase _recordPayment;
  late final RecordStockPurchaseUseCase _recordStockPurchase;
  late final ManageStockPurchasesUseCase _managePurchases;
  late final ManageEntitiesUseCase _manageEntities;
  final ClientNoteEvaluator _noteEvaluator = const ClientNoteEvaluator();

  SalesController(this.repository, {this.syncService}) {
    _createSale = CreateSaleUseCase(repository);
    _updateSale = UpdateSaleUseCase(repository);
    _recordPayment = RecordDailyPaymentUseCase(repository);
    _recordStockPurchase = RecordStockPurchaseUseCase(repository);
    _managePurchases = ManageStockPurchasesUseCase(repository);
    _manageEntities = ManageEntitiesUseCase(repository);
  }

  // ---------- State ----------
  List<Product> products = [];
  List<Client> clients = [];
  List<Sale> sales = [];
  List<Sale> activeSales = [];
  List<CashTransaction> cashTransactions = [];
  List<StockMovement> stockMovements = [];
  List<DailyPayment> recentPayments = [];

  double cashBalance = 0;
  double remainingToCollect = 0;
  double marginEarned = 0;
  double realizedGainTotal = 0;
  double ownCapitalInvested = 0;
  double reinvestedFromRepayments = 0;

  bool isLoading = false;
  bool isSyncing = false;
  String? errorMessage;
  String? lastSyncMessage;



  // ---------- Google Sheets POST Push (Synchro incrémentale locale -> Sheets) ----------
  Future<bool> pushLocalToSheets({bool clearMissingLocal = false}) async {
    final service = syncService;
    if (service == null) {
      errorMessage = "Service de synchronisation non configuré.";
      notifyListeners();
      return false;
    }

    isSyncing = true;
    errorMessage = null;
    notifyListeners();

    try {
      await service.flushQueue();
      final msg = await service.pushLocalToSheets(queueOnNetworkError: true);
      lastSyncMessage = msg;
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      lastSyncMessage = "Échec de l'envoi vers Sheets : $e";
      return false;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  // ---------- Google Sheets GET Overwrite ----------
  Future<bool> overwriteLocalFromSheets({bool clearMissingLocal = false}) async {
    final service = syncService;
    if (service == null) {
      errorMessage = "Service de synchronisation non configuré.";
      notifyListeners();
      return false;
    }

    isSyncing = true;
    errorMessage = null;
    notifyListeners();

    try {
      final msg = await service.overwriteLocalFromRemote(
        clearMissingLocal: clearMissingLocal,
      );
      lastSyncMessage = msg;
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      lastSyncMessage = "Échec du chargement distant : $e";
      print("errorMessage et lastSyncMessage");
      print(errorMessage);
      print(lastSyncMessage);
      return false;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  // ---------- Load all data ----------
  Future<void> loadAll() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      products = await repository.getAllProducts();
      clients = await repository.getAllClients();
      sales = await repository.getAllSales();
      activeSales = await repository.getActiveSales();
      cashTransactions = await repository.getAllCashTransactions();
      stockMovements = await repository.getAllStockMovements();
      recentPayments = await repository.getAllPayments();

      cashBalance = await repository.getCashBalance();
      remainingToCollect = await repository.getTotalRemainingToCollect();
      marginEarned = await repository.getTotalMarginEarned();
      realizedGainTotal = sales.fold<double>(
        0.0,
        (sum, s) => sum + s.realizedGain,
      );
      ownCapitalInvested = await repository.getTotalOwnCapitalInvested();
      reinvestedFromRepayments =
          await repository.getTotalReinvestedFromRepayments();
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  // ---------- Sales ----------
  Future<Sale?> createSale({
    required Client client,
    required Product product,
    required int quantity,
    required double customUnitMargin,
    required int durationDays,
  }) async {
    try {
      final sale = await _createSale(
        client: client,
        product: product,
        quantity: quantity,
        customUnitMargin: customUnitMargin,
        durationDays: durationDays,
      );
      await loadAll();
      return sale;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<Sale?> updateSale({
    required Sale originalSale,
    required DateTime newStartDate,
    required Client newClient,
    required Product newProduct,
    required int newQuantity,
    required double newUnitSellingPrice,
    required double newCustomUnitMargin,
    int? newDurationDays,
  }) async {
    try {
      final updated = await _updateSale(
        originalSale: originalSale,
        newStartDate: newStartDate,
        newClient: newClient,
        newProduct: newProduct,
        newQuantity: newQuantity,
        newUnitSellingPrice: newUnitSellingPrice,
        newCustomUnitMargin: newCustomUnitMargin,
        newDurationDays: newDurationDays,
      );
      await loadAll();
      return updated;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> deleteSale(Sale sale) async {
    try {
      final product = await repository.getProductById(sale.productId);
      if (product != null) {
        await repository.updateProduct(
          product.copyWith(
            stockAvailable: product.stockAvailable + sale.quantity,
          ),
        );
      }
      final saleMovements = await repository.getAllStockMovements();
      for (final m in saleMovements) {
        if (m.movementType.toUpperCase() == "VENTE" && m.referenceId == sale.id) {
          await repository.deleteStockMovement(m.id);
        }
      }
      await repository.deletePaymentsBySale(sale.id);
      await repository.deleteSale(sale.id);
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateCashTransactionDate({
    required CashTransaction transaction,
    required DateTime newDate,
  }) async {
    try {
      final newDateIso = CurrencyDateUtils.toIsoDate(newDate);
      await repository.updateCashTransaction(
        transaction.copyWith(date: newDateIso),
      );
      if (transaction.operationType == CashOperationType.encaissementClient) {
        final matchingPayments = recentPayments.where(
          (p) =>
              p.paymentDate == transaction.date &&
              (p.amountPaid - transaction.amountIn).abs() < 0.01 &&
              transaction.label.contains(p.clientName),
        );
        for (final p in matchingPayments) {
          await repository.updatePayment(p.copyWith(paymentDate: newDateIso));
        }
      }
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> recordPayment({
    required Sale sale,
    required double amount,
  }) async {
    try {
      await _recordPayment(sale: sale, amount: amount);
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ---------- Stock & Purchases ----------
  Future<bool> recordStockPurchase({
    required Product product,
    required int quantity,
    required double unitPurchasePrice,
    required FundingSource fundingSource,
    double? newDefaultSellingPrice,
  }) async {
    try {
      await _recordStockPurchase(
        product: product,
        quantity: quantity,
        unitPurchasePrice: unitPurchasePrice,
        fundingSource: fundingSource,
        newDefaultSellingPrice: newDefaultSellingPrice,
      );
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  int parsePurchaseQuantity(CashTransaction tx) {
    return _managePurchases.parseQuantityFromLabel(tx.label);
  }

  Future<bool> updatePurchase({
    required CashTransaction originalTx,
    required DateTime newDate,
    required int newQuantity,
    required double newUnitPurchasePrice,
    Product? targetProduct,
  }) async {
    try {
      await _managePurchases.updatePurchase(
        originalTx: originalTx,
        newDate: newDate,
        newQuantity: newQuantity,
        newUnitPurchasePrice: newUnitPurchasePrice,
        targetProduct: targetProduct,
      );
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> deletePurchase(CashTransaction tx, {Product? targetProduct}) async {
    try {
      await _managePurchases.deletePurchase(tx: tx, targetProduct: targetProduct);
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ---------- Clients ----------
  Future<Client?> addClient({
    required String name,
    String? phone,
    String? address,
    ClientNote note = ClientNote.satisfaisant,
    ClientStatus status = ClientStatus.actif,
  }) async {
    try {
      final client = await _manageEntities.createClient(
        name: name,
        phone: phone,
        address: address,
        note: note,
        status: status,
      );
      await loadAll();
      return client;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> updateClient(Client client) async {
    try {
      await _manageEntities.updateClient(client);
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  bool clientHasContracts(String clientId) {
    return sales.any((s) => s.clientId == clientId);
  }

  Future<bool> deleteClient(String clientId) async {
    try {
      await _manageEntities.deleteClient(clientId);
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ---------- Products ----------
  Future<Product?> addProduct({
    required String name,
    required bool isPack,
    required double purchasePrice,
    required double defaultSellingPrice,
    int initialStock = 0,
  }) async {
    try {
      final product = await _manageEntities.createProduct(
        name: name,
        isPack: isPack,
        purchasePrice: purchasePrice,
        defaultSellingPrice: defaultSellingPrice,
        initialStock: initialStock,
      );
      await loadAll();
      return product;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return null;
    }
  }

  bool productUsedInSales(String productId) {
    return sales.any((s) => s.productId == productId);
  }

  Future<bool> deleteProduct(String productId) async {
    try {
      await _manageEntities.deleteProduct(productId);
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ---------- Profit withdrawal ----------
  Future<bool> withdrawProfit(double amount, {String? label}) async {
    try {
      await _manageEntities.withdrawProfit(amount: amount, label: label);
      await loadAll();
      return true;
    } catch (e) {
      errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  ClientNoteEvaluation evaluateClientNote(Client client) {
    final clientSales = sales.where((s) => s.clientId == client.id).toList();
    return _noteEvaluator.evaluate(
      client: client,
      clientSales: clientSales,
      allPayments: recentPayments,
    );
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }
}
