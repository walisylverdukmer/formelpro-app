import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

import 'pwa_installer.dart';

PwaInstaller createPwaInstaller() => _WebPwaInstaller();

/// Pont `window.ongereInstall` défini dans web/index.html (null si absent).
JSObject? get _bridge {
  if (!globalContext.has('ongereInstall')) return null;
  return globalContext['ongereInstall'] as JSObject?;
}

class _WebPwaInstaller implements PwaInstaller {
  @override
  PwaInstallState get state {
    try {
      final raw = _bridge?.callMethod<JSString>('state'.toJS).toDart;
      return switch (raw) {
        'installed' => PwaInstallState.installed,
        'available' => PwaInstallState.available,
        'ios' => PwaInstallState.iosHelp,
        'mac-safari' => PwaInstallState.macSafariHelp,
        _ => PwaInstallState.unavailable,
      };
    } catch (e) {
      debugPrint('[PWA] état indisponible : $e');
      return PwaInstallState.unavailable;
    }
  }

  @override
  Future<bool> prompt() async {
    try {
      final b = _bridge;
      if (b == null) return false;
      final outcome =
          await b.callMethod<JSPromise<JSString>>('prompt'.toJS).toDart;
      return outcome.toDart == 'accepted';
    } catch (e) {
      debugPrint('[PWA] installation impossible : $e');
      return false;
    }
  }

  @override
  Stream<void> get changes {
    late final StreamController<void> controller;
    final JSFunction listener = (() => controller.add(null)).toJS;
    controller = StreamController<void>(
      onListen: () => _call('subscribe', listener),
      onCancel: () => _call('unsubscribe', listener),
    );
    return controller.stream;
  }

  @override
  void setInlineVisible(bool visible) => _call('setInlineVisible', visible.toJS);

  void _call(String method, JSAny arg) {
    try {
      _bridge?.callMethod<JSAny?>(method.toJS, arg);
    } catch (e) {
      debugPrint('[PWA] pont indisponible : $e');
    }
  }
}
