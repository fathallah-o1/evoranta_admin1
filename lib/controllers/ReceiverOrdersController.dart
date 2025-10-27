import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import '../core/services/api_service.dart';
import '../core/config/env.dart';

class ReceiverOrder {
  final int id;
  final int userId;
  final String address;
  final int paymentMethod;
  final double total;
  String status; // pending | processing | ...
  final String statusOrder; // delivery | pickup
  final String createdAt;

  ReceiverOrder({
    required this.id,
    required this.userId,
    required this.address,
    required this.paymentMethod,
    required this.total,
    required this.status,
    required this.statusOrder,
    required this.createdAt,
  });

  factory ReceiverOrder.fromJson(Map<String, dynamic> j) => ReceiverOrder(
    id: int.tryParse('${j['id']}') ?? 0,
    userId: int.tryParse('${j['user_id']}') ?? 0,
    address: (j['address'] ?? '').toString(),
    paymentMethod: int.tryParse('${j['payment_method'] ?? 0}') ?? 0,
    total: (j['total'] is num)
        ? (j['total'] as num).toDouble()
        : (double.tryParse('${j['total'] ?? 0}') ?? 0.0),
    status: (j['status'] ?? j['normalized_status'] ?? '').toString(),
    statusOrder: (j['status_order'] ?? '').toString(),
    createdAt: (j['created_at'] ?? '').toString(),
  );
}

class ReceiverOrderItem {
  final int itemId;
  final String title;
  final int quantity;
  final double unitPrice;
  final double lineTotal;

  ReceiverOrderItem({
    required this.itemId,
    required this.title,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  factory ReceiverOrderItem.fromJson(Map<String, dynamic> j) =>
      ReceiverOrderItem(
        itemId: int.tryParse('${j['item_id'] ?? 0}') ?? 0,
        title: (j['title'] ?? 'صنف').toString(),
        quantity: int.tryParse('${j['quantity'] ?? 1}') ?? 1,
        unitPrice: (j['unit_price'] is num)
            ? (j['unit_price'] as num).toDouble()
            : (double.tryParse('${j['unit_price'] ?? 0}') ?? 0.0),
        lineTotal: (j['line_total'] is num)
            ? (j['line_total'] as num).toDouble()
            : (double.tryParse('${j['line_total'] ?? 0}') ?? 0.0),
      );
}

class ReceiverOrdersController extends GetxController
    with WidgetsBindingObserver {
  final _api = ApiService();

  final loading = false.obs;
  final orders = <ReceiverOrder>[].obs;

  final Map<int, List<ReceiverOrderItem>> itemsCache = {};
  final Map<int, int> itemsVersion = {};

  Timer? _poll;
  Timer? _liveTimer;
  final int pollSeconds = 10;
  int _lastVersion = -1;

  /// الحالات التي يجب أن تظل ظاهرة في “مستقبل الطلبات”
  static const Set<String> _visibleStatuses = {'pending', 'processing'};

  /// حالات نطبعها إلى processing
  static const Set<String> _processingAliases = {
    'approved',
    'accepted',
    'preparing',
    'in_prep',
    'readying',
  };

  String _normalizeStatus(String s) {
    final x = s.toLowerCase().trim();
    if (_processingAliases.contains(x)) return 'processing';
    return x;
  }

  /// تثبيت تفاؤلي: نخلي الطلب ظاهر بعد الموافقة حتى يتم التكليف
  /// نحدد مدة التثبيت احتياطياً 15 دقيقة (تقدر تغيّرها)
  final Map<int, DateTime> _stickyUntil = {};
  final Duration _stickyDuration = const Duration(minutes: 15);

  bool _isSticky(int id) {
    final t = _stickyUntil[id];
    if (t == null) return false;
    if (DateTime.now().isAfter(t)) {
      _stickyUntil.remove(id);
      return false;
    }
    return true;
  }

  @override
  void onReady() {
    super.onReady();
    WidgetsBinding.instance.addObserver(this);
    fetch(); // أول تحميل
    _startLiveWatcher(); // مراقبة شبه لحظية
    _poll = Timer.periodic(
      // احتياطي
      Duration(seconds: pollSeconds),
      (_) => fetch(silent: true),
    );
  }

  @override
  void onClose() {
    _poll?.cancel();
    _liveTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkVersion();
  }

  /* ===================== Live watcher ===================== */

  void _startLiveWatcher() {
    _liveTimer?.cancel();
    _liveTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _checkVersion(),
    );
  }

  Future<void> _checkVersion() async {
    try {
      final res = await _api.get(
        Env.ordersVersion,
        query: {'t': DateTime.now().millisecondsSinceEpoch.toString()},
      );
      final obj = (res is String) ? jsonDecode(res) : res;
      final v = (obj is Map && obj['v'] != null)
          ? int.tryParse('${obj['v']}')
          : null;
      if (v == null) return;
      if (_lastVersion == -1) {
        _lastVersion = v;
        return;
      }
      if (v != _lastVersion) {
        _lastVersion = v;
        await fetch(silent: true);
      }
    } catch (_) {
      /* تجاهل */
    }
  }

  /* ===================== Helpers ===================== */

  List<ReceiverOrder> _parseAndFilter(dynamic res) {
    final list = <ReceiverOrder>[];

    List data = const [];
    if (res is Map && res['orders'] is List) {
      data = res['orders'] as List;
    } else if (res is List)
      data = res;

    for (final e in data) {
      final o = ReceiverOrder.fromJson(Map<String, dynamic>.from(e as Map));
      o.status = _normalizeStatus(o.status);
      if (_visibleStatuses.contains(o.status)) {
        list.add(o);
      }
    }
    return list;
  }

  /* ===================== Orders ===================== */

  Future<void> fetch({bool silent = false}) async {
    try {
      if (!silent) loading(true);

      // نطلب من الـ API الحالات اللي تهم المستقبل (لو يدعم status متعدد)
      // وإلا نكتفي بردّه الافتراضي ونفلتر محلياً.
      dynamic res;
      try {
        res = await _api.get(
          Env.ordersList,
          query: {
            // حاول تمرير أكثر من حالة مفصولة بفواصل لو سكربت السيرفر يدعم
            'status': 'pending,processing,approved,accepted,preparing',
            't': '${DateTime.now().millisecondsSinceEpoch}',
          },
        );
      } catch (_) {
        // fallback بدون باراميتر status
        res = await _api.get(
          Env.ordersList,
          query: {'t': '${DateTime.now().millisecondsSinceEpoch}'},
        );
      }

      final fresh = _parseAndFilter(res);

      // دمج تثبيت تفاؤلي: أي طلب sticky نحافظ عليه حتى لو السيرفر ما رجّعهوش مؤقتاً
      final stickyKept = <ReceiverOrder>[];
      for (final o in orders) {
        if (_isSticky(o.id) && _visibleStatuses.contains(o.status)) {
          // لو مش موجود في fresh (بسبب تأخير سيرفر)، أضفه
          final exists = fresh.any((x) => x.id == o.id);
          if (!exists) stickyKept.add(o);
        }
      }

      final merged = [...fresh, ...stickyKept];

      // إزالة التكرار
      final seen = <int>{};
      final unique = <ReceiverOrder>[];
      for (final o in merged) {
        if (seen.add(o.id)) unique.add(o);
      }

      unique.sort((a, b) => b.id.compareTo(a.id));
      orders.assignAll(unique);
    } catch (e) {
      // لا تفرّغ القائمة مباشرة (عشان ما نحذفش المثبّتة)
      if (!silent) {
        Get.snackbar(
          'خطأ',
          'تعذّر جلب الطلبات: $e',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    } finally {
      if (!silent) loading(false);
    }
  }

  /* ===================== Items ===================== */

  Future<List<ReceiverOrderItem>> loadItems(
    int orderId, {
    bool force = false,
  }) async {
    if (!force && itemsCache.containsKey(orderId)) {
      return itemsCache[orderId]!;
    }
    try {
      final res = await _api.get(
        Env.orderItems,
        query: {
          'order_id': '$orderId',
          't': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );

      // Debug اختياري
      try {
        final pretty = const JsonEncoder.withIndent(
          '  ',
        ).convert(res is String ? jsonDecode(res) : res);
        Get.log('get_order_items($orderId): $pretty');
      } catch (_) {}

      List<Map<String, dynamic>> raw;
      if (res is Map && res['items'] is List) {
        raw = (res['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } else if (res is Map && res['data'] is List) {
        raw = (res['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } else if (res is List) {
        raw = res.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else if (res is String) {
        final j = jsonDecode(res);
        if (j is Map && j['items'] is List) {
          raw = (j['items'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
        } else if (j is List) {
          raw = j.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        } else {
          raw = const [];
        }
      } else {
        raw = const [];
      }

      final out = raw.map(ReceiverOrderItem.fromJson).toList();

      if (out.isNotEmpty) {
        itemsCache[orderId] = out;
      } else {
        itemsCache.remove(orderId);
      }

      itemsVersion[orderId] = (itemsVersion[orderId] ?? 0) + 1;
      return out;
    } catch (e) {
      itemsCache.remove(orderId);
      itemsVersion[orderId] = (itemsVersion[orderId] ?? 0) + 1;
      return [];
    }
  }

  /* ===================== Actions ===================== */

  Future<void> approve(int orderId) async {
    try {
      final res = await _api.postForm(Env.orderUpdate, {
        'order_id': '$orderId',
        'action': 'approve',
      });

      // اقرأ الحالة الراجعة (لو رجّع approved أو غيرها)
      String? newStatus;
      final obj = (res is String) ? jsonDecode(res) : res;
      if (obj is Map) {
        newStatus = (obj['status'] ?? obj['new_status'])?.toString();
      }

      final idx = orders.indexWhere((o) => o.id == orderId);
      if (idx != -1) {
        final normalized = _normalizeStatus(newStatus ?? 'processing');
        orders[idx].status = normalized; // ثبّت كـ processing للعرض
        orders.refresh();
      } else {
        // لو الطلب مش موجود في القائمة لأي سبب، أضِفه كتثبيت تفاؤلي
        orders.insert(
          0,
          ReceiverOrder(
            id: orderId,
            userId: 0,
            address: '',
            paymentMethod: 0,
            total: 0,
            status: 'processing',
            statusOrder: '',
            createdAt: DateTime.now().toIso8601String(),
          ),
        );
      }

      // فعّل التثبيت لغاية التكليف/مدة التثبيت
      _stickyUntil[orderId] = DateTime.now().add(_stickyDuration);

      // امسح كاش البنود، وزِد النسخة
      itemsCache.remove(orderId);
      itemsVersion[orderId] = (itemsVersion[orderId] ?? 0) + 1;

      Get.snackbar(
        'تم',
        'تمت الموافقة (جاري التحضير)',
        snackPosition: SnackPosition.BOTTOM,
      );
      _checkVersion(); // إشعار للـ watcher
    } catch (e) {
      Get.snackbar(
        'خطأ',
        'تعذّر الموافقة: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  Future<void> reject(int orderId) async {
    try {
      await _api.postForm(Env.orderUpdate, {
        'order_id': '$orderId',
        'action': 'reject',
      });
    } finally {
      orders.removeWhere((o) => o.id == orderId);
      itemsCache.remove(orderId);
      itemsVersion.remove(orderId);
      _stickyUntil.remove(orderId);
      _checkVersion();
    }
  }

  Future<void> assignDriver(int orderId, int driverId) async {
    try {
      await _api.postForm(Env.assignDriver, {
        'order_id': '$orderId',
        'driver_id': '$driverId',
      });
    } finally {
      // عند التكليف فقط نزيله من شاشة المستقبل
      orders.removeWhere((o) => o.id == orderId);
      itemsCache.remove(orderId);
      itemsVersion.remove(orderId);
      _stickyUntil.remove(orderId);
      _checkVersion();
    }
  }
}
