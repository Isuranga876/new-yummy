import 'package:flutter/material.dart';
import '../models/batch_distribution.dart';
import '../models/product_batch.dart';
import '../models/stock_movement.dart';
import '../services/stock_service.dart';

/// Provider managing Batch-Based Central Stock, inventory receipts,
/// and batch recall/traceability distribution data.
class StockProvider extends ChangeNotifier {
  final StockService _stockService;

  List<ProductBatchModel> _batches = [];
  List<ProductBatchModel> _searchResults = [];
  List<BatchDistributionModel> _selectedBatchDistributions = [];
  List<StockMovementModel> _movements = [];

  ProductBatchModel? _selectedBatch;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  StockProvider({StockService? stockService})
      : _stockService = stockService ?? StockService();

  // Getters
  List<ProductBatchModel> get batches => _batches;
  List<ProductBatchModel> get searchResults => _searchResults;
  List<BatchDistributionModel> get selectedBatchDistributions =>
      _selectedBatchDistributions;
  List<StockMovementModel> get movements => _movements;
  ProductBatchModel? get selectedBatch => _selectedBatch;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  // Key Stock Metrics
  /// Total physical units available across all active inventory batches
  int get totalCentralStockUnits =>
      _batches.fold(0, (sum, batch) => sum + batch.currentQuantity);

  /// Total count of all recorded batches in the system
  int get totalBatchesCount => _batches.length;

  /// Count of batches currently holding positive stock
  int get activeBatchesCount =>
      _batches.where((b) => b.currentQuantity > 0).length;

  /// Count of depleted (0 stock) batches
  int get depletedBatchesCount =>
      _batches.where((b) => b.currentQuantity <= 0).length;

  /// Load all batches
  Future<void> loadBatches() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _batches = await _stockService.getAllBatches();
      _errorMessage = null;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Get the predicted next auto-generated batch number for a product
  Future<int> getNextBatchNumber(String productId) async {
    try {
      return await _stockService.getNextBatchNumber(productId);
    } catch (_) {
      final productBatches = _batches.where((b) => b.productId == productId);
      if (productBatches.isNotEmpty) {
        final maxBatch = productBatches
            .map((b) => b.batchNumber)
            .reduce((a, b) => a > b ? a : b);
        return maxBatch + 1;
      }
      return 1;
    }
  }

  /// Receive a new stock batch for a product (batch number generated atomically by database)
  Future<bool> addStockBatch({
    required String productId,
    required int quantity,
    String? notes,
  }) async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _stockService.addStockBatch(
        productId: productId,
        quantity: quantity,
        notes: notes,
      );

      // Reload batches to reflect updated stock
      await loadBatches();
      _isSaving = false;
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _isSaving = false;
      notifyListeners();
      return false;
    }
  }

  /// Search batches across the catalog (by name, pack size, batch number)
  Future<void> searchBatches(String query) async {
    final cleanQuery = query.trim();
    if (cleanQuery.isEmpty) {
      _searchResults = [];
      notifyListeners();
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _searchResults = await _stockService.searchBatches(cleanQuery);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load distribution list (shops sold to) for a selected batch
  Future<void> loadBatchDistribution(ProductBatchModel batch) async {
    _selectedBatch = batch;
    _selectedBatchDistributions = [];
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _selectedBatchDistributions =
          await _stockService.getBatchDistribution(batch.id);
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Load stock movement audit history
  Future<void> loadMovements({String? productId, String? batchId}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _movements = await _stockService.getStockMovements(
        productId: productId,
        batchId: batchId,
      );
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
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
