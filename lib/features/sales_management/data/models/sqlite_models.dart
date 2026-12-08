import "../../domain/entities/product.dart";
import "../../domain/entities/client.dart";
import "../../domain/entities/sale.dart";
import "../../domain/entities/daily_payment.dart";
import "../../domain/entities/cash_transaction.dart";
import "../../domain/entities/stock_movement.dart";

/// Extensions de mapping Map <-> Entités pour SQLite.
extension ProductMapper on Product {
  Map<String, dynamic> toMap() => {
        "id": id,
        "name": name,
        "is_pack": isPack ? 1 : 0,
        "purchase_price": purchasePrice,
        "default_selling_price": defaultSellingPrice,
        "stock_available": stockAvailable,
      };

  static Product fromMap(Map<String, dynamic> map) => Product(
        id: map["id"] as String,
        name: map["name"] as String,
        isPack: (map["is_pack"] as int) == 1,
        purchasePrice: (map["purchase_price"] as num).toDouble(),
        defaultSellingPrice: (map["default_selling_price"] as num).toDouble(),
        stockAvailable: map["stock_available"] as int,
      );
}

extension ClientMapper on Client {
  Map<String, dynamic> toMap() => {
        "id": id,
        "name": name,
        "phone": phone,
        "address": address,
        "note": note.label,
        "status": status.label,
      };

  static Client fromMap(Map<String, dynamic> map) => Client(
        id: map["id"] as String,
        name: map["name"] as String,
        phone: map["phone"] as String?,
        address: map["address"] as String?,
        note: ClientNote.fromString(map["note"] as String?),
        status: ClientStatus.fromString(map["status"] as String?),
      );
}

extension SaleMapper on Sale {
  Map<String, dynamic> toMap() => {
        "id": id,
        "start_date": startDate,
        "end_date": endDate,
        "client_id": clientId,
        "client_name": clientName,
        "product_id": productId,
        "product_name": productName,
        "quantity": quantity,
        "purchase_price_snapshot": purchasePriceSnapshot,
        "custom_unit_margin": customUnitMargin,
        "unit_selling_price": unitSellingPrice,
        "total_selling_price": totalSellingPrice,
        "duration_days": durationDays,
        "daily_installment": dailyInstallment,
        "total_paid": totalPaid,
      };

  static Sale fromMap(Map<String, dynamic> map) => Sale(
        id: map["id"] as String,
        startDate: map["start_date"] as String,
        endDate: map["end_date"] as String,
        clientId: map["client_id"] as String,
        clientName: map["client_name"] as String,
        productId: map["product_id"] as String,
        productName: map["product_name"] as String,
        quantity: map["quantity"] as int,
        purchasePriceSnapshot: (map["purchase_price_snapshot"] as num).toDouble(),
        customUnitMargin: (map["custom_unit_margin"] as num).toDouble(),
        unitSellingPrice: (map["unit_selling_price"] as num).toDouble(),
        totalSellingPrice: (map["total_selling_price"] as num).toDouble(),
        durationDays: map["duration_days"] as int,
        dailyInstallment: (map["daily_installment"] as num).toDouble(),
        totalPaid: (map["total_paid"] as num).toDouble(),
      );
}

extension DailyPaymentMapper on DailyPayment {
  Map<String, dynamic> toMap() => {
        "id": id,
        "sale_id": saleId,
        "client_name": clientName,
        "product_name": productName,
        "payment_date": paymentDate,
        "amount_paid": amountPaid,
        "margin_earned": marginEarned,
      };

  static DailyPayment fromMap(Map<String, dynamic> map) => DailyPayment(
        id: map["id"] as String,
        saleId: map["sale_id"] as String,
        clientName: map["client_name"] as String,
        productName: map["product_name"] as String,
        paymentDate: map["payment_date"] as String,
        amountPaid: (map["amount_paid"] as num).toDouble(),
        marginEarned: (map["margin_earned"] as num).toDouble(),
      );
}

extension CashTransactionMapper on CashTransaction {
  Map<String, dynamic> toMap() => {
        "id": id,
        "date": date,
        "operation_type": operationType.label,
        "funding_source": fundingSource.label,
        "label": label,
        "amount_in": amountIn,
        "amount_out": amountOut,
      };

  static CashTransaction fromMap(Map<String, dynamic> map) => CashTransaction(
        id: map["id"] as String,
        date: map["date"] as String,
        operationType: CashOperationType.fromString(map["operation_type"] as String),
        fundingSource: FundingSource.fromString(map["funding_source"] as String),
        label: map["label"] as String,
        amountIn: (map["amount_in"] as num).toDouble(),
        amountOut: (map["amount_out"] as num).toDouble(),
      );
}


extension StockMovementMapper on StockMovement {
  Map<String, dynamic> toMap() => {
        "id": id,
        "date": date,
        "product_id": productId,
        "product_name": productName,
        "movement_type": movementType,
        "quantity": quantity,
        "unit_cost": unitCost,
        "total_amount": totalAmount,
        "reference_id": referenceId,
        "note": note,
        "sync_status": syncStatus,
        "updated_at": updatedAt ?? DateTime.now().toIso8601String(),
        "is_deleted": isDeleted,
      };

  static StockMovement fromMap(Map<String, dynamic> map) {
    final productId =
        (map["product_id"] ?? map["productId"] ?? "").toString().trim();
    final productName =
        (map["resolved_product_name"] ?? map["product_name"] ?? map["name"] ?? "")
            .toString()
            .trim();

    return StockMovement(
      id: (map["id"] ?? "").toString().trim(),
      date: (map["date"] ?? "").toString(),
      productId: productId,
      productName: productName,
      movementType: (map["movement_type"] ?? map["movementType"] ?? "")
          .toString()
          .trim(),
      quantity: ((map["quantity"] as num?) ?? 0).toInt(),
      unitCost: ((map["unit_cost"] as num?) ?? 0.0).toDouble(),
      totalAmount: ((map["total_amount"] as num?) ?? 0.0).toDouble(),
      referenceId: (map["reference_id"] ?? map["referenceId"])?.toString(),
      note: map["note"]?.toString(),
      syncStatus: (map["sync_status"] ?? "synced").toString(),
      updatedAt: map["updated_at"]?.toString(),
      isDeleted: ((map["is_deleted"] as num?) ?? 0).toInt(),
    );
  }
}
