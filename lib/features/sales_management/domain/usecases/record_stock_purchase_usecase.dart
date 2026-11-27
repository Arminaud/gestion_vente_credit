import "package:uuid/uuid.dart";
import "../entities/product.dart";
import "../entities/cash_transaction.dart";
import "../repositories/sales_management_repository.dart";
import "../../../../core/utils/currency_date_utils.dart";

/// Use Case : Approvisionnement de stock avec gestion de la source de financement.
class RecordStockPurchaseUseCase {
  final SalesManagementRepository repository;
  final _uuid = const Uuid();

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

    // Vérification solde si source = Caisse Remboursements
    if (fundingSource == FundingSource.caisseRemboursements) {
      final balance = await repository.getCashBalance();
      if (balance < totalCost) {
        throw Exception(
          "Solde de caisse insuffisant. Disponible : ${balance.toStringAsFixed(0)} Ar, "
          "besoin : ${totalCost.toStringAsFixed(0)} Ar",
        );
      }
    }

    // 1. Mise à jour du produit (stock + prix si changé)
    final updatedProduct = product.copyWith(
      stockAvailable: product.stockAvailable + quantity,
      purchasePrice: unitPurchasePrice,
      defaultSellingPrice: newDefaultSellingPrice ?? product.defaultSellingPrice,
    );
    await repository.updateProduct(updatedProduct);

    // 2. Journal de caisse
    if (fundingSource == FundingSource.fondsPropres) {
      // Apport Capital (+total) puis Achat Stock (-total) → solde net inchangé
      final apport = CashTransaction(
        id: "MVT-${_uuid.v4().substring(0, 8).toUpperCase()}",
        date: dateIso,
        operationType: CashOperationType.apportCapital,
        fundingSource: FundingSource.fondsPropres,
        label: "Apport capital pour achat ${product.name} (x$quantity)",
        amountIn: totalCost,
        amountOut: 0.0,
      );
      await repository.insertCashTransaction(apport);

      final achat = CashTransaction(
        id: "MVT-${_uuid.v4().substring(0, 8).toUpperCase()}",
        date: dateIso,
        operationType: CashOperationType.achatStock,
        fundingSource: FundingSource.fondsPropres,
        label: "Achat stock ${product.name} (x$quantity @ ${unitPurchasePrice.toStringAsFixed(0)} Ar)",
        amountIn: 0.0,
        amountOut: totalCost,
      );
      await repository.insertCashTransaction(achat);
    } else {
      // Uniquement sortie Achat Stock depuis Caisse Remboursements
      final achat = CashTransaction(
        id: "MVT-${_uuid.v4().substring(0, 8).toUpperCase()}",
        date: dateIso,
        operationType: CashOperationType.achatStock,
        fundingSource: FundingSource.caisseRemboursements,
        label: "Achat stock ${product.name} (x$quantity @ ${unitPurchasePrice.toStringAsFixed(0)} Ar) – Réinvestissement",
        amountIn: 0.0,
        amountOut: totalCost,
      );
      await repository.insertCashTransaction(achat);
    }
  }
}
