/// Mouvement de stock d'un produit (entrée achat, sortie vente, ajustement).
class StockMovement {
  final String id;
  final String date; // ISO YYYY-MM-DD
  final String productId;
  final String productName;
  final String movementType; // ex. "ACHAT", "VENTE", "AJUSTEMENT"
  final int quantity;
  final double unitCost;
  final double totalAmount;
  final String? referenceId;
  final String? note;
  final String syncStatus;
  final String? updatedAt;
  final int isDeleted;

  const StockMovement({
    required this.id,
    required this.date,
    required this.productId,
    required this.productName,
    required this.movementType,
    required this.quantity,
    this.unitCost = 0.0,
    this.totalAmount = 0.0,
    this.referenceId,
    this.note,
    this.syncStatus = "synced",
    this.updatedAt,
    this.isDeleted = 0,
  });

  /// Référence produit suivie du nom produit.
  String get productLabel {
    final ref = productId.trim();
    final name = productName.trim();
    if (ref.isEmpty) return name;
    if (name.isEmpty) return ref;
    return "$ref — $name";
  }

  StockMovement copyWith({
    String? id,
    String? date,
    String? productId,
    String? productName,
    String? movementType,
    int? quantity,
    double? unitCost,
    double? totalAmount,
    String? referenceId,
    String? note,
    String? syncStatus,
    String? updatedAt,
    int? isDeleted,
  }) {
    return StockMovement(
      id: id ?? this.id,
      date: date ?? this.date,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      movementType: movementType ?? this.movementType,
      quantity: quantity ?? this.quantity,
      unitCost: unitCost ?? this.unitCost,
      totalAmount: totalAmount ?? this.totalAmount,
      referenceId: referenceId ?? this.referenceId,
      note: note ?? this.note,
      syncStatus: syncStatus ?? this.syncStatus,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  @override
  String toString() =>
      "StockMovement(id: $id, product: $productLabel, type: $movementType, qty: $quantity, date: $date)";
}
