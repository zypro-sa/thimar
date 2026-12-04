import 'dart:js_interop';

@JS('thimarPushSupported')
external JSBoolean _supported();

@JS('thimarPushPermission')
external JSString _permission();

@JS('thimarPushStandalone')
external JSBoolean _standalone();

@JS('thimarPushSubscribe')
external JSPromise<JSString> _subscribe(JSString key);

@JS('thimarPushUnsubscribe')
external JSPromise<JSString> _unsubscribe();

bool supported() {
  try {
    return _supported().toDart;
  } catch (_) {
    return false;
  }
}

String permission() {
  try {
    return _permission().toDart;
  } catch (_) {
    return 'unsupported';
  }
}

bool standalone() {
  try {
    return _standalone().toDart;
  } catch (_) {
    return false;
  }
}

Future<String?> subscribe(String key) async {
  final s = (await _subscribe(key.toJS).toDart).toDart;
  return s.isEmpty ? null : s;
}

Future<String?> unsubscribe() async {
  final s = (await _unsubscribe().toDart).toDart;
  return s.isEmpty ? null : s;
}
