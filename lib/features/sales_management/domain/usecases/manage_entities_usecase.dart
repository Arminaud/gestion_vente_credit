import "../entities/product.dart";
import "../entities/client.dart";
import "../entities/cash_transaction.dart";
import "../repositories/sales_management_repository.dart";
import "../../../../core/utils/currency_date_utils.dart";
import "../../../../core/utils/sequential_id_generator.dart";

/// Use Case : Gestion CRUD des entités (clients, produits) + retrait de bénéfice.
class ManageEntitiesUseCase {
  final SalesManagementRepository repository;

  ManageEntitiesUseCase(this.repository);

  // ---------- Clients ----------
  Future<Client> createClient({
    required String name,
    String? phone,
    String? address,
    ClientNote note = ClientNote.satisfaisant,
    ClientStatus status = ClientStatus.actif,
  }) async {
    if (name.trim().isEmpty) {
      throw Exception("Le nom du client est obligatoire.");
    }
    final nextId = await SequentialIdGenerator.nextClientId();
    final client = Client(
      id: nextId,
      name: name.trim(),
      phone: phone?.trim(),
      address: address?.trim(),
      note: note,
      status: status,
    );
    await repository.insertClient(client);
    return client;
  }

  Future<void> updateClient(Client client) async {
    if (client.name.trim().isEmpty) {
      throw Exception("Le nom du client est obligatoire.");
    }
    await repository.updateClient(client);
  }

  Future<void> deleteClient(String id) async {
    final clientSales = await repository.getSalesByClient(id);
    if (clientSales.isNotEmpty) {
      throw Exception(
        "Impossible de supprimer ce client : il possède déjà une ou plusieurs ventes.",
      );
    }
    await repository.deleteClient(id);
  }

  // ---------- Products ----------
  Future<Product> createProduct({
    required String name,
    required bool isPack,
    required double purchasePrice,
    required double defaultSellingPrice,
    int initialStock = 0,
  }) async {
    if (name.trim().isEmpty) {
      throw Exception("Le nom du produit est obligatoire.");
    }
    if (purchasePrice < 0 || defaultSellingPrice < 0) {
      throw Exception("Les prix ne peuvent pas être négatifs.");
    }
    final nextId = await SequentialIdGenerator.nextProductId(isPack: isPack);
    final product = Product(
      id: nextId,
      name: name.trim(),
      isPack: isPack,
      purchasePrice: purchasePrice,
      defaultSellingPrice: defaultSellingPrice,
      stockAvailable: initialStock,
    );
    await repository.insertProduct(product);
    return product;
  }

  Future<void> updateProduct(Product product) async {
    await repository.updateProduct(product);
  }

  Future<void> deleteProduct(String id) async {
    final allSales = await repository.getAllSales();
    final isUsed = allSales.any((s) => s.productId == id);
    if (isUsed) {
      throw Exception(
        "Impossible de supprimer ce produit : il a déjà été utilisé dans des ventes.",
      );
    }
    await repository.deleteProduct(id);
  }

  // ---------- Retrait de bénéfice ----------
  Future<CashTransaction> withdrawProfit({
    required double amount,
    String? label,
    DateTime? date,
  }) async {
    if (amount <= 0) {
      throw Exception("Le montant du retrait doit être positif.");
    }
    final balance = await repository.getCashBalance();
    if (amount > balance) {
      throw Exception(
        "Solde insuffisant. Disponible : ${balance.toStringAsFixed(0)} Ar",
      );
    }

    final dateIso = CurrencyDateUtils.toIsoDate(date ?? DateTime.now());
    final nextTxId = await SequentialIdGenerator.nextCashTransactionId();
    final tx = CashTransaction(
      id: nextTxId,
      date: dateIso,
      operationType: CashOperationType.retraitBenefice,
      fundingSource: FundingSource.caisseRemboursements,
      label: label?.trim().isNotEmpty == true
          ? label!.trim()
          : "Retrait de bénéfice",
      amountIn: 0.0,
      amountOut: amount,
    );
    await repository.insertCashTransaction(tx);
    return tx;
  }
}
