import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "core/sync/google_sheets_sync_service.dart";
import "features/sales_management/data/repositories/sqlite_sales_management_repository.dart";
import "features/sales_management/presentation/state/sales_controller.dart";
import "features/sales_management/presentation/pages/home_dashboard_page.dart";
import "features/sales_management/presentation/pages/sales_list_page.dart";
import "features/sales_management/presentation/pages/catalogue_stock_page.dart";
import "features/sales_management/presentation/pages/cash_journal_page.dart";
import "features/sales_management/presentation/pages/suivi_paiement_page.dart";

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const GestionVenteCreditApp());
}

class GestionVenteCreditApp extends StatelessWidget {
  const GestionVenteCreditApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Gestion Vente à Crédit",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          elevation: 1,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final GoogleSheetsSyncService syncService;
  late final SalesController controller;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    syncService = GoogleSheetsSyncService(
      webAppUrl:
          "https://script.google.com/macros/s/AKfycbxo-l7CgOgMZOOI8A73mz8W_1XHZW62Sqjzs0WELKTvKqJpiCSyixDu5NGLVtbwr2ZdGw/exec",
      token: "Arminaud_TOKEN_SECRET",
    );
    controller = SalesController(
      SqliteSalesManagementRepository(),
      syncService: syncService,
    );
    _initData();
  }

  Future<void> _initData() async {
    await controller.loadAll();
    await controller.overwriteLocalFromSheets();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final pages = [
          HomeDashboardPage(controller: controller),
          SalesListPage(controller: controller),
          SuiviPaiementPage(controller: controller),
          CatalogueStockPage(controller: controller),
          CashJournalPage(controller: controller),
        ];

        return Scaffold(
          body: IndexedStack(
            index: _currentIndex,
            children: pages,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (i) => setState(() => _currentIndex = i),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: "Synthèse",
              ),
              NavigationDestination(
                icon: Icon(Icons.people_outline),
                selectedIcon: Icon(Icons.people),
                label: "Clients",
              ),
              NavigationDestination(
                icon: Icon(Icons.payments_outlined),
                selectedIcon: Icon(Icons.payments),
                label: "Suivi",
              ),
              NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: "Catalogue",
              ),
              NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: Icon(Icons.account_balance_wallet),
                label: "Caisse",
              ),
            ],
          ),
        );
      },
    );
  }
}
