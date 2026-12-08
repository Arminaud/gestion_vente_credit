import "package:flutter/material.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../domain/entities/sale.dart";
import "../state/sales_controller.dart";
import "contract_detail_page.dart";
import "new_sale_page.dart";

class HomeDashboardPage extends StatefulWidget {
  final SalesController controller;

  const HomeDashboardPage({super.key, required this.controller});

  @override
  State<HomeDashboardPage> createState() => _HomeDashboardPageState();
}

class _HomeDashboardPageState extends State<HomeDashboardPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = "";

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Sale> get _filteredActiveSales {
    final active = widget.controller.activeSales;
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return active;
    return active.where((s) {
      return s.clientName.toLowerCase().contains(q) ||
          s.productName.toLowerCase().contains(q) ||
          s.id.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final filteredSales = _filteredActiveSales;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Synthèse & Caisse"),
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
            tooltip: "Charger depuis Google Sheets (GET)",
            icon: c.isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_download_outlined),
            onPressed: (c.isLoading || c.isSyncing)
                ? null
                : () async {
                    final ok = await c.overwriteLocalFromSheets();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            c.lastSyncMessage ??
                                (ok
                                    ? "Données chargées depuis Google Sheets."
                                    : (c.errorMessage ?? "Erreur de synchronisation")),
                          ),
                        ),
                      );
                    }
                  },
          ),
          IconButton(
            tooltip: "Rafraîchir",
            icon: const Icon(Icons.refresh),
            onPressed: c.isLoading ? null : c.loadAll,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: "fb_home_dashboard_page_1",
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NewSalePage(controller: c),
            ),
          );
        },
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text("Nouvelle Vente"),
      ),
      body: c.isLoading && c.sales.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: c.loadAll,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _KpiGrid(controller: c),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: "Rechercher par client ou produit...",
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
                  const SizedBox(height: 16),
                  Text(
                    _searchQuery.trim().isEmpty
                        ? "Clients actifs (${c.activeSales.length})"
                        : "Résultats (${filteredSales.length} / ${c.activeSales.length})",
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 12),
                  if (filteredSales.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            _searchQuery.trim().isEmpty
                                ? "Aucune vente en cours. Créez votre première vente !"
                                : "Aucun client ou produit ne correspond à $_searchQuery.",
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    )
                  else
                    ...filteredSales.map(
                      (sale) => _ActiveSaleCard(
                        sale: sale,
                        controller: c,
                      ),
                    ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  final SalesController controller;
  const _KpiGrid({required this.controller});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.45,
      children: [
        _KpiCard(
          title: "Solde Caisse",
          value: CurrencyDateUtils.formatAriary(controller.cashBalance),
          icon: Icons.account_balance_wallet,
          color: Colors.green,
        ),
        _KpiCard(
          title: "Reste à Recouvrer",
          value: CurrencyDateUtils.formatAriary(controller.remainingToCollect),
          icon: Icons.pending_actions,
          color: Colors.orange,
        ),
        _KpiCard(
          title: "Marge Prorata",
          value: CurrencyDateUtils.formatAriary(controller.marginEarned),
          icon: Icons.trending_up,
          color: Colors.blue,
        ),
        _KpiCard(
          title: "Gain Réalisé",
          value: CurrencyDateUtils.formatAriary(controller.realizedGainTotal),
          icon: Icons.verified,
          color: Colors.teal,
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.labelMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveSaleCard extends StatelessWidget {
  final Sale sale;
  final SalesController controller;

  const _ActiveSaleCard({required this.sale, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ContractDetailPage(
                saleId: sale.id,
                controller: controller,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sale.clientName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          sale.productName,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () => _showQuickPayment(context),
                    child: const Text("Encaisser"),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: sale.progressRatio,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "${CurrencyDateUtils.formatAriary(sale.totalPaid)} / ${CurrencyDateUtils.formatAriary(sale.totalSellingPrice)}",
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    "Reste : ${CurrencyDateUtils.formatAriary(sale.remainingBalance)}",
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Vers. jour : ${CurrencyDateUtils.formatAriary(sale.dailyInstallment)}",
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                  Text(
                    "Marge prorata : ${CurrencyDateUtils.formatAriary(sale.proratedMarginEarned)}",
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.blue.shade700,
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitPayment(
    BuildContext context,
    BuildContext sheetCtx,
    double amount,
  ) async {
    Navigator.pop(sheetCtx);
    final ok = await controller.recordPayment(
      sale: sale,
      amount: amount,
    );
    if (context.mounted) {
      final isZero = amount <= 0.01;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? (isZero
                    ? "Jour impayé (0 Ar) enregistré"
                    : "Encaissement enregistré")
                : controller.errorMessage ?? "Erreur",
          ),
        ),
      );
    }
  }

  void _showQuickPayment(BuildContext context) {
    final amountController = TextEditingController(
      text: sale.dailyInstallment.round().toString(),
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "Encaissement – ${sale.clientName}",
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text("Reste à payer : ${CurrencyDateUtils.formatAriary(sale.remainingBalance)}"),
              const SizedBox(height: 16),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: "Montant encaissé (Ar)",
                  helperText: "Saisissez 0 pour marquer un jour non payé",
                  prefixIcon: Icon(Icons.payments),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                        side: BorderSide(color: Colors.red.shade300),
                      ),
                      onPressed: () => _submitPayment(context, ctx, 0.0),
                      child: const Text("Impayé (0 Ar)"),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () {
                        final amount = double.tryParse(
                          amountController.text
                              .replaceAll(" ", "")
                              .replaceAll(",", "."),
                        );
                        if (amount == null || amount < 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("Montant invalide")),
                          );
                          return;
                        }
                        _submitPayment(context, ctx, amount);
                      },
                      child: const Text("Valider l'encaissement"),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
