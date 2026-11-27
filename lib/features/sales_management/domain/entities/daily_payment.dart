/// Entité Paiement journalier.
class DailyPayment {
  final String id;
  final String saleId;
  final String clientName;
  final String productName;
  final String paymentDate; // ISO YYYY-MM-DD
  final double amountPaid;
  final double marginEarned;

  const DailyPayment({
    required this.id,
    required this.saleId,
    required this.clientName,
    required this.productName,
    required this.paymentDate,
    required this.amountPaid,
    required this.marginEarned,
  });

  DailyPayment copyWith({
    String? id,
    String? saleId,
    String? clientName,
    String? productName,
    String? paymentDate,
    double? amountPaid,
    double? marginEarned,
  }) {
    return DailyPayment(
      id: id ?? this.id,
      saleId: saleId ?? this.saleId,
      clientName: clientName ?? this.clientName,
      productName: productName ?? this.productName,
      paymentDate: paymentDate ?? this.paymentDate,
      amountPaid: amountPaid ?? this.amountPaid,
      marginEarned: marginEarned ?? this.marginEarned,
    );
  }

  @override
  String toString() => "DailyPayment(id: $id, amount: $amountPaid, margin: $marginEarned)";
}
