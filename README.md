# Gestion Vente à Crédit

Application mobile **offline-first** de gestion de vente à crédit avec remboursement journalier (devise : **Ariary**).

## Stack

- Flutter (Dart 3+)
- Clean Architecture
- SQLite (`sqflite`)
- Material 3
- State management : `ChangeNotifier` + `ListenableBuilder`

## Fonctionnalités

1. **Catalogue & Stock** – Produits unitaires et packs, approvisionnement avec choix de source de financement (Fonds propres / Caisse Remboursements).
2. **Clients** – Annuaire complet (ajout / modification).
3. **Ventes à crédit** – Verrouillage du prix d’achat au moment de la vente, marge unitaire personnalisable par client.
4. **Encaissements journaliers** – Calcul de la marge brute au prorata + mise à jour automatique du journal de caisse.
5. **Journal de Caisse** – Distinction claire entre capital propre investi et réinvestissement issu des remboursements clients.
6. **Jours ouvrés** – Calcul automatique de la date de fin en excluant les dimanches et jours fériés malgaches.

## Architecture

```
lib/
├── core/
│   ├── database/app_database.dart
│   └── utils/currency_date_utils.dart
├── features/sales_management/
│   ├── domain/
│   │   ├── entities/
│   │   ├── repositories/
│   │   └── usecases/
│   ├── data/
│   │   ├── models/
│   │   └── repositories/
│   └── presentation/
│       ├── state/
│       └── pages/
└── main.dart
```

## Lancement

```bash
flutter pub get
flutter run
```

## Tests

```bash
flutter test
```

## Structure des tables SQLite

- `products`
- `clients`
- `sales`
- `daily_payments`
- `cash_journal`

Voir le cahier des charges technique pour le détail complet du schéma et des règles métier.
