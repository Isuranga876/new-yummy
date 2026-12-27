import '../utils/app_constants.dart';

/// Model representing a retail/wholesale shop in New Yummy.
/// Belongs to the shared central database (accessible to all salesmen).
class ShopModel {
  final String id;
  final String shopCode;
  final String name;
  final String ownerName;
  final String phone;
  final String province;
  final String district;
  final String city; // Represents Town / City
  final String address;
  final String? createdBy;
  final String? creatorName;
  final bool isActive;
  final double outstandingDue;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const ShopModel({
    required this.id,
    this.shopCode = '',
    required this.name,
    required this.ownerName,
    required this.phone,
    required this.province,
    required this.district,
    required this.city,
    required this.address,
    this.createdBy,
    this.creatorName,
    this.isActive = true,
    this.outstandingDue = 0.0,
    this.createdAt,
    this.updatedAt,
  });

  /// Alias for city to match "Town" field in UI requirements
  String get town => city;

  /// Human-readable Shop ID (e.g. "SHOP-000001")
  String get displayShopCode => shopCode.trim().isNotEmpty
      ? shopCode.trim()
      : 'ID ${id.split('-').first}';

  /// Single-line location summary (e.g. "Maharagama, Colombo")
  String get locationSummary => '$city, $district';

  /// Full formatted address (e.g. "124 High Level Road, Maharagama, Colombo, Western")
  String get fullAddress => '$address, $city, $district, $province';

  /// Formatted outstanding balance
  String get formattedOutstandingDue =>
      '${AppConstants.currency} ${outstandingDue.toStringAsFixed(2)}';

  bool get hasOutstandingDue => outstandingDue > 0.01;

  factory ShopModel.fromJson(Map<String, dynamic> json) {
    // Nested creator profile if joined
    String? creatorName;
    if (json['profiles'] != null && json['profiles'] is Map<String, dynamic>) {
      creatorName = json['profiles']['full_name'] as String?;
    }

    return ShopModel(
      id: json['id'] as String,
      shopCode: json['shop_code'] as String? ?? '',
      name: json['name'] as String? ?? 'Unnamed Shop',
      ownerName: json['owner_name'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      province: json['province'] as String? ?? '',
      district: json['district'] as String? ?? '',
      city: json['city'] as String? ?? '',
      address: json['address'] as String? ?? '',
      createdBy: json['created_by'] as String?,
      creatorName: creatorName,
      isActive: json['is_active'] as bool? ?? true,
      outstandingDue: _toDouble(json['outstanding_due']),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
    );
  }

  static double _toDouble(dynamic val, [double defaultValue = 0.0]) {
    if (val == null) return defaultValue;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? defaultValue;
    return defaultValue;
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'name': name.trim(),
      'owner_name': ownerName.trim(),
      'phone': phone.trim(),
      'province': province.trim(),
      'district': district.trim(),
      'city': city.trim(),
      'address': address.trim(),
      if (createdBy != null) 'created_by': createdBy,
      'is_active': isActive,
    };
  }

  ShopModel copyWith({
    String? id,
    String? shopCode,
    String? name,
    String? ownerName,
    String? phone,
    String? province,
    String? district,
    String? city,
    String? address,
    String? createdBy,
    String? creatorName,
    bool? isActive,
    double? outstandingDue,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ShopModel(
      id: id ?? this.id,
      shopCode: shopCode ?? this.shopCode,
      name: name ?? this.name,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      province: province ?? this.province,
      district: district ?? this.district,
      city: city ?? this.city,
      address: address ?? this.address,
      createdBy: createdBy ?? this.createdBy,
      creatorName: creatorName ?? this.creatorName,
      isActive: isActive ?? this.isActive,
      outstandingDue: outstandingDue ?? this.outstandingDue,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
