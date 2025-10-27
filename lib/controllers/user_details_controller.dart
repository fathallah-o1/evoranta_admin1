import 'package:get/get.dart';

import '../core/services/api_service.dart';
import '../core/config/env.dart';
import '../data/models/order_model.dart';

class UserDetailsController extends GetxController {
  UserDetailsController(this.userId, {this.initialName, this.initialPhone});

  final int userId;
  final String? initialName;
  final String? initialPhone;

  final _api = ApiService();

  // بيانات المستخدم
  final name = ''.obs;
  final phone = ''.obs;

  // الطلبات
  final loading = false.obs;
  final orders = <OrderModel>[].obs;

  // عدّاد مختصر
  int get ordersCount => orders.length;

  @override
  void onInit() {
    super.onInit();
    name.value = initialName ?? '';
    phone.value = initialPhone ?? '';
    loadAll();
  }

  Future<void> loadAll() async {
    await Future.wait([fetchUser(), fetchUserOrders()]);
  }

  Future<void> fetchUser() async {
    try {
      final res = await _api.get(Env.userById, query: {'user_id': '$userId'});
      // يدعم {status:data:{...}} أو {user:{...}}
      final data = res is Map && res['data'] is Map
          ? res['data'] as Map
          : (res is Map && res['user'] is Map)
          ? res['user'] as Map
          : null;
      if (data != null) {
        name.value = (data['username'] ?? data['name'] ?? '').toString();
        phone.value = (data['phone'] ?? '').toString();
      }
    } catch (_) {}
  }

  Future<void> fetchUserOrders() async {
    loading(true);
    try {
      final res = await _api.get(Env.userOrders, query: {'user_id': '$userId'});
      final listRaw = (res is Map && res['data'] is List)
          ? res['data'] as List
          : (res is Map && res['orders'] is List)
          ? res['orders'] as List
          : (res is List ? res : const <dynamic>[]);
      final list = listRaw
          .map((e) => OrderModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      orders.assignAll(list);
    } finally {
      loading(false);
    }
  }
}
