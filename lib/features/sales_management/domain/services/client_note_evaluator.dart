import "../../../../core/utils/currency_date_utils.dart";
import "../entities/client.dart";
import "../entities/daily_payment.dart";
import "../entities/sale.dart";

/// Résultat d'évaluation de la note d'un client à partir de ses ventes et paiements.
class ClientNoteEvaluation {
  final ClientNote suggestedNote;
  final int elapsedWorkingDays;
  final double expectedPaidToDate;
  final double actualPaid;
  final double arrearsAmount;
  final int missedInstallmentsEstimate;
  final int recordedUnpaidDays;
  final bool hasOverdueUnpaidContract;
  final String summaryReason;

  const ClientNoteEvaluation({
    required this.suggestedNote,
    required this.elapsedWorkingDays,
    required this.expectedPaidToDate,
    required this.actualPaid,
    required this.arrearsAmount,
    required this.missedInstallmentsEstimate,
    required this.recordedUnpaidDays,
    required this.hasOverdueUnpaidContract,
    required this.summaryReason,
  });
}

/// Service métier : calcule une suggestion de [ClientNote] selon l'historique
/// de paiement, l'avancement des contrats et les retards (jours ouvrés).
class ClientNoteEvaluator {
  const ClientNoteEvaluator();

  ClientNoteEvaluation evaluate({
    required Client client,
    required List<Sale> clientSales,
    required List<DailyPayment> allPayments,
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (clientSales.isEmpty) {
      return const ClientNoteEvaluation(
        suggestedNote: ClientNote.satisfaisant,
        elapsedWorkingDays: 0,
        expectedPaidToDate: 0.0,
        actualPaid: 0.0,
        arrearsAmount: 0.0,
        missedInstallmentsEstimate: 0,
        recordedUnpaidDays: 0,
        hasOverdueUnpaidContract: false,
        summaryReason: "Aucun contrat enregistré — note par défaut Satisfaisant.",
      );
    }

    double totalExpectedToDate = 0.0;
    double totalActualPaid = 0.0;
    int maxElapsedWorkingDays = 0;
    int maxMissedInstallments = 0;
    bool overdueContractFound = false;

    for (final sale in clientSales) {
      final start = CurrencyDateUtils.parseIsoDate(sale.startDate);
      final end = CurrencyDateUtils.parseIsoDate(sale.endDate);
      final startDay = DateTime(start.year, start.month, start.day);
      final endDay = DateTime(end.year, end.month, end.day);

      // Jours ouvrés écoulés depuis le début du contrat (plafonnés à la durée prévue)
      int elapsed = 0;
      if (!today.isBefore(startDay)) {
        final effectiveEnd = today.isAfter(endDay) ? endDay : today;
        elapsed = CurrencyDateUtils.countWorkingDays(startDay, effectiveEnd)
            .clamp(0, sale.durationDays);
      }

      if (elapsed > maxElapsedWorkingDays) {
        maxElapsedWorkingDays = elapsed;
      }

      final expectedForSale =
          (sale.dailyInstallment * elapsed).clamp(0.0, sale.totalSellingPrice);
      totalExpectedToDate += expectedForSale;
      totalActualPaid += sale.totalPaid;

      // Contrat dépassant sa date de fin prévue avec un reste à payer significatif
      if (today.isAfter(endDay) && !sale.isFullyPaid) {
        overdueContractFound = true;
      }

      // Estimation du retard en versements journaliers sur ce contrat
      final saleArrears = (expectedForSale - sale.totalPaid).clamp(0.0, double.infinity);
      if (sale.dailyInstallment > 0 && saleArrears > 0.01) {
        final missed = (saleArrears / sale.dailyInstallment).ceil();
        if (missed > maxMissedInstallments) {
          maxMissedInstallments = missed;
        }
      }
    }

    final arrearsAmount =
        (totalExpectedToDate - totalActualPaid).clamp(0.0, double.infinity);

    final saleIds = clientSales.map((s) => s.id).toSet();
    final clientPayments =
        allPayments.where((p) => saleIds.contains(p.saleId)).toList();
    final paidEntries = clientPayments.where((p) => p.amountPaid > 0.01).length;
    final unpaidEntries = clientPayments.where((p) => p.amountPaid <= 0.01).length;
    final unpaidSuffix =
        unpaidEntries > 0 ? " • $unpaidEntries jour(s) impayé(s) à 0 Ar" : "";

    ClientNote suggested;
    String reason;

    if (overdueContractFound || maxMissedInstallments >= 5) {
      suggested = ClientNote.insuffisant;
      reason = overdueContractFound
          ? "Contrat échu non soldé (${CurrencyDateUtils.formatAriary(arrearsAmount)} de retard)$unpaidSuffix."
          : "Retard important estimé à $maxMissedInstallments versements (${CurrencyDateUtils.formatAriary(arrearsAmount)})$unpaidSuffix.";
    } else if (maxMissedInstallments >= 2 || arrearsAmount > 0.01) {
      suggested = ClientNote.passable;
      reason =
          "Léger retard estimé à $maxMissedInstallments versement(s) (${CurrencyDateUtils.formatAriary(arrearsAmount)})$unpaidSuffix.";
    } else {
      suggested = ClientNote.satisfaisant;
      reason = paidEntries == 0
          ? "Paiements alignés sur l'échéancier (${maxElapsedWorkingDays}j ouvrés)$unpaidSuffix."
          : "Paiements réguliers ($paidEntries versement(s) enregistré(s), aucun retard)$unpaidSuffix.";
    }

    return ClientNoteEvaluation(
      suggestedNote: suggested,
      elapsedWorkingDays: maxElapsedWorkingDays,
      expectedPaidToDate: totalExpectedToDate,
      actualPaid: totalActualPaid,
      arrearsAmount: arrearsAmount,
      missedInstallmentsEstimate: maxMissedInstallments,
      recordedUnpaidDays: unpaidEntries,
      hasOverdueUnpaidContract: overdueContractFound,
      summaryReason: reason,
    );
  }
}
