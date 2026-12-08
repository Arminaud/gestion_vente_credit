import "../../../../core/utils/sequential_id_generator.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../entities/client.dart";
import "../entities/product.dart";
import "../entities/sale.dart";
import "../entities/stock_movement.dart";
import "../repositories/sales_management_repository.dart";

class UpdateSaleUseCase {
  final SalesManagementRepository repository;

  UpdateSaleUseCase(this.repository);

  Future<Sale> call({
    required Sale originalSale,
    required DateTime newStartDate,
    required Client newClient,
    required Product newProduct,
    required int newQuantity,
    required double newUnitSellingPrice,
    required double newCustomUnitMargin,
    int? newDurationDays,
  }) async {
    if (newQuantity <= 0) {
      throw Exception("La quantité doit être positive.");
    }
    if (newUnitSellingPrice < 0) {
      throw Exception("Le prix unitaire ne peut pas être négatif.");
    }

    final duration = newDurationDays ?? originalSale.durationDays;
    if (duration <= 0) {
      throw Exception("La durée doit être d'au moins 1 jour ouvré.");
    }

    if (originalSale.productId == newProduct.id) {
      final deltaQty = newQuantity - originalSale.quantity;
      if (deltaQty > 0 && newProduct.stockAvailable < deltaQty) {
        throw Exception(
          "Stock insuffisant pour \"${newProduct.name}\". Disponible : ${newProduct.stockAvailable}",
        );
      }
      if (deltaQty != 0) {
        final updatedProd = newProduct.copyWith(
          stockAvailable: (newProduct.stockAvailable - deltaQty).clamp(0, 999999999),
        );
        await repository.updateProduct(updatedProd);
      }
    } else {
      if (newProduct.stockAvailable < newQuantity) {
        throw Exception(
          "Stock insuffisant pour \"${newProduct.name}\". Disponible : ${newProduct.stockAvailable}",
        );
      }
      final oldProduct = await repository.getProductById(originalSale.productId);
      if (oldProduct != null) {
        await repository.updateProduct(
          oldProduct.copyWith(
            stockAvailable: oldProduct.stockAvailable + originalSale.quantity,
          ),
        );
      }
      await repository.updateProduct(
        newProduct.copyWith(
          stockAvailable: newProduct.stockAvailable - newQuantity,
        ),
      );
    }

    final startIso = CurrencyDateUtils.toIsoDate(newStartDate);
    final endDate = CurrencyDateUtils.calculateEndDate(newStartDate, duration);
    final endIso = CurrencyDateUtils.toIsoDate(endDate);

    final totalSellingPrice = newUnitSellingPrice * newQuantity;
    final dailyInstallment = totalSellingPrice / duration;

    final existingPayments = await repository.getPaymentsBySale(originalSale.id);
    final totalMargin = newCustomUnitMargin * newQuantity;
    for (final p in existingPayments) {
      final updatedMargin = totalMargin > 0 && totalSellingPrice > 0
          ? p.amountPaid * (totalMargin / totalSellingPrice)
          : 0.0;
      await repository.updatePayment(
        p.copyWith(
          clientName: newClient.name,
          productName: newProduct.name,
          marginEarned: updatedMargin,
        ),
      );
    }

    final updatedSale = originalSale.copyWith(
      startDate: startIso,
      endDate: endIso,
      clientId: newClient.id,
      clientName: newClient.name,
      productId: newProduct.id,
      productName: newProduct.name,
      quantity: newQuantity,
      purchasePriceSnapshot: newProduct.purchasePrice,
      customUnitMargin: newCustomUnitMargin,
      unitSellingPrice: newUnitSellingPrice,
      totalSellingPrice: totalSellingPrice,
      durationDays: duration,
      dailyInstallment: dailyInstallment,
    );

    await repository.updateSale(updatedSale);

    final allMovements = await repository.getAllStockMovements();
    final matchingMovements = allMovements
        .where(
          (m) =>
              m.movementType.toUpperCase() == "VENTE" &&
              m.referenceId == originalSale.id,
        )
        .toList();

    if (matchingMovements.isNotEmpty) {
      final primaryMvt = matchingMovements.first;
      await repository.updateStockMovement(
        primaryMvt.copyWith(
          date: startIso,
          productId: newProduct.id,
          productName: newProduct.name,
          movementType: "VENTE",
          quantity: -newQuantity,
          unitCost: newProduct.purchasePrice,
          totalAmount: totalSellingPrice,
          referenceId: originalSale.id,
          note: "Vente ${originalSale.id} — ${newClient.name}",
        ),
      );

      for (final extra in matchingMovements.skip(1)) {
        await repository.deleteStockMovement(extra.id);
      }
    } else {
      await repository.insertStockMovement(
        StockMovement(
          id: await SequentialIdGenerator.nextStockMovementId(),
          date: startIso,
          productId: newProduct.id,
          productName: newProduct.name,
          movementType: "VENTE",
          quantity: -newQuantity,
          unitCost: newProduct.purchasePrice,
          totalAmount: totalSellingPrice,
          referenceId: originalSale.id,
          note: "Vente ${originalSale.id} — ${newClient.name}",
        ),
      );
    }

    return updatedSale;
  }
}
