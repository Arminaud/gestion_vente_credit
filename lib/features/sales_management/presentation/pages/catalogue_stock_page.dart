import "package:flutter/material.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../domain/entities/product.dart";
import "../../domain/entities/cash_transaction.dart";
import "../state/sales_controller.dart";

class CatalogueStockPage extends StatefulWidget {
  final SalesController controller;

  const CatalogueStockPage({super.key, required this.controller});

  @override
  State<CatalogueStockPage> createState() => _CatalogueStockPageState();
}

class _CatalogueStockPageState extends State<CatalogueStockPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = "";

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final allProducts = c.products;
    final q = _searchQuery.trim().toLowerCase();

    final products = q.isEmpty
        ? allProducts
        : allProducts
            .where((p) => p.name.toLowerCase().contains(q))
            .toList();

    final stockValue = allProducts.fold<double>(
      0,
      (sum, p) => sum + (p.purchasePrice * p.stockAvailable),
    );

    final allPurchases = c.cashTransactions
        .where((tx) => tx.operationType == CashOperationType.achatStock)
        .toList();
    final purchases = q.isEmpty
        ? allPurchases
        : allPurchases
            .where(
              (tx) =>
                  tx.label.toLowerCase().contains(q) ||
                  tx.date.toLowerCase().contains(q),
            )
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Catalogue & Stock"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: c.isLoading ? null : c.loadAll,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: "Catalogue"),
            Tab(text: "Achat"),
          ],
        ),
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton.extended(
              onPressed: () => _showAddProductDialog(context),
              icon: const Icon(Icons.add),
              label: const Text("Nouveau Produit"),
            )
          : null,
      body: c.isLoading && allProducts.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: _tabController.index == 0
                          ? "Rechercher un produit ou pack..."
                          : "Rechercher un achat de produit...",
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
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      Column(
                        children: [
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer
                                  .withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  "Valeur du stock restant",
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  CurrencyDateUtils.formatAriary(stockValue),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: products.isEmpty
                                ? Center(
                                    child: Text(
                                      q.isEmpty
                                          ? "Aucun produit. Ajoutez-en un !"
                                          : "Aucun produit trouvé pour $_searchQuery",
                                    ),
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                    itemCount: products.length,
                                    itemBuilder: (_, i) {
                                      final p = products[i];
                                      final usedInSales = c.productUsedInSales(p.id);
                                      return Card(
                                        margin: const EdgeInsets.only(bottom: 10),
                                        child: ListTile(
                                          contentPadding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          leading: CircleAvatar(
                                            backgroundColor: p.isPack
                                                ? Colors.deepPurple.withValues(alpha: 0.15)
                                                : Colors.blue.withValues(alpha: 0.15),
                                            child: Icon(
                                              p.isPack
                                                  ? Icons.inventory
                                                  : Icons.shopping_bag,
                                              color: p.isPack
                                                  ? Colors.deepPurple
                                                  : Colors.blue,
                                            ),
                                          ),
                                          title: Text(
                                            p.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600),
                                          ),
                                          subtitle: Text(
                                            "Achat : ${CurrencyDateUtils.formatAriary(p.purchasePrice)} Vente conseil : ${CurrencyDateUtils.formatAriary(p.defaultSellingPrice)} Stock : ${p.stockAvailable}",
                                          ),
                                          isThreeLine: true,
                                          trailing: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                icon: const Icon(Icons.add_box_outlined),
                                                tooltip: "Approvisionner",
                                                onPressed: () =>
                                                    _showStockPurchaseDialog(context, p),
                                              ),
                                              IconButton(
                                                icon: Icon(
                                                  Icons.delete_outline,
                                                  color: usedInSales ? Colors.grey : null,
                                                ),
                                                tooltip: usedInSales
                                                    ? "Produit utilisé dans des ventes"
                                                    : "Supprimer le produit",
                                                onPressed: () =>
                                                    _confirmDeleteProduct(context, p),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                      _PurchaseHistoryTab(
                        purchases: purchases,
                        searchQuery: _searchQuery,
                        onEdit: (tx) => _showEditPurchaseDialog(context, tx),
                        onDelete: (tx) => _confirmDeletePurchase(context, tx),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _confirmDeleteProduct(BuildContext context, Product p) async {
    if (widget.controller.productUsedInSales(p.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Suppression impossible : ce produit a déjà été utilisé dans des ventes.",
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Supprimer le produit"),
        content: Text("Supprimer ${p.name} du catalogue ?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Annuler"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Supprimer"),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await widget.controller.deleteProduct(p.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? "Produit supprimé"
                : widget.controller.errorMessage ?? "Erreur lors de la suppression",
          ),
        ),
      );
    }
  }

  void _showEditPurchaseDialog(BuildContext context, CashTransaction tx) {
    final c = widget.controller;
    final initialQty = c.parsePurchaseQuantity(tx);
    final initialUnitPrice =
        initialQty > 0 ? (tx.amountOut / initialQty).round().toString() : tx.amountOut.round().toString();

    DateTime selectedDate = CurrencyDateUtils.parseIsoDate(tx.date);
    final qtyCtrl = TextEditingController(text: initialQty.toString());
    final priceCtrl = TextEditingController(text: initialUnitPrice);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text("Modifier l'achat"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today),
                  title: const Text("Date d'achat"),
                  subtitle: Text(CurrencyDateUtils.toIsoDate(selectedDate)),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: selectedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setLocal(() => selectedDate = picked);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyCtrl,
                  decoration: const InputDecoration(labelText: "Quantité *"),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: priceCtrl,
                  decoration: const InputDecoration(labelText: "Prix d'achat unitaire (Ar) *"),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text("Annuler"),
            ),
            FilledButton(
              onPressed: () async {
                final qty = int.tryParse(qtyCtrl.text);
                final price = double.tryParse(priceCtrl.text.replaceAll(" ", ""));
                if (qty == null || qty <= 0 || price == null || price < 0) return;

                Navigator.pop(ctx);
                final ok = await c.updatePurchase(
                  originalTx: tx,
                  newDate: selectedDate,
                  newQuantity: qty,
                  newUnitPurchasePrice: price,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? "Achat mis à jour"
                            : c.errorMessage ?? "Erreur lors de la mise à jour",
                      ),
                    ),
                  );
                }
              },
              child: const Text("Enregistrer"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeletePurchase(
    BuildContext context,
    CashTransaction tx,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Supprimer l'achat"),
        content: Text("Supprimer l'opération ${tx.label} ?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Annuler"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Supprimer"),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ok = await widget.controller.deletePurchase(tx);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? "Achat supprimé"
                : widget.controller.errorMessage ?? "Erreur lors de la suppression",
          ),
        ),
      );
    }
  }

  void _showAddProductDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final purchaseCtrl = TextEditingController();
    final sellingCtrl = TextEditingController();
    final stockCtrl = TextEditingController(text: "0");
    bool isPack = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text("Nouveau Produit / Pack"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: "Nom *"),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text("C'est un pack"),
                  value: isPack,
                  onChanged: (v) => setLocal(() => isPack = v),
                  contentPadding: EdgeInsets.zero,
                ),
                TextField(
                  controller: purchaseCtrl,
                  decoration: const InputDecoration(labelText: "Prix d'achat (Ar) *"),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: sellingCtrl,
                  decoration: const InputDecoration(
                      labelText: "Prix de vente conseil (Ar) *"),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: stockCtrl,
                  decoration: const InputDecoration(labelText: "Stock initial"),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Annuler")),
            FilledButton(
              onPressed: () async {
                final purchase =
                    double.tryParse(purchaseCtrl.text.replaceAll(" ", ""));
                final selling =
                    double.tryParse(sellingCtrl.text.replaceAll(" ", ""));
                final stock = int.tryParse(stockCtrl.text) ?? 0;
                if (nameCtrl.text.trim().isEmpty ||
                    purchase == null ||
                    selling == null) {
                  return;
                }
                Navigator.pop(ctx);
                final product = await widget.controller.addProduct(
                  name: nameCtrl.text,
                  isPack: isPack,
                  purchasePrice: purchase,
                  defaultSellingPrice: selling,
                  initialStock: stock,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        product != null
                            ? "Produit ajouté"
                            : widget.controller.errorMessage ?? "Erreur",
                      ),
                    ),
                  );
                }
              },
              child: const Text("Enregistrer"),
            ),
          ],
        ),
      ),
    );
  }

  void _showStockPurchaseDialog(BuildContext context, Product product) {
    final qtyCtrl = TextEditingController(text: "1");
    final priceCtrl = TextEditingController(
      text: product.purchasePrice.round().toString(),
    );
    final sellingCtrl = TextEditingController(
      text: product.defaultSellingPrice.round().toString(),
    );
    FundingSource source = FundingSource.fondsPropres;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text("Approvisionner – ${product.name}"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: qtyCtrl,
                  decoration: const InputDecoration(labelText: "Quantité *"),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: priceCtrl,
                  decoration:
                      const InputDecoration(labelText: "Prix d'achat unitaire (Ar) *"),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: sellingCtrl,
                  decoration: const InputDecoration(
                      labelText: "Nouveau prix de vente conseil (Ar)"),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 16),
                const Text("Source de financement",
                    style: TextStyle(fontWeight: FontWeight.w600)),
                RadioListTile<FundingSource>(
                  title: const Text("Fonds propres"),
                  subtitle: const Text("Apport capital + achat"),
                  value: FundingSource.fondsPropres,
                  groupValue: source,
                  onChanged: (v) => setLocal(() => source = v!),
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<FundingSource>(
                  title: const Text("Caisse Remboursements"),
                  subtitle: const Text("Réinvestissement"),
                  value: FundingSource.caisseRemboursements,
                  groupValue: source,
                  onChanged: (v) => setLocal(() => source = v!),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Annuler")),
            FilledButton(
              onPressed: () async {
                final qty = int.tryParse(qtyCtrl.text);
                final price = double.tryParse(priceCtrl.text.replaceAll(" ", ""));
                final selling =
                    double.tryParse(sellingCtrl.text.replaceAll(" ", ""));
                if (qty == null || qty <= 0 || price == null) return;

                Navigator.pop(ctx);
                final ok = await widget.controller.recordStockPurchase(
                  product: product,
                  quantity: qty,
                  unitPurchasePrice: price,
                  fundingSource: source,
                  newDefaultSellingPrice: selling,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? "Stock approvisionné"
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
      ),
    );
  }
}

class _PurchaseHistoryTab extends StatelessWidget {
  final List<CashTransaction> purchases;
  final String searchQuery;
  final void Function(CashTransaction tx) onEdit;
  final void Function(CashTransaction tx) onDelete;

  const _PurchaseHistoryTab({
    required this.purchases,
    required this.searchQuery,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final totalPurchases = purchases.fold<double>(
      0,
      (sum, tx) => sum + tx.amountOut,
    );

    return Column(
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.orange.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Text(
                "Total des achats de stock",
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              Text(
                CurrencyDateUtils.formatAriary(totalPurchases),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade800,
                    ),
              ),
            ],
          ),
        ),
        Expanded(
          child: purchases.isEmpty
              ? Center(
                  child: Text(
                    searchQuery.trim().isEmpty
                        ? "Aucun achat de stock enregistré"
                        : "Aucun achat trouvé pour $searchQuery",
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: purchases.length,
                  itemBuilder: (_, i) {
                    final tx = purchases[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.orange.withValues(alpha: 0.15),
                          child: Icon(Icons.shopping_cart_checkout,
                              color: Colors.orange.shade800),
                        ),
                        title: Text(tx.label),
                        subtitle: Text(
                          "${tx.date} • ${tx.fundingSource.label}",
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              "- ${CurrencyDateUtils.formatAriary(tx.amountOut)}",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.red.shade700,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              tooltip: "Modifier l'achat",
                              onPressed: () => onEdit(tx),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20),
                              tooltip: "Supprimer l'achat",
                              onPressed: () => onDelete(tx),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
