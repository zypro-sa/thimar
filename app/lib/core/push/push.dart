import 'push_stub.dart' if (dart.library.js_interop) 'push_web.dart' as impl;

/// إشعارات الجوال (Web Push) عبر نسخة الويب.
class PushSupport {
  static bool get supported => impl.supported();

  /// granted | denied | default | unsupported
  static String get permission => impl.permission();

  /// هل التطبيق مفتوح من الشاشة الرئيسية (شرط الآيفون للإشعارات)
  static bool get standalone => impl.standalone();

  /// يجب استدعاؤها مباشرة من ضغطة زر.
  static Future<String?> subscribe(String vapidPublicKey) => impl.subscribe(vapidPublicKey);

  static Future<String?> unsubscribe() => impl.unsubscribe();
}
