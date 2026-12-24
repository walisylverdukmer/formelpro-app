import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:formelpro/services/pwa_install/pwa_installer.dart';
import 'package:formelpro/widgets/install_ongere_band.dart';
import 'package:google_fonts/google_fonts.dart';

class _FakeInstaller implements PwaInstaller {
  _FakeInstaller(this.state, {this.accept = true});

  @override
  PwaInstallState state;
  final bool accept;
  int prompts = 0;
  final List<bool> inline = [];
  final _ctrl = StreamController<void>.broadcast();

  void emit(PwaInstallState s) {
    state = s;
    _ctrl.add(null);
  }

  @override
  Future<bool> prompt() async {
    prompts++;
    if (accept) state = PwaInstallState.installed;
    return accept;
  }

  @override
  Stream<void> get changes => _ctrl.stream;

  @override
  void setInlineVisible(bool visible) => inline.add(visible);
}

Future<void> _pump(WidgetTester t, PwaInstaller i) => t.pumpWidget(
      MaterialApp(home: Scaffold(body: InstallOnGereBand(installer: i))),
    );

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  const label = 'Installer OnGère';

  testWidgets('aucun bouton si l\'installation est impossible', (t) async {
    final i = _FakeInstaller(PwaInstallState.unavailable);
    await _pump(t, i);
    expect(find.text(label), findsNothing);
    expect(i.inline.last, isFalse);
  });

  testWidgets('aucune invitation si OnGère est déjà installé', (t) async {
    await _pump(t, _FakeInstaller(PwaInstallState.installed));
    expect(find.text(label), findsNothing);
  });

  testWidgets('installation native : ouvre la fenêtre puis disparaît', (t) async {
    final i = _FakeInstaller(PwaInstallState.available);
    await _pump(t, i);
    expect(find.text(label), findsOneWidget);
    expect(i.inline.last, isTrue);
    await t.tap(find.text(label));
    await t.pumpAndSettle();
    expect(i.prompts, 1);
    expect(find.text(label), findsNothing);
    expect(i.inline.last, isFalse);
  });

  testWidgets('installation refusée : le bouton reste utilisable', (t) async {
    final i = _FakeInstaller(PwaInstallState.available, accept: false);
    await _pump(t, i);
    await t.tap(find.text(label));
    await t.pumpAndSettle();
    expect(i.prompts, 1);
  });

  testWidgets('iPhone : affiche l\'aide Partager > Sur l\'écran d\'accueil', (t) async {
    final i = _FakeInstaller(PwaInstallState.iosHelp);
    await _pump(t, i);
    await t.tap(find.text(label));
    await t.pumpAndSettle();
    expect(i.prompts, 0);
    expect(find.textContaining('Partager'), findsOneWidget);
    expect(find.textContaining('Sur l\'écran d\'accueil'), findsOneWidget);
  });

  testWidgets('Safari Mac : affiche l\'aide Ajouter au Dock', (t) async {
    await _pump(t, _FakeInstaller(PwaInstallState.macSafariHelp));
    await t.tap(find.text(label));
    await t.pumpAndSettle();
    expect(find.textContaining('Ajouter au Dock'), findsOneWidget);
  });

  testWidgets('apparaît quand le navigateur propose l\'installation', (t) async {
    final i = _FakeInstaller(PwaInstallState.unavailable);
    await _pump(t, i);
    expect(find.text(label), findsNothing);
    i.emit(PwaInstallState.available);
    await t.pump();
    expect(find.text(label), findsOneWidget);
  });
}
