import '../models/analytics.dart';
import 'supabase_service.dart';

class AnalyticsService {
  const AnalyticsService();
  Future<ReportRow> summary(ReportWindow range, String grain) async {
    final result = await SupabaseService.client.rpc(
      'admin_sales_analytics',
      params: {...range.params, 'p_grain': grain},
    );
    return result as ReportRow;
  }

  Future<List<ReportRow>> breakdown(ReportWindow range, String product) async {
    final result = await SupabaseService.client.rpc(
      'admin_analytics_product',
      params: {...range.params, 'p_product': product},
    );
    return rows(result);
  }
}
