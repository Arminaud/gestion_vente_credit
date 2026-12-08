import "../entities/sale.dart";
import "../entities/daily_payment.dart";
import "../entities/cash_transaction.dart";
import "../repositories/sales_management_repository.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../../../core/utils/sequential_id_generator.dart";

/// Use Case : Enregistrement d'un encaissement journalier (y compris 0 Ar pour marquer un impayé)
/// avec calcul de marge au prorata.
class RecordDailyPaymentUseCase {
  final SalesManagementRepository repository;

  RecordDailyPaymentUseCase(this.repository);

  Future<DailyPayment> call({
    required Sale sale,
    required double amount,
    DateTime? paymentDate,
  }) async {
    if (amount < 0) {
      throw Exception("Le montant ne peut pas être négatif.");
    }

    // 1. Plafonner au solde restant
    final remaining = sale.remainingBalance;
    if (remaining <= 0.01) {
      throw Exception("Cette vente est déjà soldée.");
    }

    final effectiveAmount = amount > remaining ? remaining : amount;

    // 2. Calcul de la marge au prorata
    // Marge Jour = Montant Payé × (Marge Totale Vente / Prix Vente Total Vente)
    final totalMargin = sale.totalMargin;
    final marginEarned = totalMargin > 0 && sale.totalSellingPrice > 0
        ? effectiveAmount * (totalMargin / sale.totalSellingPrice)
        : 0.0;

    final date = paymentDate ?? DateTime.now();
    final dateIso = CurrencyDateUtils.toIsoDate(date);
    final nextPayId = await SequentialIdGenerator.nextPaymentId();

    final payment = DailyPayment(
      id: nextPayId,
      saleId: sale.id,
      clientName: sale.clientName,
      productName: sale.productName,
      paymentDate: dateIso,
      amountPaid: effectiveAmount,
      marginEarned: marginEarned,
    );

    // 3. Insertion du paiement (y compris à 0 Ar pour tracer l'impayé du jour)
    await repository.insertPayment(payment);

    // 4. Mise à jour de la vente uniquement si un montant positif est encaissé
    if (effectiveAmount > 0) {
      final newTotalPaid = sale.totalPaid + effectiveAmount;
      final updatedSale = sale.copyWith(totalPaid: newTotalPaid);
      await repository.updateSale(updatedSale);

      // 5. Entrée automatique dans le journal de caisse (montants > 0 uniquement)
      final nextMvtId = await SequentialIdGenerator.nextCashTransactionId();
      final cashTx = CashTransaction(
        id: nextMvtId,
        date: dateIso,
        operationType: CashOperationType.encaissementClient,
        fundingSource: FundingSource.caisseRemboursements,
        label: "Encaissement ${sale.clientName} – ${sale.productName}",
        amountIn: effectiveAmount,
        amountOut: 0.0,
      );
      await repository.insertCashTransaction(cashTx);
    }

    return payment;
  }
}
