/// Entité Produit / Pack du domaine.
class Product {
  final String id;
  final String name;
  final bool isPack;
  final double purchasePrice;
  final double defaultSellingPrice;
  final int stockAvailable;

  const Product({
    required this.id,
    required this.name,
    required this.isPack,
    required this.purchasePrice,
    required this.defaultSellingPrice,
    required this.stockAvailable,
  });

  /// Marge unitaire par défaut = prix de vente conseillé - prix d'achat.
  double get defaultUnitMargin => defaultSellingPrice - purchasePrice;

  Product copyWith({
    String? id,
    String? name,
    bool? isPack,
    double? purchasePrice,
    double? defaultSellingPrice,
    int? stockAvailable,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      isPack: isPack ?? this.isPack,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      defaultSellingPrice: defaultSellingPrice ?? this.defaultSellingPrice,
      stockAvailable: stockAvailable ?? this.stockAvailable,
    );
  }

  @override
  String toString() => "Product(id: $id, name: $name, stock: $stockAvailable)";
}
