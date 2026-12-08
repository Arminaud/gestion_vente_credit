import "package:flutter/material.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../domain/entities/cash_transaction.dart";
import "../state/sales_controller.dart";

class CashJournalPage extends StatefulWidget {
  final SalesController controller;

  const CashJournalPage({super.key, required this.controller});

  @override
  State<CashJournalPage> createState() => _CashJournalPageState();
}

class _CashJournalPageState extends State<CashJournalPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = "";

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final allTxs = c.cashTransactions;
    final q = _searchQuery.trim().toLowerCase();
    final txs = q.isEmpty
        ? allTxs
        : allTxs
            .where(
              (tx) =>
                  tx.label.toLowerCase().contains(q) ||
                  tx.date.toLowerCase().contains(q) ||
                  tx.operationType.label.toLowerCase().contains(q),
            )
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Caisse & Budget"),
        actions: [
          IconButton(
            icon: widget.controller.isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload_outlined),
            tooltip: "Synchroniser les modifications vers Google Sheets",
            onPressed: widget.controller.isSyncing
                ? null
                : () async {
                    final ok = await widget.controller.pushLocalToSheets();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          widget.controller.lastSyncMessage ??
                              (ok
                                  ? "Synchronisation vers Sheets terminée"
                                  : widget.controller.errorMessage ?? "Erreur de synchro"),
                        ),
                      ),
                    );
                  },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: c.loadAll,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: "fb_cash_journal_page",
        onPressed: () => _showWithdrawDialog(context),
        icon: const Icon(Icons.money_off),
        label: const Text("Retrait Bénéfice"),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: _SummaryChip(
                    label: "Solde",
                    value: CurrencyDateUtils.formatAriary(c.cashBalance),
                    color: Colors.green,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SummaryChip(
                    label: "Réinvesti",
                    value: CurrencyDateUtils.formatAriary(
                      c.reinvestedFromRepayments,
                    ),
                    color: Colors.blue,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: "Rechercher par client, produit ou opération...",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = "");
                        },
                      )
                    : null,
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
          Expanded(
            child: c.isLoading && allTxs.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : txs.isEmpty
                    ? Center(
                        child: Text(
                          q.isEmpty
                              ? "Aucune opération enregistrée"
                              : "Aucune opération trouvée pour $_searchQuery",
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: txs.length,
                        itemBuilder: (_, i) {
                          final tx = txs[i];
                          return _TransactionTile(
                            tx: tx,
                            onEditDate: tx.operationType ==
                                    CashOperationType.encaissementClient
                                ? () => _pickTransactionDate(context, tx)
                                : null,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickTransactionDate(
    BuildContext context,
    CashTransaction tx,
  ) async {
    final initialDate = CurrencyDateUtils.parseIsoDate(tx.date);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: "Modifier la date d'encaissement",
    );
    if (picked == null || !context.mounted) return;

    final ok = await widget.controller.updateCashTransactionDate(
      transaction: tx,
      newDate: picked,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? "Date d'encaissement mise à jour (${CurrencyDateUtils.toIsoDate(picked)})"
                : widget.controller.errorMessage ?? "Erreur lors de la mise à jour",
          ),
        ),
      );
    }
  }

  void _showWithdrawDialog(BuildContext context) {
    final amountCtrl = TextEditingController();
    final labelCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Retrait de bénéfice"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Solde disponible : ${CurrencyDateUtils.formatAriary(widget.controller.cashBalance)}",
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: amountCtrl,
              decoration: const InputDecoration(labelText: "Montant (Ar) *"),
              keyboardType: TextInputType.number,
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: "Libellé (optionnel)"),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Annuler")),
          FilledButton(
            onPressed: () async {
              final amount = double.tryParse(
                amountCtrl.text.replaceAll(" ", "").replaceAll(",", "."),
              );
              if (amount == null || amount <= 0) return;
              Navigator.pop(ctx);
              final ok = await widget.controller.withdrawProfit(
                amount,
                label: labelCtrl.text.trim().isEmpty ? null : labelCtrl.text,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? "Retrait effectué"
                          : widget.controller.errorMessage ?? "Erreur",
                    ),
                  ),
                );
              }
            },
            child: const Text("Valider"),
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: color,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final CashTransaction tx;
  final VoidCallback? onEditDate;

  const _TransactionTile({required this.tx, this.onEditDate});

  Color get _badgeColor {
    switch (tx.operationType) {
      case CashOperationType.apportCapital:
        return Colors.purple;
      case CashOperationType.achatStock:
        return Colors.orange;
      case CashOperationType.encaissementClient:
        return Colors.green;
      case CashOperationType.retraitBenefice:
        return Colors.red;
    }
  }

  IconData get _icon {
    switch (tx.operationType) {
      case CashOperationType.apportCapital:
        return Icons.savings;
      case CashOperationType.achatStock:
        return Icons.inventory;
      case CashOperationType.encaissementClient:
        return Icons.payments;
      case CashOperationType.retraitBenefice:
        return Icons.money_off;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIn = tx.amountIn > 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _badgeColor.withValues(alpha: 0.15),
          child: Icon(_icon, color: _badgeColor, size: 20),
        ),
        title: Text(
          tx.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
        subtitle: Row(
          children: [
            Text(tx.date, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: tx.fundingSource == FundingSource.fondsPropres
                    ? Colors.purple.withValues(alpha: 0.1)
                    : Colors.teal.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                tx.fundingSource == FundingSource.fondsPropres
                    ? "Fonds propres"
                    : "Remboursements",
                style: TextStyle(
                  fontSize: 10,
                  color: tx.fundingSource == FundingSource.fondsPropres
                      ? Colors.purple.shade700
                      : Colors.teal.shade700,
                ),
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isIn
                  ? "+ ${CurrencyDateUtils.formatAriary(tx.amountIn)}"
                  : "- ${CurrencyDateUtils.formatAriary(tx.amountOut)}",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isIn ? Colors.green.shade700 : Colors.red.shade700,
              ),
            ),
            if (onEditDate != null)
              IconButton(
                icon: const Icon(Icons.edit_calendar_outlined, size: 20),
                tooltip: "Modifier la date",
                onPressed: onEditDate,
              ),
          ],
        ),
      ),
    );
  }
}
