import "dart:convert";
import "package:http/http.dart" as http;
import "package:sqflite/sqflite.dart";
import "package:uuid/uuid.dart";
import "../database/app_database.dart";
import '../utils/currency_date_utils.dart';

class SyncResponse {
  final bool ok;
  final String message;
  final Map<String, dynamic> raw;

  const SyncResponse({
    required this.ok,
    required this.message,
    required this.raw,
  });

  factory SyncResponse.fromJson(Map<String, dynamic> json) {
    final ok = json["ok"] == true;
    final msg = (json["message"] ??
            json["error"] ??
            (ok ? "Opération réussie." : "Échec de l'opération."))
        .toString();
    return SyncResponse(ok: ok, message: msg, raw: json);
  }
}

class GoogleSheetsSyncService {
  static const String _lastPushSyncPrefKey = "last_push_sync_at";

  final String webAppUrl;
  final String token;
  final http.Client _client;
  final Uuid _uuid = const Uuid();

  GoogleSheetsSyncService({
    required this.webAppUrl,
    required this.token,
    http.Client? client,
  }) : _client = client ?? http.Client();

  Future<Database> get _db => AppDatabase.instance;

  void _printPayload(String tag, Map<String, dynamic> payload) {
    print("[$tag] DATA TO SAVE: ${jsonEncode(payload)}");
  }

  Future<void> _setLastPushSyncAt(Database db, String isoTimestamp) async {
    try {
      await db.insert(
        "app_prefs",
        {
          "key": _lastPushSyncPrefKey,
          "value": isoTimestamp,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _queryChangedRows(
    Database db,
    String table, {
    required String orderBy,
  }) async {
    return db.query(
      table,
      where:
          "is_deleted = 0 AND (sync_status IS NULL OR sync_status != 'synced')",
      orderBy: orderBy,
    );
  }

  Future<SyncResponse> ping() async {
    final uri = Uri.parse(webAppUrl).replace(queryParameters: {
      "token": token,
      "action": "ping",
    });
    final res = await _client.get(uri).timeout(const Duration(seconds: 20));
    final decoded = _decodeJsonBody(res.body);
    return SyncResponse.fromJson(decoded);
  }

  Future<List<Map<String, dynamic>>> fetchSheet(
    String sheetName, {
    String? id,
    String? search,
  }) async {
    final params = <String, String>{
      "token": token,
      "action": "getSheet",
      "sheet": sheetName,
    };
    if (id != null && id.trim().isNotEmpty) {
      params["id"] = id.trim();
    }
    if (search != null && search.trim().isNotEmpty) {
      params["search"] = search.trim();
    }
    final uri = Uri.parse(webAppUrl).replace(queryParameters: params);
    print("[FETCH SHEET GET] $uri");
    final res = await _client.get(uri).timeout(const Duration(seconds: 30));
    print("[FETCH SHEET STATUS] ${res.statusCode} | SHEET: $sheetName");
    final decoded = _decodeJsonBody(res.body);
    if (decoded["ok"] != true) {
      throw Exception(
        decoded["message"] ?? decoded["error"] ?? "Erreur lecture $sheetName",
      );
    }
    final list = (decoded["rows"] as List<dynamic>?) ?? const <dynamic>[];
    return list
        .map((e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> fetchAllData() async {
    final uri = Uri.parse(webAppUrl).replace(queryParameters: {
      "token": token,
      "action": "getAll",
    });
    print("[FETCH ALL GET] $uri");
    final res = await _client.get(uri).timeout(const Duration(seconds: 40));
    print("[FETCH ALL STATUS] ${res.statusCode}");
    final decoded = _decodeJsonBody(res.body);
    if (decoded["ok"] != true) {
      throw Exception(
        decoded["message"] ?? decoded["error"] ?? "Erreur getAll",
      );
    }
    final rawData = decoded["data"];
    if (rawData is Map) {
      return Map<String, dynamic>.from(rawData);
    }
    return <String, dynamic>{};
  }

  Map<String, dynamic> _unwrapRow(Map<String, dynamic> row) {
    final raw = row["_raw"];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return row;
  }

  Future<String> overwriteLocalFromRemote({bool clearMissingLocal = false}) async {
    final remoteData = await fetchAllData();
    final db = await _db;
    final nowIso = DateTime.now().toIso8601String();

    final clientsList = _asMapList(remoteData["clients"]);
    final productsList = _asMapList(remoteData["products"]);
    final purchasesList = _asMapList(remoteData["purchases"]);
    final salesList = _asMapList(remoteData["sales"]);
    final cashList = _asMapList(remoteData["cash"]);
    final paymentsList = _asMapList(remoteData["payments"]);

    print(
      "[OVERWRITE REMOTE COUNTS] clients=${clientsList.length}, products=${productsList.length}, purchases=${purchasesList.length}, sales=${salesList.length}, cash=${cashList.length}",
    );

    await db.transaction((txn) async {
      if (clearMissingLocal) {
        await txn.delete("stock_movements");
        await txn.delete("daily_payments");
        await txn.delete("cash_journal");
        await txn.delete("sales");
        await txn.delete("clients");
        await txn.delete("products");
      }

      for (final item in clientsList) {
        final row = _unwrapRow(item);
        final id = _pickStr(row, ["ID Client", "id_client", "id", "ID"]);
        final name = _pickStr(row, ["Nom Client", "nom_client", "Nom", "name"]);
        if (id.isEmpty || name.isEmpty) continue;

        await txn.insert(
          "clients",
          {
            "id": id,
            "name": name,
            "phone": _nullableString(
              _pickVal(row, ["Téléphone", "Telephone", "phone"]),
            ),
            "address": _nullableString(_pickVal(row, ["Adresse", "address"])),
            "note": _pickStr(row, ["Note", "note"], fallback: "Satisfaisant"),
            "status": _pickStr(
              row,
              ["Status", "Statut", "status"],
              fallback: "Actif",
            ),
            "sync_status": "synced",
            "updated_at": nowIso,
            "is_deleted": 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final item in productsList) {
        final row = _unwrapRow(item);
        final id = _pickStr(row, ["ID Produit", "id_produit", "id", "ID"]);
        final name = _pickStr(
          row,
          ["Nom / Description", "Produit", "Nom", "name"],
        );
        if (id.isEmpty || name.isEmpty) continue;

        final existingStock = await txn.query(
          "products",
          columns: ["stock_available"],
          where: "id = ?",
          whereArgs: [id],
        );
        final localStock = existingStock.isNotEmpty
            ? ((existingStock.first["stock_available"] as int?) ?? 0)
            : 0;

        await txn.insert(
          "products",
          {
            "id": id,
            "name": name,
            "is_pack": id.toUpperCase().startsWith("PACK-") ? 1 : 0,
            "purchase_price": _toDouble(
              _pickVal(row, ["Prix d'Achat (Ar)", "Prix Achat", "purchasePrice"]),
            ),
            "default_selling_price": _toDouble(
              _pickVal(
                row,
                ["Prix de Vente (Ar)", "Prix Vente", "defaultSellingPrice"],
              ),
            ),
            "stock_available": _toIntOrDefault(
              _pickVal(row, ["Stock", "Stock Disponible", "stockAvailable"]),
              localStock,
            ),
            "sync_status": "synced",
            "updated_at": nowIso,
            "is_deleted": 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final item in salesList) {
        final row = _unwrapRow(item);
        final id = _pickStr(row, ["ID Vente", "id_vente", "id", "ID"]);
        if (id.isEmpty) continue;

        final startDate = _normalizeDate(
          _pickVal(row, ["Date Début", "Date Debut", "startDate"]),
        );
        final durationDays = _toIntOrDefault(
          _pickVal(row, ["Durée (Jours)", "Duree (Jours)", "durationDays"]),
          1,
        );
        final endDateRaw = _pickVal(row, ["Date Fin", "endDate"]);
        final endDate =
            (endDateRaw != null && endDateRaw.toString().trim().isNotEmpty)
                ? _normalizeDate(endDateRaw)
                : startDate;

        final quantity = _toIntOrDefault(
          _pickVal(row, ["Quantité", "Quantite", "quantity"]),
          1,
        );
        final purchaseSnapshot = _toDouble(
          _pickVal(row, ["Prix Achat Unit. (Ar)", "purchasePriceSnapshot"]),
        );
        final customMargin = _toDouble(
          _pickVal(row, ["Marge Unit. Client (Ar)", "customUnitMargin"]),
        );
        final unitSellingPrice = purchaseSnapshot + customMargin;
        final totalSellingPrice = _toDouble(
          _pickVal(row, ["Prix Vente Total (Ar)", "totalSellingPrice"]) ??
              (unitSellingPrice * quantity),
        );
        final dailyInstallment = _toDouble(
          _pickVal(
                row,
                [
                  "Échéance Journalière (Ar)",
                  "Echeance Journaliere (Ar)",
                  "dailyInstallment",
                ],
              ) ??
              (durationDays > 0
                  ? totalSellingPrice / durationDays
                  : totalSellingPrice),
        );
        final totalPaid = _toDouble(
          _pickVal(row, ["Total Payé (Ar)", "Total Paye (Ar)", "totalPaid"]),
        );

        await txn.insert(
          "sales",
          {
            "id": id,
            "start_date":
                startDate.isEmpty ? nowIso.substring(0, 10) : startDate,
            "end_date": endDate.isEmpty ? nowIso.substring(0, 10) : endDate,
            "client_id": _pickStr(row, ["ID Client", "clientId"]),
            "client_name": _pickStr(row, ["Nom Client", "clientName"]),
            "product_id": _pickStr(row, ["ID Produit", "productId"]),
            "product_name": _pickStr(row, ["Produit", "productName"]),
            "quantity": quantity,
            "purchase_price_snapshot": purchaseSnapshot,
            "custom_unit_margin": customMargin,
            "unit_selling_price": unitSellingPrice,
            "total_selling_price": totalSellingPrice,
            "duration_days": durationDays,
            "daily_installment": dailyInstallment,
            "total_paid": totalPaid,
            "sync_status": "synced",
            "updated_at": nowIso,
            "is_deleted": 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      const fixedPaymentHeaders = <String>{
        "id vente",
        "id_vente",
        "id",
        "client",
        "nom client",
        "produit",
        "vers. jour (ar)",
        "total recouvré (ar)",
        "total recouvre (ar)",
        "prix vente total (ar)",
        "échéance journalière (ar)",
        "echeance journaliere (ar)",
        "total payé (ar)",
        "total paye (ar)",
        "reste à payer (ar)",
        "reste a payer (ar)",
        "statut",
        "status",
      };

      for (final item in paymentsList) {
        final row = _unwrapRow(item);
        final saleId = _pickStr(row, ["ID Vente", "id_vente", "id", "ID"]);
        if (saleId.isEmpty) continue;
        var clientName = _pickStr(
          row,
          ["Nom Client", "Client", "client_name", "clientName"],
        );
        var productName = _pickStr(
          row,
          ["Produit", "product_name", "productName"],
        );

        double marginRatio = 0.0;
        final saleRows = await txn.query(
          "sales",
          columns: [
            "client_name",
            "product_name",
            "quantity",
            "purchase_price_snapshot",
            "custom_unit_margin",
            "unit_selling_price",
            "total_selling_price",
          ],
          where: "id = ?",
          whereArgs: [saleId],
          limit: 1,
        );

        if (saleRows.isNotEmpty) {
          final sRow = saleRows.first;
          if (clientName.isEmpty) {
            clientName = (sRow["client_name"] ?? "").toString().trim();
          }
          if (productName.isEmpty) {
            productName = (sRow["product_name"] ?? "").toString().trim();
          }

          final qty = ((sRow["quantity"] as num?) ?? 1).toDouble();
          final totalSale = ((sRow["total_selling_price"] as num?) ?? 0).toDouble();
          final customMargin = ((sRow["custom_unit_margin"] as num?) ?? 0).toDouble();
          final unitSell = ((sRow["unit_selling_price"] as num?) ?? 0).toDouble();
          final purchaseSnap = ((sRow["purchase_price_snapshot"] as num?) ?? 0).toDouble();

          final totalMargin = customMargin > 0
              ? customMargin * qty
              : ((unitSell - purchaseSnap) * qty);

          if (totalSale > 0 && totalMargin > 0) {
            marginRatio = totalMargin / totalSale;
          }
        }
        double computedTotalPaid = 0.0;
        int importedDaysCount = 0;

        for (final entry in row.entries) {
          final keyLower = entry.key.trim().toLowerCase();
          if (fixedPaymentHeaders.contains(keyLower)) continue;

          final rawVal = entry.value;
          if (rawVal == null || rawVal.toString().trim().isEmpty) continue;

          final dateIso = _parsePaymentHeaderDate(entry.key);
          if (dateIso.isEmpty) continue;

          final amount = _toDouble(rawVal);
          final marginEarned = amount * marginRatio;
          computedTotalPaid += amount;
          importedDaysCount++;

          await txn.insert(
            "daily_payments",
            {
              "id": "PAY-${saleId}_$dateIso",
              "sale_id": saleId,
              "client_name": clientName,
              "product_name": productName,
              "payment_date": dateIso,
              "amount_paid": amount,
              "margin_earned": marginEarned,
              "sync_status": "synced",
              "updated_at": nowIso,
              "is_deleted": 0,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        if (importedDaysCount > 0) {
          await txn.update(
            "sales",
            {"total_paid": computedTotalPaid},
            where: "id = ?",
            whereArgs: [saleId],
          );
        }
      }

      for (final item in cashList) {
        final row = _unwrapRow(item);
        final id = _pickStr(row, ["ID Mouvement", "id_mouvement", "id", "ID"]);
        if (id.isEmpty) continue;

        await txn.insert(
          "cash_journal",
          {
            "id": id,
            "date": _normalizeDate(_pickVal(row, ["Date", "date"])),
            "operation_type": _pickStr(
              row,
              ["Type d'Opération", "Type d'Operation", "operationType"],
              fallback: "Apport Capital",
            ),
            "funding_source": _pickStr(
              row,
              ["Source / Compte", "fundingSource"],
              fallback: "Fonds propres",
            ),
            "label": _pickStr(
              row,
              ["Libellé / Détail", "Libelle / Detail", "label"],
            ),
            "amount_in": _toDouble(
              _pickVal(row, ["Entrée (Ar)", "Entree (Ar)", "entryAmount"]),
            ),
            "amount_out": _toDouble(
              _pickVal(row, ["Sortie (Ar)", "exitAmount"]),
            ),
            "sync_status": "synced",
            "updated_at": nowIso,
            "is_deleted": 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final item in purchasesList) {
        final row = _unwrapRow(item);
        final id = _pickStr(row, [
          "ID Achat",
          "ID Mouvement",
          "id_achat",
          "id_mouvement",
          "id",
          "ID",
        ]);
        if (id.isEmpty) continue;

        var productId = _pickStr(row, [
          "ID Produit",
          "id_produit",
          "productId",
          "product_id",
        ]);
        var productName = _pickStr(row, [
          "Produit",
          "Nom Produit",
          "Nom / Description",
          "productName",
          "product_name",
        ]);
        final labelStr = _pickStr(row, [
          "Libellé / Détail",
          "Libelle / Detail",
          "Libellé",
          "label",
        ]);

        if (productId.isEmpty && productName.isNotEmpty) {
          final prodRows = await txn.query(
            "products",
            columns: ["id", "name"],
            where: "LOWER(TRIM(name)) = ?",
            whereArgs: [productName.toLowerCase()],
            limit: 1,
          );
          if (prodRows.isNotEmpty) {
            productId = (prodRows.first["id"] ?? "").toString().trim();
          }
        }
        if (productId.isEmpty && labelStr.isNotEmpty) {
          final allProdRows = await txn.query("products", columns: ["id", "name"]);
          final lowerLabel = labelStr.toLowerCase();
          for (final pRow in allProdRows) {
            final pName = (pRow["name"] ?? "").toString().trim();
            if (pName.isNotEmpty && lowerLabel.contains(pName.toLowerCase())) {
              productId = (pRow["id"] ?? "").toString().trim();
              if (productName.isEmpty) productName = pName;
              break;
            }
          }
        }
        if (productId.isEmpty) {
          productId = productName.isNotEmpty ? productName : "PROD-INCONNU";
        }

        final qty = _toIntOrDefault(
          _pickVal(row, [
            "Quantité Achetée",
            "Quantite Achetee",
            "Quantité",
            "Quantite",
            "Qté",
            "Qte",
            "quantity",
          ]),
          1,
        );
        final unitCost = _toDouble(
          _pickVal(row, [
            "Prix Achat Unit. (Ar)",
            "Prix d'Achat (Ar)",
            "Prix Unitaire (Ar)",
            "unitCost",
            "unit_cost",
          ]),
        );
        final exitAmount = _toDouble(
          _pickVal(row, ["Sortie (Ar)", "exitAmount", "amount_out"]),
        );
        final totalAmount = _toDouble(
          _pickVal(row, [
                "Coût Total Achat (Ar)",
                "Cout Total Achat (Ar)",
                "Montant Total (Ar)",
                "Montant (Ar)",
                "totalAmount",
                "total_amount",
              ]) ??
              (exitAmount > 0 ? exitAmount : qty * unitCost),
        );
        final rawDateVal = _pickVal(row, [
          "Date Achat",
          "Date d'Achat",
          "Date",
          "date",
        ]);
        final dateStr = _normalizeDate(rawDateVal);
        final resolvedDate =
            dateStr.isEmpty ? nowIso.substring(0, 10) : dateStr;

        final fundingSource = _pickStr(
          row,
          [
            "Source de Financement",
            "Source / Compte",
            "fundingSource",
            "funding_source",
          ],
          fallback: "Fonds propres",
        );

        final resolvedNote = _nullableString(
              _pickVal(row, ["Note", "note"]),
            ) ??
            (labelStr.isNotEmpty ? labelStr : fundingSource);

        await txn.insert(
          "stock_movements",
          {
            "id": id,
            "date": resolvedDate,
            "product_id": productId,
            "product_name": productName,
            "movement_type": "ACHAT",
            "quantity": qty,
            "unit_cost": unitCost,
            "total_amount": totalAmount,
            "reference_id": _nullableString(
              _pickVal(row, ["Référence", "referenceId", "reference_id"]),
            ),
            "note": resolvedNote,
            "sync_status": "synced",
            "updated_at": nowIso,
            "is_deleted": 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        final isReinvest =
            fundingSource.toLowerCase().contains("remboursement");
        final suffix = isReinvest ? " – Réinvestissement" : "";
        final cashLabel = labelStr.isNotEmpty
            ? labelStr
            : "Achat stock ${productName.isNotEmpty ? productName : productId} (x$qty @ ${unitCost.toStringAsFixed(0)} Ar)$suffix";

        await txn.insert(
          "cash_journal",
          {
            "id": id,
            "date": resolvedDate,
            "operation_type": "Achat Stock",
            "funding_source": isReinvest
                ? "Caisse Remboursements"
                : "Fonds propres",
            "label": cashLabel,
            "amount_in": 0.0,
            "amount_out": totalAmount > 0 ? totalAmount : (qty * unitCost),
            "sync_status": "synced",
            "updated_at": nowIso,
            "is_deleted": 0,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    await _setLastPushSyncAt(db, nowIso);

    final dbClientCount = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM clients"),
        ) ??
        0;
    final dbProductCount = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM products"),
        ) ??
        0;
    final dbSaleCount = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM sales"),
        ) ??
        0;
    final dbPaymentCount = Sqflite.firstIntValue(
      await db.rawQuery("SELECT COUNT(*) FROM daily_payments"),
    ) ??
        0;
    final dbCashCount = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM cash_journal"),
        ) ??
        0;
    final dbStockMovementCount = Sqflite.firstIntValue(
          await db.rawQuery("SELECT COUNT(*) FROM stock_movements"),
        ) ??
        0;

    final summary =
        "SQLite : $dbClientCount clients, $dbProductCount produits, $dbSaleCount ventes, $dbPaymentCount paiements, $dbCashCount mvt, $dbStockMovementCount mvt stock";
    print(summary);
    return summary;
  }

  Future<String> pushLocalToSheets({bool queueOnNetworkError = true}) async {
    final db = await _db;

    final clientRows = await _queryChangedRows(
      db,
      "clients",
      orderBy: "name ASC",
    );
    final productRows = await _queryChangedRows(
      db,
      "products",
      orderBy: "name ASC",
    );
    final saleRows = await _queryChangedRows(
      db,
      "sales",
      orderBy: "start_date DESC",
    );
    final cashRows = await _queryChangedRows(
      db,
      "cash_journal",
      orderBy: "date DESC, id DESC",
    );
    final paymentRows = await _queryChangedRows(
      db,
      "daily_payments",
      orderBy: "payment_date DESC",
    );
    final movementRows = await _queryChangedRows(
      db,
      "stock_movements",
      orderBy: "date DESC, id DESC",
    );

    final totalChanged = clientRows.length +
        productRows.length +
        saleRows.length +
        cashRows.length +
        paymentRows.length +
        movementRows.length;

    if (totalChanged == 0) {
      return "Aucune donnée nouvelle ou modifiée à synchroniser.";
    }

    final formattedClients = clientRows
        .map((r) => <String, dynamic>{
              "id": r["id"],
              "name": r["name"],
              "phone": r["phone"] ?? "",
              "address": r["address"] ?? "",
              "note": r["note"] ?? "Satisfaisant",
              "status": r["status"] ?? "Actif",
            })
        .toList();

    final formattedProducts = productRows
        .map((r) => <String, dynamic>{
              "id": r["id"],
              "name": r["name"],
              "purchasePrice": r["purchase_price"] ?? 0,
              "defaultSellingPrice": r["default_selling_price"] ?? 0,
              "stockAvailable": r["stock_available"] ?? 0,
            })
        .toList();

    final formattedSales = saleRows
        .map((r) => <String, dynamic>{
              "id": r["id"],
              "startDate": r["start_date"],
              "endDate": r["end_date"],
              "clientId": r["client_id"],
              "clientName": r["client_name"],
              "productId": r["product_id"],
              "productName": r["product_name"],
              "quantity": r["quantity"] ?? 1,
              "purchasePriceSnapshot": r["purchase_price_snapshot"] ?? 0,
              "customUnitMargin": r["custom_unit_margin"] ?? 0,
              "unitSellingPrice": r["unit_selling_price"] ?? 0,
              "totalSellingPrice": r["total_selling_price"] ?? 0,
              "durationDays": r["duration_days"] ?? 1,
              "dailyInstallment": r["daily_installment"] ?? 0,
              "totalPaid": r["total_paid"] ?? 0,
            })
        .toList();

    final formattedCashTransactions = cashRows
        .map((r) => <String, dynamic>{
              "id": r["id"],
              "date": r["date"],
              "operationType": r["operation_type"],
              "fundingSource": r["funding_source"],
              "label": r["label"],
              "entryAmount": r["amount_in"] ?? 0,
              "exitAmount": r["amount_out"] ?? 0,
            })
        .toList();

    final achatMovementRows = movementRows
        .where((r) => (r["movement_type"] ?? "").toString().toUpperCase() == "ACHAT")
        .toList();

    final formattedPurchases = achatMovementRows
        .map((r) => <String, dynamic>{
              "id": r["id"],
              "purchaseDate": CurrencyDateUtils.formatDateFr(r["date"]),
              "productId": r["product_id"],
              "productName": r["product_name"],
              "quantity": r["quantity"] ?? 0,
              "unitPurchasePrice": r["unit_cost"] ?? 0,
              "totalCost": r["total_amount"] ?? 0,
              "fundingSource": (r["note"] ?? "")
                      .toString()
                      .toLowerCase()
                      .contains("remboursement")
                  ? "Caisse Remboursements"
                  : "Fonds propres (Apport)",
              "referenceId": r["reference_id"] ?? "",
              "note": r["note"] ?? "",
            })
        .toList();

    final formattedPayments = paymentRows
        .map((r) => <String, dynamic>{
              "saleId": r["sale_id"],
              "paymentDate": r["payment_date"],
              "amount": r["amount_paid"] ?? 0,
            })
        .toList();

    final batchData = <String, dynamic>{
      "clients": formattedClients,
      "products": formattedProducts,
      "purchases": formattedPurchases,
      "sales": formattedSales,
      "cashTransactions": formattedCashTransactions,
      "payments": formattedPayments,
    };

    _printPayload("PUSH_INCREMENTAL_TO_SHEETS_BATCH", batchData);

    final resp = await syncBatch(
      batchData,
      queueOnNetworkError: queueOnNetworkError,
    );
    if (!resp.ok) {
      throw Exception(resp.message);
    }

    if (achatMovementRows.isNotEmpty) {
      final mvtResp = await upsertRows(
        sheet: "Achats_Stock",
        rows: formattedPurchases,
        queueOnNetworkError: queueOnNetworkError,
      );
      if (!mvtResp.ok) {
        throw Exception(mvtResp.message);
      }
    }

    final syncTimeIso = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      for (final entry in {
        "clients": clientRows,
        "products": productRows,
        "sales": saleRows,
        "cash_journal": cashRows,
        "daily_payments": paymentRows,
        "stock_movements": movementRows,
      }.entries) {
        final tbl = entry.key;
        final rows = entry.value;
        for (final r in rows) {
          final id = r["id"];
          if (id == null) continue;
          await txn.update(
            tbl,
            {"sync_status": "synced", "updated_at": syncTimeIso},
            where: "id = ?",
            whereArgs: [id],
          );
        }
      }
    });
    await _setLastPushSyncAt(db, syncTimeIso);

    return "Synchro incrémentale OK ($totalChanged élément(s) : ${formattedClients.length} clients, ${formattedProducts.length} produits, ${formattedSales.length} ventes, ${formattedCashTransactions.length} caisse, ${formattedPayments.length} paiements, ${movementRows.length} mvt stock)";
  }

  String _parsePaymentHeaderDate(String headerKey) {
    final trimmed = headerKey.trim();
    if (trimmed.isEmpty) return "";

    const months = <String, String>{
      "jan": "01",
      "feb": "02",
      "mar": "03",
      "apr": "04",
      "may": "05",
      "jun": "06",
      "jul": "07",
      "aug": "08",
      "sep": "09",
      "oct": "10",
      "nov": "11",
      "dec": "12",
    };

    final jsDateMatch = RegExp(
      r"^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{4})",
    ).firstMatch(trimmed);
    if (jsDateMatch != null) {
      final monthKey = jsDateMatch.group(1)!.toLowerCase();
      final month = months[monthKey];
      if (month != null) {
        final day = jsDateMatch.group(2)!.padLeft(2, "0");
        final year = jsDateMatch.group(3)!;
        return "$year-$month-$day";
      }
    }

    final parsedUtc = DateTime.tryParse(trimmed);
    if (parsedUtc != null) {
      final localTana = parsedUtc.isUtc
          ? parsedUtc.add(const Duration(hours: 3))
          : parsedUtc;
      final y = localTana.year.toString().padLeft(4, "0");
      final m = localTana.month.toString().padLeft(2, "0");
      final d = localTana.day.toString().padLeft(2, "0");
      return "$y-$m-$d";
    }

    final isoMatch = RegExp(r"^(\d{4})-(\d{2})-(\d{2})").firstMatch(trimmed);
    if (isoMatch != null) {
      return "${isoMatch.group(1)}-${isoMatch.group(2)}-${isoMatch.group(3)}";
    }

    final slashMatch = RegExp(r"^(\d{2})/(\d{2})/(\d{4})").firstMatch(trimmed);
    if (slashMatch != null) {
      return "${slashMatch.group(3)}-${slashMatch.group(2)}-${slashMatch.group(1)}";
    }

    return "";
  }

  Future<SyncResponse> upsertRows({
    required String sheet,
    required List<Map<String, dynamic>> rows,
    bool queueOnNetworkError = true,
  }) async {
    final payload = <String, dynamic>{
      "token": token,
      "action": "upsert",
      "sheet": sheet,
      "rows": rows,
    };
    return _sendPostWithRedirectHandling(
      payload,
      actionName: "upsert",
      sheet: sheet,
      queueOnNetworkError: queueOnNetworkError,
    );
  }

  Future<SyncResponse> sendPayment({
    required String saleId,
    required String paymentDate,
    required double amount,
    bool queueOnNetworkError = true,
  }) async {
    final payload = <String, dynamic>{
      "token": token,
      "action": "payment",
      "saleId": saleId,
      "paymentDate": paymentDate,
      "amount": amount,
    };
    return _sendPostWithRedirectHandling(
      payload,
      actionName: "payment",
      sheet: "Suivi_Paiements",
      queueOnNetworkError: queueOnNetworkError,
    );
  }

  Future<SyncResponse> syncBatch(
    Map<String, dynamic> batchData, {
    bool queueOnNetworkError = true,
  }) async {
    final payload = <String, dynamic>{
      "token": token,
      "action": "syncBatch",
      "data": batchData,
    };
    return _sendPostWithRedirectHandling(
      payload,
      actionName: "syncBatch",
      sheet: null,
      queueOnNetworkError: queueOnNetworkError,
    );
  }

  Future<void> enqueueOperation({
    required String action,
    String? sheet,
    required Map<String, dynamic> payload,
    String? lastError,
  }) async {
    final db = await _db;
    await db.insert(
      "sync_queue",
      {
        "id": "Q-${_uuid.v4().substring(0, 8).toUpperCase()}",
        "action": action,
        "sheet": sheet,
        "payload_json": jsonEncode(payload),
        "created_at": DateTime.now().toIso8601String(),
        "retry_count": 0,
        "last_error": lastError,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<SyncResponse>> flushQueue() async {
    final db = await _db;
    final pending = await db.query("sync_queue", orderBy: "created_at ASC");
    final results = <SyncResponse>[];

    for (final item in pending) {
      final id = item["id"] as String;
      final payloadMap =
          jsonDecode(item["payload_json"] as String) as Map<String, dynamic>;
      payloadMap["token"] = token;

      try {
        final resp = await _postWithoutQueue(payloadMap);
        results.add(resp);
        if (resp.ok) {
          await db.delete("sync_queue", where: "id = ?", whereArgs: [id]);
        } else {
          await db.update(
            "sync_queue",
            {
              "retry_count": ((item["retry_count"] as int?) ?? 0) + 1,
              "last_error": resp.message,
            },
            where: "id = ?",
            whereArgs: [id],
          );
        }
      } catch (e) {
        await db.update(
          "sync_queue",
          {
            "retry_count": ((item["retry_count"] as int?) ?? 0) + 1,
            "last_error": e.toString(),
          },
          where: "id = ?",
          whereArgs: [id],
        );
      }
    }
    return results;
  }

  Future<SyncResponse> _sendPostWithRedirectHandling(
    Map<String, dynamic> payload, {
    required String actionName,
    required String? sheet,
    required bool queueOnNetworkError,
  }) async {
    try {
      return await _postWithoutQueue(payload);
    } catch (e) {
      if (queueOnNetworkError) {
        await enqueueOperation(
          action: actionName,
          sheet: sheet,
          payload: payload,
          lastError: e.toString(),
        );
        return SyncResponse(
          ok: true,
          message:
              "Enregistré localement. Mis en file d'attente de synchro (hors ligne).",
          raw: <String, dynamic>{"queued": true, "error": e.toString()},
        );
      }
      rethrow;
    }
  }

  Future<SyncResponse> _postWithoutQueue(Map<String, dynamic> payload) async {
    final request = http.Request("POST", Uri.parse(webAppUrl))
      ..followRedirects = false
      ..headers["Content-Type"] = "text/plain;charset=utf-8"
      ..body = jsonEncode(payload);

    final streamedResponse =
        await _client.send(request).timeout(const Duration(seconds: 30));
    final firstResponse = await http.Response.fromStream(streamedResponse);

    if (firstResponse.statusCode == 302 || firstResponse.statusCode == 301) {
      final location = firstResponse.headers["location"];
      if (location == null || location.isEmpty) {
        throw Exception(
          "Redirection ${firstResponse.statusCode} sans en-tête Location.",
        );
      }
      final redirectedGet = await _client
          .get(Uri.parse(location))
          .timeout(const Duration(seconds: 30));
      final decoded = _decodeJsonBody(redirectedGet.body);
      return SyncResponse.fromJson(decoded);
    }

    if (firstResponse.statusCode >= 200 && firstResponse.statusCode < 300) {
      final decoded = _decodeJsonBody(firstResponse.body);
      return SyncResponse.fromJson(decoded);
    }

    throw Exception("Erreur HTTP ${firstResponse.statusCode} lors du POST.");
  }

  Map<String, dynamic> _decodeJsonBody(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      throw Exception("Réponse vide du serveur Apps Script.");
    }
    if (trimmed.startsWith("<")) {
      throw Exception(
        "Réponse HTML reçue au lieu de JSON (vérifier l'accès 'Tout le monde').",
      );
    }
    final parsed = jsonDecode(trimmed);
    if (parsed is Map<String, dynamic>) {
      return parsed;
    }
    throw Exception("Format JSON inattendu : $trimmed");
  }

  dynamic _pickVal(Map<String, dynamic> row, List<String> candidates) {
    for (final key in candidates) {
      if (row.containsKey(key) &&
          row[key] != null &&
          row[key].toString().trim().isNotEmpty) {
        return row[key];
      }
    }
    final lowerMap = <String, dynamic>{
      for (final entry in row.entries) entry.key.trim().toLowerCase(): entry.value,
    };
    for (final key in candidates) {
      final v = lowerMap[key.trim().toLowerCase()];
      if (v != null && v.toString().trim().isNotEmpty) {
        return v;
      }
    }
    return null;
  }

  String _pickStr(
    Map<String, dynamic> row,
    List<String> candidates, {
    String fallback = "",
  }) {
    final val = _pickVal(row, candidates);
    if (val == null) return fallback;
    final s = val.toString().trim();
    return s.isEmpty ? fallback : s;
  }

  List<Map<String, dynamic>> _asMapList(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String? _nullableString(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    return s.isEmpty ? null : s;
  }

  String _normalizeDate(dynamic val) {
    if (val == null) return "";
    final s = val.toString().trim();
    if (s.isEmpty) return "";

    if (s.contains("T")) {
      final parsed = DateTime.tryParse(s);
      if (parsed != null) {
        final localTana = parsed.isUtc
            ? parsed.add(const Duration(hours: 3))
            : parsed;
        final y = localTana.year.toString().padLeft(4, "0");
        final m = localTana.month.toString().padLeft(2, "0");
        final d = localTana.day.toString().padLeft(2, "0");
        return "$y-$m-$d";
      }
    }

    final slashMatch = RegExp(r"^(\d{2})/(\d{2})/(\d{4})").firstMatch(s);
    if (slashMatch != null) {
      return "${slashMatch.group(3)}-${slashMatch.group(2)}-${slashMatch.group(1)}";
    }

    if (s.length >= 10) {
      return s.substring(0, 10);
    }
    return s;
  }

  int _toIntOrDefault(dynamic val, int fallback) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val == null) return fallback;
    final cleaned = val.toString().replaceAll(RegExp(r"[^0-9\-]"), "");
    return int.tryParse(cleaned) ?? fallback;
  }

  double _toDouble(dynamic val) {
    if (val is num) return val.toDouble();
    if (val == null) return 0.0;
    final cleaned = val.toString().replaceAll(RegExp(r"[^0-9.\-]"), "");
    return double.tryParse(cleaned) ?? 0.0;
  }
}
