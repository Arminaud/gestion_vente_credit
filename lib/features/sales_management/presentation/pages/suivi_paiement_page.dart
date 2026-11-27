import "package:flutter/material.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../domain/entities/daily_payment.dart";
import "../../domain/entities/sale.dart";
import "../state/sales_controller.dart";

/// Données agrégées par jour pour le suivi des encaissements, de la marge et des contrats soldés.
class DailyPaymentSummary {
  final String dateIso;
  final double totalCollected;
  final double totalMarginEarned;
  final int paymentCount;
  final int unpaidCount;
  final List<DailyPayment> payments;
  final List<Sale> settledSales;
  final double settledRealizedGain;

  const DailyPaymentSummary({
    required this.dateIso,
    required this.totalCollected,
    required this.totalMarginEarned,
    required this.paymentCount,
    required this.unpaidCount,
    required this.payments,
    required this.settledSales,
    required this.settledRealizedGain,
  });
}

/// Page dédiée au suivi quotidien des encaissements, impayés (0 Ar), de la marge et des clients soldés par jour.
class SuiviPaiementPage extends StatefulWidget {
  final SalesController controller;

  const SuiviPaiementPage({super.key, required this.controller});

  @override
  State<SuiviPaiementPage> createState() => _SuiviPaiementPageState();
}

class _SuiviPaiementPageState extends State<SuiviPaiementPage> {
  String? _selectedDateIso;
  bool _onlyDaysWithSettled = false;
  bool _onlyDaysWithUnpaid = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = "";

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<DailyPaymentSummary> _buildDailySummaries() {
    final payments = widget.controller.recentPayments;
    final sales = widget.controller.sales;

    final Map<String, List<DailyPayment>> paymentsByDate = {};
    for (final p in payments) {
      paymentsByDate.putIfAbsent(p.paymentDate, () => []).add(p);
    }

    // Associe chaque contrat soldé à la date de son dernier paiement positif
    final Map<String, List<DailyPayment>> paymentsBySale = {};
    for (final p in payments) {
      paymentsBySale.putIfAbsent(p.saleId, () => []).add(p);
    }

    final Map<String, List<Sale>> settledByDate = {};
    for (final s in sales) {
      if (s.isFullyPaid) {
        final salePayments =
            (paymentsBySale[s.id] ?? []).where((p) => p.amountPaid > 0.01).toList();
        salePayments.sort((a, b) => b.paymentDate.compareTo(a.paymentDate));
        final settledDate =
            salePayments.isNotEmpty ? salePayments.first.paymentDate : s.endDate;
        settledByDate.putIfAbsent(settledDate, () => []).add(s);
      }
    }

    final allDates = <String>{
      ...paymentsByDate.keys,
      ...settledByDate.keys,
    };

    final summaries = <DailyPaymentSummary>[];
    for (final dateIso in allDates) {
      final dayPayments = paymentsByDate[dateIso] ?? const <DailyPayment>[];
      final daySettled = settledByDate[dateIso] ?? const <Sale>[];

      final filteredPayments = _searchQuery.trim().isEmpty
          ? dayPayments
          : dayPayments.where((p) {
              final q = _searchQuery.trim().toLowerCase();
              return p.clientName.toLowerCase().contains(q) ||
                  p.productName.toLowerCase().contains(q) ||
                  dateIso.contains(q);
            }).toList();

      final filteredSettled = _searchQuery.trim().isEmpty
          ? daySettled
          : daySettled.where((s) {
              final q = _searchQuery.trim().toLowerCase();
              return s.clientName.toLowerCase().contains(q) ||
                  s.productName.toLowerCase().contains(q) ||
                  dateIso.contains(q);
            }).toList();

      if (_selectedDateIso != null && dateIso != _selectedDateIso) {
        continue;
      }
      if (_onlyDaysWithSettled && filteredSettled.isEmpty) {
        continue;
      }
      final unpaidEntries =
          filteredPayments.where((p) => p.amountPaid <= 0.01).length;
      if (_onlyDaysWithUnpaid && unpaidEntries == 0) {
        continue;
      }
      if (_searchQuery.trim().isNotEmpty &&
          filteredPayments.isEmpty &&
          filteredSettled.isEmpty) {
        continue;
      }

      final totalCollected = filteredPayments.fold<double>(
        0.0,
        (sum, p) => sum + p.amountPaid,
      );
      final totalMargin = filteredPayments.fold<double>(
        0.0,
        (sum, p) => sum + p.marginEarned,
      );
      final settledGain = filteredSettled.fold<double>(
        0.0,
        (sum, s) => sum + s.realizedGain,
      );
      final paidEntries =
          filteredPayments.where((p) => p.amountPaid > 0.01).length;

      summaries.add(
        DailyPaymentSummary(
          dateIso: dateIso,
          totalCollected: totalCollected,
          totalMarginEarned: totalMargin,
          paymentCount: paidEntries,
          unpaidCount: unpaidEntries,
          payments: filteredPayments,
          settledSales: filteredSettled,
          settledRealizedGain: settledGain,
        ),
      );
    }

    summaries.sort((a, b) => b.dateIso.compareTo(a.dateIso));
    return summaries;
  }

  Future<void> _pickDateFilter() async {
    final initial = _selectedDateIso != null
        ? CurrencyDateUtils.parseIsoDate(_selectedDateIso!)
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked != null) {
      setState(() {
        _selectedDateIso = CurrencyDateUtils.toIsoDate(picked);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summaries = _buildDailySummaries();

    final periodCollected = summaries.fold<double>(
      0.0,
      (sum, d) => sum + d.totalCollected,
    );
    final periodMargin = summaries.fold<double>(
      0.0,
      (sum, d) => sum + d.totalMarginEarned,
    );
    final periodSettledClients = summaries
        .expand((d) => d.settledSales)
        .map((s) => s.clientId)
        .toSet()
        .length;
    final periodSettledContracts = summaries.fold<int>(
      0,
      (sum, d) => sum + d.settledSales.length,
    );

    final hasFilters = _selectedDateIso != null ||
        _onlyDaysWithSettled ||
        _onlyDaysWithUnpaid ||
        _searchQuery.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Suivi Paiement"),
        actions: [
          IconButton(
            tooltip: "Filtrer par date",
            icon: const Icon(Icons.calendar_today),
            onPressed: _pickDateFilter,
          ),
          if (hasFilters)
            IconButton(
              tooltip: "Réinitialiser les filtres",
              icon: const Icon(Icons.filter_alt_off),
              onPressed: () {
                _searchCtrl.clear();
                setState(() {
                  _selectedDateIso = null;
                  _onlyDaysWithSettled = false;
                  _onlyDaysWithUnpaid = false;
                  _searchQuery = "";
                });
              },
            ),
          IconButton(
            tooltip: "Actualiser",
            icon: const Icon(Icons.refresh),
            onPressed: () => widget.controller.loadAll(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => widget.controller.loadAll(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: "Rechercher par client, produit ou date (AAAA-MM-JJ)...",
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
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilterChip(
                  label: const Text("Jours avec clients soldés"),
                  selected: _onlyDaysWithSettled,
                  onSelected: (v) => setState(() => _onlyDaysWithSettled = v),
                ),
                FilterChip(
                  label: const Text("Jours avec impayés (0 Ar)"),
                  selected: _onlyDaysWithUnpaid,
                  onSelected: (v) => setState(() => _onlyDaysWithUnpaid = v),
                ),
                if (_selectedDateIso != null)
                  Chip(
                    label: Text("Date : $_selectedDateIso"),
                    onDeleted: () => setState(() => _selectedDateIso = null),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.55,
              children: [
                _SummaryMetricCard(
                  title: "Encaissé (période)",
                  value: CurrencyDateUtils.formatAriary(periodCollected),
                  icon: Icons.payments_outlined,
                  color: theme.colorScheme.primary,
                ),
                _SummaryMetricCard(
                  title: "Marge / Gain jour",
                  value: CurrencyDateUtils.formatAriary(periodMargin),
                  icon: Icons.trending_up,
                  color: Colors.green.shade700,
                ),
                _SummaryMetricCard(
                  title: "Clients soldés",
                  value: "$periodSettledClients",
                  subtitle: "$periodSettledContracts contrat(s) soldé(s)",
                  icon: Icons.verified_user_outlined,
                  color: Colors.teal.shade700,
                ),
                _SummaryMetricCard(
                  title: "Jours suivis",
                  value: "${summaries.length}",
                  icon: Icons.event_available,
                  color: Colors.indigo.shade700,
                ),
              ],
            ),
            const SizedBox(height: 18),

            Text(
              "Détail jour par jour",
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),

            if (summaries.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: Text("Aucun paiement ou client soldé sur ce filtre."),
                  ),
                ),
              )
            else
              ...summaries.map((day) => _DailySummaryCard(summary: day)),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color color;

  const _SummaryMetricCard({
    required this.title,
    required this.value,
    this.subtitle,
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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, size: 20, color: color),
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
            if (subtitle != null)
              Text(
                subtitle!,
                style: Theme.of(context).textTheme.labelSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }
}

class _DailySummaryCard extends StatelessWidget {
  final DailyPaymentSummary summary;

  const _DailySummaryCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uniqueSettledClients =
        summary.settledSales.map((s) => s.clientName).toSet().toList();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: false,
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          child: const Icon(Icons.calendar_month),
        ),
        title: Text(
          summary.dateIso,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          "Encaissé : ${CurrencyDateUtils.formatAriary(summary.totalCollected)} • "
          "Marge : ${CurrencyDateUtils.formatAriary(summary.totalMarginEarned)}"
          "${summary.unpaidCount > 0 ? " • ${summary.unpaidCount} impayé(s)" : ""}",
        ),
        trailing: summary.settledSales.isNotEmpty
            ? Chip(
                label: Text("${uniqueSettledClients.length} soldé(s)"),
                backgroundColor: Colors.green.shade100,
              )
            : Text(
                "${summary.paymentCount} pmt(s)",
                style: theme.textTheme.bodySmall,
              ),
        children: [
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Clients soldés ce jour (${uniqueSettledClients.length})",
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade800,
                  ),
                ),
                const SizedBox(height: 6),
                if (summary.settledSales.isEmpty)
                  const Text("Aucun client soldé à cette date.")
                else ...[
                  ...summary.settledSales.map(
                    (sale) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.check_circle, color: Colors.green),
                      title: Text("${sale.clientName} — ${sale.productName}"),
                      subtitle: Text("Contrat ${sale.id} • Qté : ${sale.quantity}"),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            CurrencyDateUtils.formatAriary(sale.totalSellingPrice),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            "Gain : ${CurrencyDateUtils.formatAriary(sale.realizedGain)}",
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.green.shade800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Gain total contrats soldés ce jour : ${CurrencyDateUtils.formatAriary(summary.settledRealizedGain)}",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade800,
                    ),
                  ),
                ],

                const SizedBox(height: 14),

                Text(
                  "Passages enregistrés (${summary.payments.length})",
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                if (summary.payments.isEmpty)
                  const Text("Aucun passage enregistré à cette date.")
                else
                  ...summary.payments.map((pmt) {
                    final isUnpaid = pmt.amountPaid <= 0.01;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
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
                          Expanded(
                            child: Text(
                              "${pmt.clientName} — ${pmt.productName}",
                              style: TextStyle(
                                color: isUnpaid ? Colors.red.shade700 : null,
                              ),
                            ),
                          ),
                          if (isUnpaid)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                "Impayé",
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.red.shade800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text("Réf : ${pmt.id}"),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            isUnpaid
                                ? "0 Ar"
                                : CurrencyDateUtils.formatAriary(pmt.amountPaid),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isUnpaid ? Colors.red.shade700 : null,
                            ),
                          ),
                          Text(
                            isUnpaid
                                ? "Non payé"
                                : "Marge : ${CurrencyDateUtils.formatAriary(pmt.marginEarned)}",
                            style: TextStyle(
                              fontSize: 12,
                              color: isUnpaid
                                  ? Colors.red.shade700
                                  : Colors.green.shade700,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
