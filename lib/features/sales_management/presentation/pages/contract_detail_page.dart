import "package:flutter/material.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../domain/entities/daily_payment.dart";
import "../../domain/entities/sale.dart";
import "../state/sales_controller.dart";

/// Données regroupées pour une journée d'encaissement d'une vente donné.
class ContractPaymentDayGroup {
  final String dateIso;
  final double dayTotalPaid;
  final double dayTotalMargin;
  final int paidCount;
  final int unpaidCount;
  final List<DailyPayment> payments;

  const ContractPaymentDayGroup({
    required this.dateIso,
    required this.dayTotalPaid,
    required this.dayTotalMargin,
    required this.paidCount,
    required this.unpaidCount,
    required this.payments,
  });
}

/// Page de détail d'une vente affichant ses informations clés
/// et la liste des jours d'encaissement / impayés enregistrés.
class ContractDetailPage extends StatelessWidget {
  final String saleId;
  final SalesController controller;

  const ContractDetailPage({
    super.key,
    required this.saleId,
    required this.controller,
  });

  List<ContractPaymentDayGroup> _groupPaymentsByDay(List<DailyPayment> payments) {
    final Map<String, List<DailyPayment>> byDate = {};
    for (final p in payments) {
      byDate.putIfAbsent(p.paymentDate, () => []).add(p);
    }

    final groups = <ContractPaymentDayGroup>[];
    byDate.forEach((dateIso, list) {
      final totalPaid = list.fold<double>(0.0, (sum, p) => sum + p.amountPaid);
      final totalMargin = list.fold<double>(0.0, (sum, p) => sum + p.marginEarned);
      final paidCount = list.where((p) => p.amountPaid > 0.01).length;
      final unpaidCount = list.where((p) => p.amountPaid <= 0.01).length;
      groups.add(
        ContractPaymentDayGroup(
          dateIso: dateIso,
          dayTotalPaid: totalPaid,
          dayTotalMargin: totalMargin,
          paidCount: paidCount,
          unpaidCount: unpaidCount,
          payments: list,
        ),
      );
    });

    groups.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return groups;
  }

  Future<void> _showRecordPaymentDialog(BuildContext context, Sale sale) async {
    final remaining = sale.remainingBalance;
    final defaultAmount = remaining < sale.dailyInstallment
        ? remaining.round().toString()
        : sale.dailyInstallment.round().toString();
    final amountCtrl = TextEditingController(text: defaultAmount);

    final amount = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Enregistrer un encaissement"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Vente : ${sale.id}"),
            Text("Reste à payer : ${CurrencyDateUtils.formatAriary(remaining)}"),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              decoration: const InputDecoration(
                labelText: "Montant encaissé (Ar) *",
                helperText: "Saisissez 0 pour marquer un jour non payé",
              ),
              keyboardType: TextInputType.number,
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Annuler"),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red.shade700,
              side: BorderSide(color: Colors.red.shade300),
            ),
            onPressed: () => Navigator.pop(ctx, 0.0),
            child: const Text("Impayé (0 Ar)"),
          ),
          FilledButton(
            onPressed: () {
              final parsed = double.tryParse(
                amountCtrl.text.replaceAll(" ", "").replaceAll(",", "."),
              );
              if (parsed == null || parsed < 0) return;
              Navigator.pop(ctx, parsed);
            },
            child: const Text("Valider"),
          ),
        ],
      ),
    );

    if (amount == null || !context.mounted) return;
    final ok = await controller.recordPayment(sale: sale, amount: amount);
    if (context.mounted) {
      final isZero = amount <= 0.01;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? (isZero
                    ? "Jour impayé (0 Ar) enregistré"
                    : "Encaissement enregistré")
                : controller.errorMessage ?? "Erreur lors de l'encaissement",
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        Sale? matchedSale;
        for (final s in controller.sales) {
          if (s.id == saleId) {
            matchedSale = s;
            break;
          }
        }

        if (matchedSale == null) {
          return Scaffold(
            appBar: AppBar(title: const Text("Détail de la vente")),
            body: const Center(
              child: Text("Vente introuvable."),
            ),
          );
        }

        final sale = matchedSale;
        final salePayments = controller.recentPayments
            .where((p) => p.saleId == sale.id)
            .toList();
        final dayGroups = _groupPaymentsByDay(salePayments);
        final totalPaidEntries =
            salePayments.where((p) => p.amountPaid > 0.01).length;
        final totalUnpaidEntries =
            salePayments.where((p) => p.amountPaid <= 0.01).length;

        return Scaffold(
          appBar: AppBar(
            title: Text("Vente ${sale.id}"),
            actions: [
              IconButton(
                tooltip: "Actualiser",
                icon: const Icon(Icons.refresh),
                onPressed: controller.isLoading ? null : controller.loadAll,
              ),
            ],
          ),
          floatingActionButton: sale.isFullyPaid
              ? null
              : FloatingActionButton.extended(
                  heroTag: "fb_contract_detail_1",
                  onPressed: () => _showRecordPaymentDialog(context, sale),
                  icon: const Icon(Icons.add_card),
                  label: const Text("Encaisser"),
                ),
          body: RefreshIndicator(
            onRefresh: controller.loadAll,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                sale.productName,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Chip(
                              label: Text(sale.status),
                              backgroundColor: sale.isFullyPaid
                                  ? Colors.green.shade100
                                  : Colors.orange.shade100,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text("Client : ${sale.clientName}"),
                        Text("Référence vente : ${sale.id}"),
                        Text("Référence Produit : ${sale.productId}"),
                        Text(
                          "Période : ${sale.startDate} → ${sale.endDate} (${sale.durationDays} j)",
                        ),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(value: sale.progressRatio),
                        const SizedBox(height: 6),
                        Text(
                          "Progression : ${(sale.progressRatio * 100).toStringAsFixed(0)}%",
                          style: theme.textTheme.bodySmall,
                        ),
                        const Divider(height: 24),
                        _DetailRow(
                          label: "Quantité",
                          value: "${sale.quantity}",
                        ),
                        _DetailRow(
                          label: "Prix unitaire de vente",
                          value: CurrencyDateUtils.formatAriary(sale.unitSellingPrice),
                        ),
                        _DetailRow(
                          label: "Montant total de la vente",
                          value: CurrencyDateUtils.formatAriary(sale.totalSellingPrice),
                          isBold: true,
                        ),
                        _DetailRow(
                          label: "Échéance journalière",
                          value: CurrencyDateUtils.formatAriary(sale.dailyInstallment),
                        ),
                        _DetailRow(
                          label: "Total déjà encaissé",
                          value: CurrencyDateUtils.formatAriary(sale.totalPaid),
                          valueColor: Colors.green.shade800,
                        ),
                        _DetailRow(
                          label: "Reste à payer",
                          value: CurrencyDateUtils.formatAriary(sale.remainingBalance),
                          valueColor: sale.isFullyPaid
                              ? Colors.green.shade800
                              : Colors.red.shade700,
                          isBold: true,
                        ),
                        const Divider(height: 20),
                        _DetailRow(
                          label: "Marge totale potentielle",
                          value: CurrencyDateUtils.formatAriary(sale.totalMargin),
                        ),
                        _DetailRow(
                          label: "Marge encaissée (prorata)",
                          value: CurrencyDateUtils.formatAriary(sale.proratedMarginEarned),
                        ),
                        _DetailRow(
                          label: "Gain réalisé (si soldé)",
                          value: CurrencyDateUtils.formatAriary(sale.realizedGain),
                          valueColor: Colors.teal.shade800,
                          isBold: true,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        "Historique des passages (${dayGroups.length} j)",
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(
                      "$totalPaidEntries payé(s) • $totalUnpaidEntries impayé(s)",
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: totalUnpaidEntries > 0
                            ? Colors.red.shade700
                            : Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (dayGroups.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text("Aucun encaissement enregistré pour cette vente."),
                      ),
                    ),
                  )
                else
                  ...dayGroups.map((group) {
                    final isDayOnlyUnpaid =
                        group.dayTotalPaid <= 0.01 && group.unpaidCount > 0;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: isDayOnlyUnpaid
                            ? BorderSide(color: Colors.red.shade200, width: 1)
                            : BorderSide.none,
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: true,
                        leading: CircleAvatar(
                          backgroundColor: isDayOnlyUnpaid
                              ? Colors.red.shade50
                              : theme.colorScheme.primaryContainer,
                          child: Icon(
                            isDayOnlyUnpaid
                                ? Icons.event_busy
                                : Icons.event_available,
                            color: isDayOnlyUnpaid ? Colors.red.shade700 : null,
                          ),
                        ),
                        title: Text(
                          group.dateIso,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          isDayOnlyUnpaid
                              ? "0 Ar • Journée impayée"
                              : "Encaissé : ${CurrencyDateUtils.formatAriary(group.dayTotalPaid)} • "
                                  "Marge : ${CurrencyDateUtils.formatAriary(group.dayTotalMargin)}",
                          style: isDayOnlyUnpaid
                              ? TextStyle(
                                  color: Colors.red.shade700,
                                  fontWeight: FontWeight.w500,
                                )
                              : null,
                        ),
                        trailing: Text(
                          "${group.payments.length} passage(s)",
                          style: theme.textTheme.bodySmall,
                        ),
                        children: [
                          const Divider(height: 1),
                          ...group.payments.map((pmt) {
                            final isUnpaid = pmt.amountPaid <= 0.01;
                            return ListTile(
                              dense: true,
                              leading: Icon(
                                isUnpaid
                                    ? Icons.cancel_outlined
                                    : Icons.receipt_long_outlined,
                                color: isUnpaid
                                    ? Colors.red.shade700
                                    : Colors.green.shade700,
                              ),
                              title: Row(
                                children: [
                                  Text(
                                    isUnpaid
                                        ? "0 Ar (Non payé)"
                                        : CurrencyDateUtils.formatAriary(pmt.amountPaid),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: isUnpaid ? Colors.red.shade700 : null,
                                    ),
                                  ),
                                  if (isUnpaid) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade100,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        "Impayé",
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.red.shade800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              subtitle: Text(
                                isUnpaid
                                    ? "Réf : ${pmt.id} • Aucun versement ce jour"
                                    : "Réf : ${pmt.id}",
                              ),
                              trailing: Text(
                                isUnpaid
                                    ? "Marge : 0 Ar"
                                    : "Marge : ${CurrencyDateUtils.formatAriary(pmt.marginEarned)}",
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isUnpaid
                                      ? Colors.red.shade700
                                      : Colors.green.shade700,
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool isBold;

  const _DetailRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
      color: valueColor,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Text(value, style: style),
        ],
      ),
    );
  }
}
