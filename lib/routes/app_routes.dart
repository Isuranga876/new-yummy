/// Application route names for navigation.
class AppRoutes {
  // Authentication
  static const String login = '/login';

  // Admin Routes
  static const String adminDashboard = '/admin/dashboard';
  static const String adminProducts = '/admin/products';
  static const String adminAddProduct = '/admin/products/add';
  static const String adminSalesmen = '/admin/salesmen';
  static const String adminAddSalesman = '/admin/salesmen/add';
  static const String adminShops = '/admin/shops';
  static const String adminReports = '/admin/reports';

  // Salesman Routes
  static const String salesmanDashboard = '/salesman/dashboard';
  static const String salesmanStock = '/salesman/stock';
  static const String salesmanShops = '/salesman/shops';
  static const String salesmanAddShop = '/salesman/shops/add';
  static const String salesmanNewSale = '/salesman/sales/new';
  static const String salesmanHistory = '/salesman/history';
}
