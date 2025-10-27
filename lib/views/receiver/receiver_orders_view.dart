import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iforenta_admin_2/controllers/ReceiverOrdersController.dart';
import 'package:iforenta_admin_2/controllers/drivers_controller.dart'; // ⬅️ جديد

class ReceiverOrdersView extends StatelessWidget {
  const ReceiverOrdersView({super.key});

  @override
  Widget build(BuildContext context) {
    // حاول استخدم الموجود، ولو مش موجود نزله
    final c = Get.isRegistered<ReceiverOrdersController>()
        ? Get.find<ReceiverOrdersController>()
        : Get.put(ReceiverOrdersController());

    // كنترولر السائقين
    final driversC = Get.isRegistered<DriversController>()
        ? Get.find<DriversController>()
        : Get.put(DriversController());

    // تحميل أولي للسائقين
    if (driversC.drivers.isEmpty && driversC.loading.isFalse) {
      driversC.fetchDrivers();
    }

    Color badgeColor0(String status) {
      switch (status) {
        case 'pending':
          return Colors.orange;
        case 'processing':
          return Colors.blue;
        case 'assigned':
          return Colors.teal;
        default:
          return Colors.grey;
      }
    }

    String badgeText(String status) {
      switch (status) {
        case 'pending':
          return 'معلّق';
        case 'processing':
          return 'جاري التحضير';
        case 'assigned':
          return 'جاري التوصيل';
        default:
          return status;
      }
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Obx(() {
          if (c.loading.value) {
            return const Center(child: CircularProgressIndicator());
          }

          if (c.orders.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => c.fetch(),
              child: ListView(
                children: const [
                  SizedBox(height: 120),
                  Icon(Icons.inbox_outlined, size: 56, color: Colors.grey),
                  SizedBox(height: 12),
                  Center(child: Text('لا توجد طلبات معلّقة أو قيد التحضير')),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => c.fetch(),
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: c.orders.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final o = c.orders[i];
                final badgeColor = badgeColor0(o.status);

                // نسخة البنود + الكاش الحالي لعرض عدد العناصر
                final v = c.itemsVersion[o.id] ?? 0;
                final cachedItems = c.itemsCache[o.id];

                return Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                  child: ExpansionTile(
                    key: ValueKey('order_${o.id}_v$v'),
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    onExpansionChanged: (opened) {
                      if (opened) {
                        // جلب إجباري عند فتح البطاقة
                        c.loadItems(o.id, force: true);
                      }
                    },
                    title: Row(
                      children: [
                        Text(
                          'طلب #${o.id}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        // شارة عدد العناصر إن وُجدت في الكاش
                        if (cachedItems != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black12,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text('${cachedItems.length} عنصر'),
                          ),
                        ],
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withOpacity(.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: badgeColor.withOpacity(.35),
                            ),
                          ),
                          child: Text(
                            badgeText(o.status),
                            style: TextStyle(color: badgeColor),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6.0, right: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (o.address.isNotEmpty)
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    o.address,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.local_shipping_outlined,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                o.statusOrder == 'pickup'
                                    ? 'استلام ذاتي'
                                    : 'توصيل',
                              ),
                              const Spacer(),
                              Text(
                                '${o.total.toStringAsFixed(2)} د.ل',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    children: [
                      // تفاصيل العناصر
                      FutureBuilder(
                        key: ValueKey('fb_${o.id}_$v'),
                        future: c.loadItems(o.id),
                        builder: (ctx, snap) {
                          if (snap.connectionState == ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.all(12),
                              child: LinearProgressIndicator(),
                            );
                          }
                          final items =
                              snap.data ?? const <ReceiverOrderItem>[];

                          if (items.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'لا توجد تفاصيل عناصر لهذا الطلب (ID=${o.id})',
                                      style: const TextStyle(
                                        color: Colors.black54,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'تحديث التفاصيل',
                                    icon: const Icon(Icons.refresh),
                                    onPressed: () async {
                                      await c.loadItems(o.id, force: true);
                                      // رفع النسخة يُجبر FutureBuilder على إعادة البناء
                                      c.itemsVersion[o.id] =
                                          (c.itemsVersion[o.id] ?? 0) + 1;
                                      c.orders.refresh();
                                    },
                                  ),
                                ],
                              ),
                            );
                          }

                          return Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                            child: Column(
                              children: items.map((it) {
                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.fastfood_outlined),
                                  title: Text(it.title),
                                  subtitle: Text(
                                    'الكمية: ${it.quantity} • سعر الوحدة: ${it.unitPrice.toStringAsFixed(2)}',
                                  ),
                                  trailing: Text(
                                    it.lineTotal.toStringAsFixed(2),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          );
                        },
                      ),
                      const Divider(height: 1),

                      // إجراءات الطلب
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            if (o.status == 'pending') ...[
                              Expanded(
                                child: OutlinedButton.icon(
                                  icon: const Icon(Icons.close_rounded),
                                  label: const Text('رفض'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                    side: const BorderSide(color: Colors.red),
                                  ),
                                  onPressed: () => c.reject(o.id),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton.icon(
                                  icon: const Icon(Icons.check_rounded),
                                  label: const Text('موافقة (جاري التحضير)'),
                                  onPressed: () async {
                                    await c.approve(o.id);
                                  },
                                ),
                              ),
                            ] else if (o.status == 'processing') ...[
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () async {
                                    final driverId = await _pickDriverDialog(
                                      driversC,
                                    );
                                    if (driverId == null) return;
                                    await driversC.assignOrderToDriver(
                                      orderId: o.id,
                                      driverId: driverId,
                                    );
                                    Get.snackbar(
                                      'تم',
                                      'تم تكليف السائق للطلب #${o.id}',
                                      snackPosition: SnackPosition.BOTTOM,
                                    );
                                    // حدث قائمة الطلبات بعد التكليف
                                    await c.fetch(silent: true);
                                  },
                                  icon: const Icon(Icons.local_shipping),
                                  label: const Text('تكليف سائق'),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        }),
      ),
    );
  }

  /// Dialog لاختيار السائق
  Future<int?> _pickDriverDialog(DriversController c) async {
    return Get.dialog<int>(
      AlertDialog(
        title: const Text('اختر السائق'),
        content: SizedBox(
          width: double.maxFinite,
          child: Obx(() {
            if (c.loading.value) {
              return const Center(child: CircularProgressIndicator());
            }
            final list = c.drivers;
            if (list.isEmpty) return const Text('لا يوجد سائقون');

            return ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final d = list[i];
                return ListTile(
                  leading: CircleAvatar(
                    child: Text(d.name.isNotEmpty ? d.name[0] : '?'),
                  ),
                  title: Text(d.name),
                  subtitle: Text(d.phone),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Get.back(result: d.id),
                );
              },
            );
          }),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('إلغاء')),
        ],
      ),
    );
  }
}
