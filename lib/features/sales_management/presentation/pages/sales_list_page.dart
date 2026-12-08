import "package:flutter/material.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../domain/entities/sale.dart";
import "../../domain/entities/client.dart";
import "../../domain/entities/product.dart";
import "../../domain/services/client_note_evaluator.dart";
import "../state/sales_controller.dart";
import "contract_detail_page.dart";

class SalesListPage extends StatefulWidget {
  final SalesController controller;

  const SalesListPage({super.key, required this.controller});

  @override
  State<SalesListPage> createState() => _SalesListPageState();
}

class _SalesListPageState extends State<SalesListPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _filter = "all"; // all | active | paid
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

  void _openContractDetail(BuildContext context, Sale sale) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ContractDetailPage(
          saleId: sale.id,
          controller: widget.controller,
        ),
      ),
    );
  }

  List<Sale> get _filteredSales {
    final all = widget.controller.sales;
    Iterable<Sale> result;
    switch (_filter) {
      case "active":
        result = all.where((s) => !s.isFullyPaid);
        break;
      case "paid":
        result = all.where((s) => s.isFullyPaid);
        break;
      default:
        result = all;
    }

    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return result.toList();

    return result.where((s) {
      return s.clientName.toLowerCase().contains(q) ||
          s.productName.toLowerCase().contains(q) ||
          s.id.toLowerCase().contains(q);
    }).toList();
  }

  List<Client> get _filteredClients {
    final all = widget.controller.clients;
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return all;

    // Permet aussi de retrouver un client par les produits achetés dans ses ventes
    final matchingClientIdsFromSales = widget.controller.sales
        .where((s) => s.productName.toLowerCase().contains(q))
        .map((s) => s.clientId)
        .toSet();

    return all.where((cl) {
      return cl.name.toLowerCase().contains(q) ||
          (cl.phone ?? "").toLowerCase().contains(q) ||
          (cl.address ?? "").toLowerCase().contains(q) ||
          matchingClientIdsFromSales.contains(cl.id);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Clients & Crédits"),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: "Ventes"),
            Tab(text: "Annuaire"),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: _tabController.index == 0
                    ? "Rechercher par client, produit ou réf..."
                    : "Rechercher un client, quartier ou produit...",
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
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: "all", label: Text("Tous")),
                          ButtonSegment(value: "active", label: Text("En cours")),
                          ButtonSegment(value: "paid", label: Text("Soldés")),
                        ],
                        selected: {_filter},
                        onSelectionChanged: (s) => setState(() => _filter = s.first),
                      ),
                    ),
                    Expanded(
                      child: c.isLoading && c.sales.isEmpty
                          ? const Center(child: CircularProgressIndicator())
                          : _filteredSales.isEmpty
                              ? Center(
                                  child: Text(
                                    _searchQuery.trim().isEmpty
                                        ? "Aucune vente"
                                        : "Aucune vente trouvé pour $_searchQuery",
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _filteredSales.length,
                                  itemBuilder: (_, i) {
                                    final sale = _filteredSales[i];
                                    return _SaleTile(
                                      sale: sale,
                                      onTap: () => _openContractDetail(context, sale),
                                      onEdit: () => _showEditSaleDialog(context, sale),
                                      onDelete: () => _confirmDeleteSale(context, sale),
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
                _ClientsTab(
                  controller: c,
                  clients: _filteredClients,
                  searchQuery: _searchQuery,
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: _tabController.index == 1
          ? FloatingActionButton(
              heroTag: "fb_sales_list_page_1",
              onPressed: () => _showClientDialog(context),
              child: const Icon(Icons.person_add),
            )
          : null,
    );
  }

  Future<void> _confirmDeleteSale(BuildContext context, Sale sale) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Supprimer la vente"),
        content: Text(
          "Supprimer la vente de ${sale.clientName} (${sale.productName} x${sale.quantity}) ? Le stock sera restauré.",
        ),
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

    final ok = await widget.controller.deleteSale(sale);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? "Vente supprimée"
                : widget.controller.errorMessage ?? "Erreur lors de la suppression",
          ),
        ),
      );
    }
  }

  void _showEditSaleDialog(BuildContext context, Sale sale) {
    final c = widget.controller;

    Client selectedClient = c.clients.firstWhere(
      (cl) => cl.id == sale.clientId,
      orElse: () => Client(id: sale.clientId, name: sale.clientName),
    );
    Product selectedProduct = c.products.firstWhere(
      (p) => p.id == sale.productId,
      orElse: () => Product(
        id: sale.productId,
        name: sale.productName,
        isPack: false,
        purchasePrice: sale.purchasePriceSnapshot,
        defaultSellingPrice: sale.unitSellingPrice,
        stockAvailable: 0,
      ),
    );

    DateTime selectedStartDate = CurrencyDateUtils.parseIsoDate(sale.startDate);
    final qtyCtrl = TextEditingController(text: sale.quantity.toString());
    final unitPriceCtrl =
        TextEditingController(text: sale.unitSellingPrice.round().toString());
    final marginCtrl =
        TextEditingController(text: sale.customUnitMargin.round().toString());
    bool syncingFromPrice = false;
    bool syncingFromMargin = false;

    final clientOptions = <Client>[
      ...c.clients,
      if (!c.clients.any((cl) => cl.id == selectedClient.id)) selectedClient,
    ];
    final productOptions = <Product>[
      ...c.products,
      if (!c.products.any((p) => p.id == selectedProduct.id)) selectedProduct,
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void onPriceEdited(String raw) {
            if (syncingFromMargin) return;
            syncingFromPrice = true;
            final price = double.tryParse(raw.replaceAll(" ", ""));
            if (price != null) {
              final newMargin = price - selectedProduct.purchasePrice;
              marginCtrl.text = newMargin.round().toString();
            }
            syncingFromPrice = false;
            setLocal(() {});
          }

          void onMarginEdited(String raw) {
            if (syncingFromPrice) return;
            syncingFromMargin = true;
            final margin = double.tryParse(raw.replaceAll(" ", ""));
            if (margin != null) {
              final newPrice = selectedProduct.purchasePrice + margin;
              unitPriceCtrl.text = newPrice.round().toString();
            }
            syncingFromMargin = false;
            setLocal(() {});
          }

          return AlertDialog(
            title: const Text("Modifier la vente"),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today),
                    title: const Text("Date de début"),
                    subtitle: Text(CurrencyDateUtils.toIsoDate(selectedStartDate)),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedStartDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setLocal(() => selectedStartDate = picked);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: selectedClient.id,
                    decoration: const InputDecoration(labelText: "Client"),
                    items: clientOptions
                        .map(
                          (cl) => DropdownMenuItem(
                            value: cl.id,
                            child: Text(cl.name, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setLocal(() {
                        selectedClient =
                            clientOptions.firstWhere((cl) => cl.id == id);
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedProduct.id,
                    decoration: const InputDecoration(labelText: "Produit / Pack"),
                    items: productOptions
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.name, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setLocal(() {
                        selectedProduct =
                            productOptions.firstWhere((p) => p.id == id);
                        final unitPrice =
                            double.tryParse(unitPriceCtrl.text.replaceAll(" ", "")) ??
                                sale.unitSellingPrice;
                        marginCtrl.text =
                            (unitPrice - selectedProduct.purchasePrice)
                                .round()
                                .toString();
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyCtrl,
                    decoration: const InputDecoration(labelText: "Quantité"),
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setLocal(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: unitPriceCtrl,
                    decoration: const InputDecoration(labelText: "Prix unitaire (Ar)"),
                    keyboardType: TextInputType.number,
                    onChanged: onPriceEdited,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: marginCtrl,
                    decoration: const InputDecoration(labelText: "Marge unitaire (Ar)"),
                    keyboardType: TextInputType.number,
                    onChanged: onMarginEdited,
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
                  final qty = int.tryParse(qtyCtrl.text) ?? sale.quantity;
                  final unitPrice = double.tryParse(
                        unitPriceCtrl.text.replaceAll(" ", ""),
                      ) ??
                      sale.unitSellingPrice;
                  final margin = double.tryParse(
                        marginCtrl.text.replaceAll(" ", ""),
                      ) ??
                      sale.customUnitMargin;

                  if (qty <= 0 || unitPrice < 0) return;
                  Navigator.pop(ctx);

                  final updated = await widget.controller.updateSale(
                    originalSale: sale,
                    newStartDate: selectedStartDate,
                    newClient: selectedClient,
                    newProduct: selectedProduct,
                    newQuantity: qty,
                    newUnitSellingPrice: unitPrice,
                    newCustomUnitMargin: margin,
                  );

                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          updated != null
                              ? "Vente mise à jour"
                              : widget.controller.errorMessage ?? "Erreur",
                        ),
                      ),
                    );
                  }
                },
                child: const Text("Enregistrer"),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showClientDialog(BuildContext context, {Client? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? "");
    final phoneCtrl = TextEditingController(text: existing?.phone ?? "");
    final addressCtrl = TextEditingController(text: existing?.address ?? "");
    ClientNote selectedNote = existing?.note ?? ClientNote.satisfaisant;
    ClientStatus selectedStatus = existing?.status ?? ClientStatus.actif;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? "Nouveau client" : "Modifier le client"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: "Nom *"),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  decoration: const InputDecoration(labelText: "Téléphone"),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(labelText: "Adresse / Quartier"),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ClientNote>(
                  value: selectedNote,
                  decoration: const InputDecoration(labelText: "Note"),
                  items: ClientNote.values
                      .map((n) => DropdownMenuItem(value: n, child: Text(n.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => selectedNote = v);
                  },
                ),
                if (existing != null) ...[
                  const SizedBox(height: 8),
                  Builder(
                    builder: (_) {
                      final ClientNoteEvaluation eval =
                          widget.controller.evaluateClientNote(existing);
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(ctx)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Suggestion auto : ${eval.suggestedNote.label}",
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              eval.summaryReason,
                              style: Theme.of(ctx).textTheme.bodySmall,
                            ),
                            if (selectedNote != eval.suggestedNote)
                              TextButton.icon(
                                onPressed: () => setLocal(
                                  () => selectedNote = eval.suggestedNote,
                                ),
                                icon: const Icon(Icons.auto_fix_high, size: 16),
                                label: Text(
                                  "Appliquer (${eval.suggestedNote.label})",
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<ClientStatus>(
                  value: selectedStatus,
                  decoration: const InputDecoration(labelText: "Statut"),
                  items: ClientStatus.values
                      .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => selectedStatus = v);
                  },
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
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                if (existing == null) {
                  final client = await widget.controller.addClient(
                    name: nameCtrl.text,
                    phone: phoneCtrl.text,
                    address: addressCtrl.text,
                    note: selectedNote,
                    status: selectedStatus,
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          client != null
                              ? "Client ajouté"
                              : widget.controller.errorMessage ?? "Erreur",
                        ),
                      ),
                    );
                  }
                } else {
                  final updated = existing.copyWith(
                    name: nameCtrl.text.trim(),
                    phone: phoneCtrl.text.trim(),
                    address: addressCtrl.text.trim(),
                    note: selectedNote,
                    status: selectedStatus,
                  );
                  final ok = await widget.controller.updateClient(updated);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? "Client mis à jour"
                              : widget.controller.errorMessage ?? "Erreur",
                        ),
                      ),
                    );
                  }
                }
              },
              child: const Text("Enregistrer"),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteClient(BuildContext context, Client client) async {
    if (widget.controller.clientHasContracts(client.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Suppression impossible : ce client a déjà une vente."),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Supprimer le client"),
        content: Text("Supprimer définitivement ${client.name} ?"),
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

    final ok = await widget.controller.deleteClient(client.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? "Client supprimé"
                : widget.controller.errorMessage ?? "Erreur lors de la suppression",
          ),
        ),
      );
    }
  }
}

class _SaleTile extends StatelessWidget {
  final Sale sale;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _SaleTile({
    required this.sale,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isPaid = sale.isFullyPaid;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Text(sale.clientName, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("${sale.productName} (x${sale.quantity}) • Début ${sale.startDate}"),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: sale.progressRatio,
              borderRadius: BorderRadius.circular(4),
              color: isPaid ? Colors.green : null,
            ),
            const SizedBox(height: 4),
            Text(
              "Marge prorata : ${CurrencyDateUtils.formatAriary(sale.proratedMarginEarned)}",
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.blue.shade800,
                  ),
            ),
            Text(
              isPaid
                  ? "Gain réalisé : ${CurrencyDateUtils.formatAriary(sale.realizedGain)} • Soldé"
                  : "Gain réalisé : ${CurrencyDateUtils.formatAriary(sale.realizedGain)} • Reste ${CurrencyDateUtils.formatAriary(sale.remainingBalance)} • Fin ${sale.endDate}",
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Chip(
              label: Text(sale.status),
              backgroundColor: isPaid
                  ? Colors.green.withValues(alpha: 0.15)
                  : Colors.orange.withValues(alpha: 0.15),
              labelStyle: TextStyle(
                color: isPaid ? Colors.green.shade800 : Colors.orange.shade800,
                fontSize: 12,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: "Modifier la vente",
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: "Supprimer la vente",
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _ClientsTab extends StatelessWidget {
  final SalesController controller;
  final List<Client> clients;
  final String searchQuery;

  const _ClientsTab({
    required this.controller,
    required this.clients,
    required this.searchQuery,
  });

  Color _noteColor(ClientNote note) {
    switch (note) {
      case ClientNote.satisfaisant:
        return Colors.green.shade700;
      case ClientNote.passable:
        return Colors.orange.shade800;
      case ClientNote.insuffisant:
        return Colors.red.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (clients.isEmpty) {
      return Center(
        child: Text(
          searchQuery.trim().isEmpty
              ? "Aucun client enregistré"
              : "Aucun client trouvé pour $searchQuery",
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: clients.length,
      itemBuilder: (_, i) {
        final client = clients[i];
        final isActif = client.status == ClientStatus.actif;
        final hasContracts = controller.clientHasContracts(client.id);
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              child: Text(client.name.isNotEmpty ? client.name[0].toUpperCase() : "?"),
            ),
            title: Row(
              children: [
                Expanded(child: Text(client.name)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isActif
                        ? Colors.green.withValues(alpha: 0.12)
                        : Colors.grey.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    client.status.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isActif ? Colors.green.shade800 : Colors.grey.shade700,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((client.phone != null && client.phone!.isNotEmpty) ||
                    (client.address != null && client.address!.isNotEmpty))
                  Text(
                    [
                      if (client.phone != null && client.phone!.isNotEmpty) client.phone,
                      if (client.address != null && client.address!.isNotEmpty) client.address,
                    ].join(" • "),
                  ),
                Text(
                  "Note : ${client.note.label}",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _noteColor(client.note),
                  ),
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () {
                    final parentState = context.findAncestorStateOfType<_SalesListPageState>();
                    parentState?._showClientDialog(context, existing: client);
                  },
                ),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: hasContracts ? Colors.grey : null,
                  ),
                  tooltip: hasContracts
                      ? "Client lié à une vente"
                      : "Supprimer le client",
                  onPressed: () {
                    final parentState = context.findAncestorStateOfType<_SalesListPageState>();
                    parentState?._confirmDeleteClient(context, client);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
