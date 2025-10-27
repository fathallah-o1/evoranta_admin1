import 'dart:async';
import 'package:get/get.dart';
import '../core/services/api_service.dart';
import '../core/config/env.dart';
import '../data/models/order_model.dart';

class OrdersController extends GetxController {
  final _api = ApiService();

  final loading = false.obs;
  final orders = <OrderModel>[].obs;

  /// 0 الكل - 1 pending - 2 processing - 3 cancelled - 4 success
  final filterIndex = 0.obs;

  /// نص البحث
  final search = ''.obs;

  Timer? _pollTimer;
  Worker? _filterWorker;
  Worker? _searchWorker;

  @override
  void onInit() {
    super.onInit();

    fetch();

    _filterWorker = ever<int>(filterIndex, (_) => fetch());

    _searchWorker = debounce<String>(
      search,
      (_) => orders.refresh(),
      time: const Duration(milliseconds: 500),
    );

    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => fetch(silent: true),
    );
  }

  @override
  void onClose() {
    _pollTimer?.cancel();
    _filterWorker?.dispose();
    _searchWorker?.dispose();
    super.onClose();
  }

  String? _statusByIndex(int i) {
    return switch (i) {
      0 => null,
      1 => 'pending',
      2 => 'processing',
      3 => 'cancelled',
      4 => 'success',
      _ => null,
    };
  }

  Future<void> fetch({bool silent = false}) async {
    try {
      if (!silent) loading(true);

      final status = _statusByIndex(filterIndex.value);
      final res = await _api.get(
        Env.ordersList,
        query: {if (status != null) 'status': status},
      );

      List data;
      if (res is List) {
        data = res;
      } else if (res is Map && res['data'] is List) {
        data = res['data'] as List;
      } else if (res is Map && res['orders'] is List) {
        data = res['orders'] as List;
      } else {
        data = const [];
      }

      orders.assignAll(
        data.map<OrderModel>(
          (e) => OrderModel.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      );
    } catch (e) {
      Get.snackbar(
        'خطأ',
        'تعذّر جلب الطلبات: $e',
        snackPosition: SnackPosition.TOP,
      );
    } finally {
      if (!silent) loading(false);
    }
  }

  void setFilter(int i) {
    if (i == filterIndex.value) return;
    filterIndex.value = i;
  }

  void setSearch(String q) {
    search.value = q;
  }

  Future<void> updateStatus(int orderId, String status) async {
    try {
      await _api.postForm(Env.orderUpdate, {
        'order_id': '$orderId',
        'status': status,
      });

      final idx = orders.indexWhere((o) => o.id == orderId);
      if (idx != -1) {
        orders[idx] = _cloneWithStatus(orders[idx], status);
        orders.refresh();
      } else {
        await fetch(silent: true);
      }

      Get.snackbar(
        'تم',
        'تم تغيير حالة الطلب #$orderId إلى $status',
        snackPosition: SnackPosition.TOP,
      );
    } catch (e) {
      Get.snackbar(
        'خطأ',
        'تعذّر تحديث الحالة: $e',
        snackPosition: SnackPosition.TOP,
      );
    }
  }

  /// بحث + فلترة محلية حسب موديلك
  List<OrderModel> get filtered {
    final q = search.value.trim();
    final st = _statusByIndex(filterIndex.value);

    return orders.where((o) {
      final okStatus = st == null ? true : o.status == st;
      final idStr = '${o.id}';
      final userStr = '${o.userId}';
      final addr = o.address;
      final drvName = (o.driverName ?? '');
      final drvPhone = (o.driverPhone ?? '');

      final okSearch =
          q.isEmpty ||
          idStr.contains(q) ||
          userStr.contains(q) ||
          addr.contains(q) ||
          drvName.contains(q) ||
          drvPhone.contains(q);

      return okStatus && okSearch;
    }).toList();
  }

  /// لأن OrderModel ما فيه toJson/copyWith، نعمل استنساخ يدوي
  OrderModel _cloneWithStatus(OrderModel o, String newStatus) {
    return OrderModel(
      id: o.id,
      userId: o.userId,
      address: o.address,
      total: o.total,
      status: newStatus,
      statusOrder: o.statusOrder,
      driverI: o.driverI,
      driverName: o.driverName,
      driverPhone: o.driverPhone,
      createdAt: o.createdAt,
    );
  }
}
