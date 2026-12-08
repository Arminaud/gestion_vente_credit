import "../entities/product.dart";
import "../entities/client.dart";
import "../entities/sale.dart";
import "../entities/daily_payment.dart";
import "../entities/cash_transaction.dart";
import "../entities/stock_movement.dart";

/// Vente du repository (couche Domaine).
abstract class SalesManagementRepository {
  // ---------- Products ----------
  Future<List<Product>> getAllProducts();
  Future<Product?> getProductById(String id);
  Future<void> insertProduct(Product product);
  Future<void> updateProduct(Product product);
  Future<void> deleteProduct(String id);

  // ---------- Clients ----------
  Future<List<Client>> getAllClients();
  Future<Client?> getClientById(String id);
  Future<void> insertClient(Client client);
  Future<void> updateClient(Client client);
  Future<void> deleteClient(String id);

  // ---------- Sales ----------
  Future<List<Sale>> getAllSales();
  Future<List<Sale>> getActiveSales();
  Future<List<Sale>> getSalesByClient(String clientId);
  Future<Sale?> getSaleById(String id);
  Future<void> insertSale(Sale sale);
  Future<void> updateSale(Sale sale);
  Future<void> deleteSale(String id);

  // ---------- Daily Payments ----------
  Future<List<DailyPayment>> getPaymentsBySale(String saleId);
  Future<List<DailyPayment>> getAllPayments();
  Future<void> insertPayment(DailyPayment payment);
  Future<void> updatePayment(DailyPayment payment);
  Future<void> deletePaymentsBySale(String saleId);

  // ---------- Cash Journal ----------
  Future<List<CashTransaction>> getAllCashTransactions();
  Future<List<CashTransaction>> getCashTransactionsByDateRange(String start, String end);
  Future<void> insertCashTransaction(CashTransaction transaction);
  Future<void> updateCashTransaction(CashTransaction transaction);
  Future<void> deleteCashTransaction(String id);
  Future<double> getCashBalance(); // Solde disponible = sum(amount_in) - sum(amount_out)
  Future<double> getTotalOwnCapitalInvested();
  Future<double> getTotalReinvestedFromRepayments();
  Future<double> getTotalMarginEarned();
  Future<double> getTotalRemainingToCollect();

  // ---------- Stock Movements ----------
  Future<List<StockMovement>> getAllStockMovements();
  Future<List<StockMovement>> getStockMovementsByProduct(String productId);
  Future<StockMovement?> getStockMovementById(String id);
  Future<void> insertStockMovement(StockMovement movement);
  Future<void> updateStockMovement(StockMovement movement);
  Future<void> deleteStockMovement(String id);
}
