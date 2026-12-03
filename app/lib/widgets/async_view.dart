import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';

/// يعرض التحميل والخطأ لأي بيانات بشكل موحد
Widget asyncView<T>(AsyncValue<T> value, Widget Function(T data) data, {VoidCallback? onRetry}) {
  return value.when(
    data: data,
    loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
    error: (e, _) => Builder(
      builder: (context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_outlined, size: 40, color: context.palette.muted),
            const SizedBox(height: 8),
            Text('تعذّر تحميل البيانات', style: TextStyle(color: context.palette.muted)),
            if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ]),
        ),
      ),
    ),
  );
}
