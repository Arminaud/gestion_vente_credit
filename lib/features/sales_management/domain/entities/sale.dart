/// Entité Vente.
class Sale {
  final String id;
  final String startDate; // ISO YYYY-MM-DD
  final String endDate;   // ISO YYYY-MM-DD
  final String clientId;
  final String clientName;
  final String productId;
  final String productName;
  final int quantity;
  final double purchasePriceSnapshot;
  final double customUnitMargin;
  final double unitSellingPrice;
  final double totalSellingPrice;
  final int durationDays;
  final double dailyInstallment;
  final double totalPaid;

  const Sale({
    required this.id,
    required this.startDate,
    required this.endDate,
    required this.clientId,
    required this.clientName,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.purchasePriceSnapshot,
    required this.customUnitMargin,
    required this.unitSellingPrice,
    required this.totalSellingPrice,
    required this.durationDays,
    required this.dailyInstallment,
    this.totalPaid = 0.0,
  });

  double get remainingBalance =>
      (totalSellingPrice - totalPaid).clamp(0.0, double.infinity);

  /// Marge totale potentielle de la vente (marge unitaire * quantité).
  double get totalMargin => customUnitMargin * quantity;

  /// Marge encaissée au prorata sur cette vente :
  /// Total Payé * (Marge Totale Vente / Prix Vente Total Vente).
  double get proratedMarginEarned {
    if (totalSellingPrice <= 0 || totalMargin <= 0 || totalPaid <= 0) return 0.0;
    final ratio = (totalPaid / totalSellingPrice).clamp(0.0, 1.0);
    return totalMargin * ratio;
  }

  /// Gain réalisé : uniquement acquis lorsque la vente est soldée (Reste à payer <= 0.01).
  double get realizedGain => isFullyPaid ? totalMargin : 0.0;

  double get progressRatio =>
      totalSellingPrice > 0 ? (totalPaid / totalSellingPrice).clamp(0.0, 1.0) : 0.0;

  bool get isFullyPaid => remainingBalance <= 0.01;

  String get status => isFullyPaid ? "Soldé" : "En cours";

  Sale copyWith({
    String? id,
    String? startDate,
    String? endDate,
    String? clientId,
    String? clientName,
    String? productId,
    String? productName,
    int? quantity,
    double? purchasePriceSnapshot,
    double? customUnitMargin,
    double? unitSellingPrice,
    double? totalSellingPrice,
    int? durationDays,
    double? dailyInstallment,
    double? totalPaid,
  }) {
    return Sale(
      id: id ?? this.id,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      clientId: clientId ?? this.clientId,
      clientName: clientName ?? this.clientName,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      quantity: quantity ?? this.quantity,
      purchasePriceSnapshot: purchasePriceSnapshot ?? this.purchasePriceSnapshot,
      customUnitMargin: customUnitMargin ?? this.customUnitMargin,
      unitSellingPrice: unitSellingPrice ?? this.unitSellingPrice,
      totalSellingPrice: totalSellingPrice ?? this.totalSellingPrice,
      durationDays: durationDays ?? this.durationDays,
      dailyInstallment: dailyInstallment ?? this.dailyInstallment,
      totalPaid: totalPaid ?? this.totalPaid,
    );
  }

  @override
  String toString() =>
      "Sale(id: $id, client: $clientName, productName: $productName, remaining: $remainingBalance, status: $status)";
}
