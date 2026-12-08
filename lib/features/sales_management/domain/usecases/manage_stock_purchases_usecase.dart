import "../../../../core/utils/sequential_id_generator.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../entities/cash_transaction.dart";
import "../entities/product.dart";
import "../entities/stock_movement.dart";
import "../repositories/sales_management_repository.dart";

class ManageStockPurchasesUseCase {
  final SalesManagementRepository repository;

  ManageStockPurchasesUseCase(this.repository);

  int parseQuantityFromLabel(String label) {
    final match = RegExp(r"\(x(\d+)").firstMatch(label);
    if (match != null) {
      return int.tryParse(match.group(1) ?? "") ?? 1;
    }
    return 1;
  }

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

  Future<StockMovement?> _findMatchingPurchaseMovement(
    CashTransaction tx, {
    String? fallbackProductId,
  }) async {
    final movements = await repository.getAllStockMovements();
    final achatMovements = movements
        .where((m) => m.movementType.toUpperCase() == "ACHAT")
        .toList();

    for (final m in achatMovements) {
      if (m.referenceId != null && m.referenceId == tx.id) {
        return m;
      }
    }

    for (final m in achatMovements) {
      final sameProduct =
          fallbackProductId != null && m.productId.trim() == fallbackProductId.trim();
      final sameDateAndAmount =
          m.date == tx.date && (m.totalAmount - tx.amountOut).abs() < 0.01;
      if (sameProduct && sameDateAndAmount) {
        return m;
      }
    }

    if (fallbackProductId != null) {
      for (final m in achatMovements) {
        if (m.productId.trim() == fallbackProductId.trim() && m.date == tx.date) {
          return m;
        }
      }
    }

    return null;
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

    final existingMvt = await _findMatchingPurchaseMovement(
      originalTx,
      fallbackProductId: product?.id,
    );

    if (existingMvt != null) {
      await repository.updateStockMovement(
        existingMvt.copyWith(
          date: dateIso,
          productId: product?.id ?? existingMvt.productId,
          productName: product?.name ?? existingMvt.productName,
          movementType: "ACHAT",
          quantity: newQuantity,
          unitCost: newUnitPurchasePrice,
          totalAmount: newTotalCost,
          referenceId: originalTx.id,
          note: originalTx.fundingSource == FundingSource.caisseRemboursements
              ? "Réinvestissement Caisse Remboursements"
              : "Apport capital / Fonds propres",
        ),
      );
    } else if (product != null) {
      await repository.insertStockMovement(
        StockMovement(
          id: await SequentialIdGenerator.nextPurchaseId(),
          date: dateIso,
          productId: product.id,
          productName: product.name,
          movementType: "ACHAT",
          quantity: newQuantity,
          unitCost: newUnitPurchasePrice,
          totalAmount: newTotalCost,
          referenceId: originalTx.id,
          note: originalTx.fundingSource == FundingSource.caisseRemboursements
              ? "Réinvestissement Caisse Remboursements"
              : "Apport capital / Fonds propres",
        ),
      );
    }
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

    final existingMvt = await _findMatchingPurchaseMovement(
      tx,
      fallbackProductId: product?.id,
    );
    if (existingMvt != null) {
      await repository.deleteStockMovement(existingMvt.id);
    }

    await repository.deleteCashTransaction(tx.id);
  }
}
