import 'package:flutter/material.dart';
import '../models/outstanding.dart';
import '../services/outstanding_service.dart';

/// Provider managing shop outstanding calculations, summary views,
/// and atomic due collection workflows for Salesmen and Admins.
class OutstandingProvider extends ChangeNotifier {
  final OutstandingService _outstandingService;

  final Map<String, double> _outstandingMap = {};
  final Map<String, ShopOutstandingSummary> _summaryMap = {};
  bool _isLoading = false;
  bool _isCollecting = false;
  String? _errorMessage;

  OutstandingProvider({OutstandingService? outstandingService})
    : _outstandingService = outstandingService ?? OutstandingService();

  bool get isLoading => _isLoading;
  bool get isCollecting => _isCollecting;
  String? get errorMessage => _errorMessage;

  double? getOutstandingForShop(String shopId) => _outstandingMap[shopId];
  ShopOutstandingSummary? getSummaryForShop(String shopId) =>
      _summaryMap[shopId];

  /// Load fresh outstanding balance for a shop directly from database
  Future<double> loadShopOutstanding(String shopId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final balance = await _outstandingService.getShopOutstanding(shopId);
      _outstandingMap[shopId] = balance;
      return balance;
    } catch (e) {
      _errorMessage = e.toString();
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load comprehensive financial summary (Total Credit, Total Payments, Current Outstanding, History)
  Future<ShopOutstandingSummary?> loadShopSummary(String shopId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final summary = await _outstandingService.getShopSummary(shopId);
      _summaryMap[shopId] = summary;
      _outstandingMap[shopId] = summary.currentOutstanding;
      return summary;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Collect outstanding payment safely via atomic database RPC
  Future<double> collectPayment({
    required String shopId,
    required double amount,
    String? notes,
  }) async {
    if (_isCollecting) throw StateError('Collection already in progress.');
    _isCollecting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final remaining = await _outstandingService.collectOutstanding(
        shopId: shopId,
        amount: amount,
        notes: notes,
      );

      _outstandingMap[shopId] = remaining;

      // Refresh summary if present
      if (_summaryMap.containsKey(shopId)) {
        await loadShopSummary(shopId);
      }

      return remaining;
    } catch (e) {
      _errorMessage = e.toString();
      rethrow;
    } finally {
      _isCollecting = false;
      notifyListeners();
    }
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }
}
