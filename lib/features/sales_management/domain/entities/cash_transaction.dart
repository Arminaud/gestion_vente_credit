/// Types d'opération du journal de caisse.
enum CashOperationType {
  apportCapital("Apport Capital"),
  achatStock("Achat Stock"),
  encaissementClient("Encaissement Client"),
  retraitBenefice("Retrait Bénéfice");

  final String label;
  const CashOperationType(this.label);

  static CashOperationType fromString(String value) {
    return CashOperationType.values.firstWhere(
      (e) => e.label == value,
      orElse: () => CashOperationType.apportCapital,
    );
  }
}

/// Sources de financement.
enum FundingSource {
  fondsPropres("Fonds propres"),
  caisseRemboursements("Caisse Remboursements");

  final String label;
  const FundingSource(this.label);

  static FundingSource fromString(String value) {
    return FundingSource.values.firstWhere(
      (e) => e.label == value,
      orElse: () => FundingSource.fondsPropres,
    );
  }
}

/// Entité Transaction du Journal de Caisse.
class CashTransaction {
  final String id;
  final String date; // ISO YYYY-MM-DD
  final CashOperationType operationType;
  final FundingSource fundingSource;
  final String label;
  final double amountIn;
  final double amountOut;

  const CashTransaction({
    required this.id,
    required this.date,
    required this.operationType,
    required this.fundingSource,
    required this.label,
    this.amountIn = 0.0,
    this.amountOut = 0.0,
  });

  double get netAmount => amountIn - amountOut;

  CashTransaction copyWith({
    String? id,
    String? date,
    CashOperationType? operationType,
    FundingSource? fundingSource,
    String? label,
    double? amountIn,
    double? amountOut,
  }) {
    return CashTransaction(
      id: id ?? this.id,
      date: date ?? this.date,
      operationType: operationType ?? this.operationType,
      fundingSource: fundingSource ?? this.fundingSource,
      label: label ?? this.label,
      amountIn: amountIn ?? this.amountIn,
      amountOut: amountOut ?? this.amountOut,
    );
  }

  @override
  String toString() =>
      "CashTransaction(id: $id, type: ${operationType.label}, net: $netAmount)";
}
