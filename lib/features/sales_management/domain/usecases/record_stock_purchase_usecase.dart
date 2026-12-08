import "../entities/product.dart";
import "../entities/cash_transaction.dart";
import "../entities/stock_movement.dart";
import "../repositories/sales_management_repository.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../../../core/utils/sequential_id_generator.dart";

class RecordStockPurchaseUseCase {
  final SalesManagementRepository repository;

  RecordStockPurchaseUseCase(this.repository);

  Future<void> call({
    required Product product,
    required int quantity,
    required double unitPurchasePrice,
    required FundingSource fundingSource,
    double? newDefaultSellingPrice,
    DateTime? purchaseDate,
  }) async {
    if (quantity <= 0) {
      throw Exception("La quantité doit être positive.");
    }
    if (unitPurchasePrice < 0) {
      throw Exception("Le prix d'achat ne peut pas être négatif.");
    }

    final totalCost = unitPurchasePrice * quantity;
    final date = purchaseDate ?? DateTime.now();
    final dateIso = CurrencyDateUtils.toIsoDate(date);

    if (fundingSource == FundingSource.caisseRemboursements) {
      final balance = await repository.getCashBalance();
      if (balance < totalCost) {
        throw Exception(
          "Solde de caisse insuffisant. Disponible : ${balance.toStringAsFixed(0)} Ar, "
          "besoin : ${totalCost.toStringAsFixed(0)} Ar",
        );
      }
    }

    final updatedProduct = product.copyWith(
      stockAvailable: product.stockAvailable + quantity,
      purchasePrice: unitPurchasePrice,
      defaultSellingPrice: newDefaultSellingPrice ?? product.defaultSellingPrice,
    );
    await repository.updateProduct(updatedProduct);

    late final String purchaseTxId;
    if (fundingSource == FundingSource.fondsPropres) {
      final apportId = await SequentialIdGenerator.nextCashTransactionId();
      final apport = CashTransaction(
        id: apportId,
        date: dateIso,
        operationType: CashOperationType.apportCapital,
        fundingSource: FundingSource.fondsPropres,
        label: "Apport capital pour achat ${product.name} (x$quantity)",
        amountIn: totalCost,
        amountOut: 0.0,
      );
      await repository.insertCashTransaction(apport);

      purchaseTxId = await SequentialIdGenerator.nextCashTransactionId();
      final achat = CashTransaction(
        id: purchaseTxId,
        date: dateIso,
        operationType: CashOperationType.achatStock,
        fundingSource: FundingSource.fondsPropres,
        label: "Achat stock ${product.name} (x$quantity @ ${unitPurchasePrice.toStringAsFixed(0)} Ar)",
        amountIn: 0.0,
        amountOut: totalCost,
      );
      await repository.insertCashTransaction(achat);
    } else {
      purchaseTxId = await SequentialIdGenerator.nextCashTransactionId();
      final achat = CashTransaction(
        id: purchaseTxId,
        date: dateIso,
        operationType: CashOperationType.achatStock,
        fundingSource: FundingSource.caisseRemboursements,
        label: "Achat stock ${product.name} (x$quantity @ ${unitPurchasePrice.toStringAsFixed(0)} Ar) – Réinvestissement",
        amountIn: 0.0,
        amountOut: totalCost,
      );
      await repository.insertCashTransaction(achat);
    }

    final purchaseId = await SequentialIdGenerator.nextPurchaseId();
    await repository.insertStockMovement(
      StockMovement(
        id: purchaseId,
        date: dateIso,
        productId: product.id,
        productName: product.name,
        movementType: "ACHAT",
        quantity: quantity,
        unitCost: unitPurchasePrice,
        totalAmount: totalCost,
        referenceId: purchaseTxId,
        note: fundingSource == FundingSource.caisseRemboursements
            ? "Réinvestissement Caisse Remboursements"
            : "Apport capital / Fonds propres",
      ),
    );
  }
}
