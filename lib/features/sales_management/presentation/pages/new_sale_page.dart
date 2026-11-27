import "package:flutter/material.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../domain/entities/client.dart";
import "../../domain/entities/product.dart";
import "../state/sales_controller.dart";

class NewSalePage extends StatefulWidget {
  final SalesController controller;

  const NewSalePage({super.key, required this.controller});

  @override
  State<NewSalePage> createState() => _NewSalePageState();
}

class _NewSalePageState extends State<NewSalePage> {
  final _formKey = GlobalKey<FormState>();
  Client? _selectedClient;
  Product? _selectedProduct;
  final _quantityCtrl = TextEditingController(text: "1");
  final _marginCtrl = TextEditingController();
  final _durationCtrl = TextEditingController(text: "30");

  int get _quantity => int.tryParse(_quantityCtrl.text) ?? 0;
  double get _margin => double.tryParse(_marginCtrl.text.replaceAll(" ", "")) ?? 0;
  int get _duration => int.tryParse(_durationCtrl.text) ?? 0;

  double get _unitPrice =>
      (_selectedProduct?.purchasePrice ?? 0) + _margin;
  double get _totalPrice => _unitPrice * _quantity;
  double get _daily => _duration > 0 ? _totalPrice / _duration : 0;
  DateTime? get _endDate {
    if (_duration <= 0) return null;
    return CurrencyDateUtils.calculateEndDate(DateTime.now(), _duration);
  }

  @override
  void dispose() {
    _quantityCtrl.dispose();
    _marginCtrl.dispose();
    _durationCtrl.dispose();
    super.dispose();
  }

  void _onProductChanged(Product? p) {
    setState(() {
      _selectedProduct = p;
      if (p != null) {
        _marginCtrl.text = p.defaultUnitMargin.round().toString();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;

    return Scaffold(
      appBar: AppBar(title: const Text("Nouvelle Vente à Crédit")),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<Client>(
              value: _selectedClient,
              decoration: InputDecoration(
                labelText: "Client *",
                prefixIcon: const Icon(Icons.person),
                helperText: _selectedClient != null
                    ? "Note : ${_selectedClient!.note.label} • Statut : ${_selectedClient!.status.label}"
                    : null,
              ),
              items: c.clients
                  .map(
                    (cl) => DropdownMenuItem(
                      value: cl,
                      child: Text("${cl.name} (${cl.status.label})"),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _selectedClient = v),
              validator: (v) => v == null ? "Sélectionnez un client" : null,
            ),
            const SizedBox(height: 16),

            DropdownButtonFormField<Product>(
              value: _selectedProduct,
              decoration: const InputDecoration(
                labelText: "Produit / Pack *",
                prefixIcon: Icon(Icons.inventory_2),
              ),
              items: c.products
                  .map(
                    (p) => DropdownMenuItem(
                      value: p,
                      child: Text(
                        "${p.name} (stock: ${p.stockAvailable})",
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _onProductChanged,
              validator: (v) => v == null ? "Sélectionnez un produit" : null,
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _quantityCtrl,
              decoration: const InputDecoration(
                labelText: "Quantité *",
                prefixIcon: Icon(Icons.numbers),
              ),
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final q = int.tryParse(v ?? "");
                if (q == null || q <= 0) return "Quantité invalide";
                if (_selectedProduct != null && q > _selectedProduct!.stockAvailable) {
                  return "Stock insuffisant (${_selectedProduct!.stockAvailable})";
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _marginCtrl,
              decoration: InputDecoration(
                labelText: "Marge unitaire personnalisée (Ar) *",
                prefixIcon: const Icon(Icons.attach_money),
                helperText: _selectedProduct != null
                    ? "Prix d\'achat figé : ${CurrencyDateUtils.formatAriary(_selectedProduct!.purchasePrice)}"
                    : null,
              ),
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              validator: (v) {
                if (double.tryParse(v?.replaceAll(" ", "") ?? "") == null) {
                  return "Marge invalide";
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _durationCtrl,
              decoration: const InputDecoration(
                labelText: "Durée (jours ouvrés) *",
                prefixIcon: Icon(Icons.calendar_today),
                helperText: "Dimanches et jours fériés exclus",
              ),
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              validator: (v) {
                final d = int.tryParse(v ?? "");
                if (d == null || d <= 0) return "Durée invalide";
                return null;
              },
            ),
            const SizedBox(height: 24),

            if (_selectedProduct != null && _duration > 0 && _quantity > 0)
              Card(
                color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Prévisualisation",
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const Divider(),
                      _previewRow("Prix unitaire", CurrencyDateUtils.formatAriary(_unitPrice)),
                      _previewRow("Prix total", CurrencyDateUtils.formatAriary(_totalPrice)),
                      _previewRow("Versement quotidien", CurrencyDateUtils.formatAriary(_daily)),
                      _previewRow(
                        "Date de fin prévue",
                        _endDate != null ? CurrencyDateUtils.toIsoDate(_endDate!) : "—",
                      ),
                      _previewRow(
                        "Marge totale contrat",
                        CurrencyDateUtils.formatAriary(_margin * _quantity),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 32),

            FilledButton.icon(
              onPressed: _submit,
              icon: const Icon(Icons.check),
              label: const Text("Créer la vente"),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedClient == null || _selectedProduct == null) return;

    final sale = await widget.controller.createSale(
      client: _selectedClient!,
      product: _selectedProduct!,
      quantity: _quantity,
      customUnitMargin: _margin,
      durationDays: _duration,
    );

    if (!mounted) return;

    if (sale != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Vente créée avec succès")),
      );
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.controller.errorMessage ?? "Erreur lors de la création"),
        ),
      );
    }
  }
}
