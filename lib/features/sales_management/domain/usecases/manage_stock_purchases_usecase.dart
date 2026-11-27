import "../../../../core/utils/currency_date_utils.dart";
import "../entities/cash_transaction.dart";
import "../entities/product.dart";
import "../repositories/sales_management_repository.dart";

/// Use Case : Édition et suppression des achats de stock (date, quantité, prix).
class ManageStockPurchasesUseCase {
  final SalesManagementRepository repository;

  ManageStockPurchasesUseCase(this.repository);

  /// Extrait la quantité depuis le libellé d'un achat stock si possible (ex: "(x5 @ ...)").
  int parseQuantityFromLabel(String label) {
    final match = RegExp(r"\(x(\d+)").firstMatch(label);
    if (match != null) {
      return int.tryParse(match.group(1) ?? "") ?? 1;
    }
    return 1;
  }

  /// Trouve le produit associé à un libellé d'achat stock.
  Future<Product?> findProductForPurchase(CashTransaction tx) async {
    final products = await repository.getAllProducts();
    final lower = tx.label.toLowerCase();
    for (final p in products) {
      if (lower.contains(p.name.toLowerCase())) {
        return p;
      }
    }
    return products.isNotEmpty ? products.first : null;
  }

  Future<void> updatePurchase({
    required CashTransaction originalTx,
    required DateTime newDate,
    required int newQuantity,
    required double newUnitPurchasePrice,
    Product? targetProduct,
  }) async {
    if (newQuantity <= 0) {
      throw Exception("La quantité doit être positive.");
    }
    if (newUnitPurchasePrice < 0) {
      throw Exception("Le prix d'achat ne peut pas être négatif.");
    }

    final oldQty = parseQuantityFromLabel(originalTx.label);
    final newTotalCost = newUnitPurchasePrice * newQuantity;
    final dateIso = CurrencyDateUtils.toIsoDate(newDate);

    final product = targetProduct ?? await findProductForPurchase(originalTx);
    if (product != null) {
      final deltaQty = newQuantity - oldQty;
      final updatedStock = (product.stockAvailable + deltaQty).clamp(0, 999999999);
      await repository.updateProduct(
        product.copyWith(
          stockAvailable: updatedStock,
          purchasePrice: newUnitPurchasePrice,
        ),
      );
    }

    final prodName = product?.name ?? "stock";
    final suffix = originalTx.fundingSource == FundingSource.caisseRemboursements
        ? " – Réinvestissement"
        : "";
    final updatedLabel =
        "Achat stock $prodName (x$newQuantity @ ${newUnitPurchasePrice.toStringAsFixed(0)} Ar)$suffix";

    await repository.updateCashTransaction(
      originalTx.copyWith(
        date: dateIso,
        label: updatedLabel,
        amountOut: newTotalCost,
      ),
    );
  }

  Future<void> deletePurchase({
    required CashTransaction tx,
    Product? targetProduct,
  }) async {
    final qty = parseQuantityFromLabel(tx.label);
    final product = targetProduct ?? await findProductForPurchase(tx);
    if (product != null) {
      final restoredStock = (product.stockAvailable - qty).clamp(0, 999999999);
      await repository.updateProduct(
        product.copyWith(stockAvailable: restoredStock),
      );
    }
    await repository.deleteCashTransaction(tx.id);
  }
}
