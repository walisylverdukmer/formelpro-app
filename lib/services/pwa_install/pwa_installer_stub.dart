import 'pwa_installer.dart';

PwaInstaller createPwaInstaller() => const _NoPwaInstaller();

class _NoPwaInstaller implements PwaInstaller {
  const _NoPwaInstaller();

  @override
  PwaInstallState get state => PwaInstallState.unavailable;

  @override
  Future<bool> prompt() async => false;

  @override
  Stream<void> get changes => const Stream<void>.empty();

  @override
  void setInlineVisible(bool visible) {}
}
