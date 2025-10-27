// lib/data/models/order_model.dart
class OrderModel {
  final int id;
  final int userId;
  final String address;
  final double total;
  final String status;
  final String statusOrder;
  final int driverI; // ← رقم السائق المكلّف
  final String? driverName;
  final String? driverPhone;
  final String createdAt;

  OrderModel({
    required this.id,
    required this.userId,
    required this.address,
    required this.total,
    required this.status,
    required this.statusOrder,
    required this.driverI,
    required this.createdAt,
    this.driverName,
    this.driverPhone,
  });

  factory OrderModel.fromJson(Map<String, dynamic> j) {
    // يدعم كلا الحقلين driver_i و driver_id
    final driverRaw = j['driver_i'] ?? j['driver_id'] ?? 0;

    return OrderModel(
      id: int.tryParse('${j['id']}') ?? 0,
      userId: int.tryParse('${j['user_id'] ?? 0}') ?? 0,
      address: (j['address'] ?? '').toString(),
      total: double.tryParse('${j['total'] ?? 0}') ?? 0,
      status: (j['status'] ?? '').toString(),
      statusOrder: (j['status_order'] ?? '').toString(),
      driverI: int.tryParse('$driverRaw') ?? 0,
      driverName: j['driver_name']?.toString(),
      driverPhone: j['driver_phone']?.toString(),
      createdAt: (j['created_at'] ?? '').toString(),
    );
  }
}
