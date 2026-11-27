import "package:uuid/uuid.dart";
import "../entities/sale.dart";
import "../entities/product.dart";
import "../entities/client.dart";
import "../repositories/sales_management_repository.dart";
import "../../../../core/utils/currency_date_utils.dart";

/// Use Case : Création d'une vente à crédit avec verrouillage du prix d'achat.
class CreateSaleUseCase {
  final SalesManagementRepository repository;
  final _uuid = const Uuid();

  CreateSaleUseCase(this.repository);

  Future<Sale> call({
    required Client client,
    required Product product,
    required int quantity,
    required double customUnitMargin,
    required int durationDays,
    DateTime? startDate,
  }) async {
    // 1. Vérification stock
    if (product.stockAvailable < quantity) {
      throw Exception(
        "Stock insuffisant pour \"${product.name}\". Disponible : ${product.stockAvailable}",
      );
    }
    if (quantity <= 0) {
      throw Exception("La quantité doit être positive.");
    }
    if (durationDays <= 0) {
      throw Exception("La durée doit être d'au moins 1 jour ouvré.");
    }

    final start = startDate ?? DateTime.now();
    final startIso = CurrencyDateUtils.toIsoDate(start);
    final endDate = CurrencyDateUtils.calculateEndDate(start, durationDays);
    final endIso = CurrencyDateUtils.toIsoDate(endDate);

    // 2. Verrouillage du prix d'achat
    final purchaseSnapshot = product.purchasePrice;
    final unitSellingPrice = purchaseSnapshot + customUnitMargin;
    final totalSellingPrice = unitSellingPrice * quantity;
    final dailyInstallment = totalSellingPrice / durationDays;

    final sale = Sale(
      id: "V-${_uuid.v4().substring(0, 8).toUpperCase()}",
      startDate: startIso,
      endDate: endIso,
      clientId: client.id,
      clientName: client.name,
      productId: product.id,
      productName: product.name,
      quantity: quantity,
      purchasePriceSnapshot: purchaseSnapshot,
      customUnitMargin: customUnitMargin,
      unitSellingPrice: unitSellingPrice,
      totalSellingPrice: totalSellingPrice,
      durationDays: durationDays,
      dailyInstallment: dailyInstallment,
      totalPaid: 0.0,
    );

    // 3. Persistance de la vente
    await repository.insertSale(sale);

    // 4. Décrémentation du stock
    final updatedProduct = product.copyWith(
      stockAvailable: product.stockAvailable - quantity,
    );
    await repository.updateProduct(updatedProduct);

    return sale;
  }
}
