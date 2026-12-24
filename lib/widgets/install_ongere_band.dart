import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/pwa_install/pwa_installer.dart';
import 'ongere_logo.dart';

/// Ligne « Installer OnGère » de la page d'accueil publique.
///
/// N'apparaît que si une installation est réellement possible :
/// installation native (Android, Chrome/Edge ordinateur) ou aide pas à pas
/// (iPhone/iPad, Safari sur Mac). Invisible si l'app est déjà installée.
class InstallOnGereBand extends StatefulWidget {
  const InstallOnGereBand({super.key, this.installer});

  /// Injectable pour les tests ; par défaut, l'implémentation de la plateforme.
  final PwaInstaller? installer;

  @override
  State<InstallOnGereBand> createState() => _InstallOnGereBandState();
}

class _InstallOnGereBandState extends State<InstallOnGereBand> {
  static const _accent = Color(0xFFE67E22);
  static const _slate = Color(0xFF64748B);
  static const _border = Color(0xFFE2E8F0);

  late final PwaInstaller _installer;
  late PwaInstallState _state;
  StreamSubscription<void>? _sub;
  bool _busy = false;

  bool get _visible =>
      _state != PwaInstallState.installed &&
      _state != PwaInstallState.unavailable;

  @override
  void initState() {
    super.initState();
    _installer = widget.installer ?? PwaInstaller();
    _state = _installer.state;
    _installer.setInlineVisible(_visible);
    _sub = _installer.changes.listen((_) => _refresh());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _installer.setInlineVisible(false);
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _state = _installer.state);
    _installer.setInlineVisible(_visible);
  }

  Future<void> _onTap() async {
    switch (_state) {
      case PwaInstallState.available:
        setState(() => _busy = true);
        await _installer.prompt();
        if (!mounted) return;
        setState(() => _busy = false);
        _refresh();
      case PwaInstallState.iosHelp:
        _showHelp(const [
          (Icons.ios_share_rounded, 'Dans Safari, touchez le bouton Partager'),
          (Icons.add_box_outlined, 'Choisissez « Sur l\'écran d\'accueil »'),
          (Icons.check_circle_outline_rounded, 'Touchez « Ajouter » : OnGère apparaît sur votre écran'),
        ], note: 'Sur un autre navigateur, ouvrez d\'abord cette page dans Safari.');
      case PwaInstallState.macSafariHelp:
        _showHelp(const [
          (Icons.menu_rounded, 'Dans Safari, ouvrez le menu Fichier'),
          (Icons.add_to_queue_rounded, 'Choisissez « Ajouter au Dock »'),
          (Icons.check_circle_outline_rounded, 'Validez : OnGère s\'ouvre comme une application'),
        ]);
      case PwaInstallState.installed:
      case PwaInstallState.unavailable:
        break;
    }
  }

  void _showHelp(List<(IconData, String)> steps, {String? note}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _InstallHelpSheet(steps: steps, note: note),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final native = _state == PwaInstallState.available;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const OnGereLogo(height: 28),
                      const SizedBox(height: 4),
                      Text(
                        'Accès rapide depuis votre écran d\'accueil',
                        style: GoogleFonts.inter(fontSize: 12, color: _slate, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _busy ? null : _onTap,
                  icon: Icon(
                    native ? Icons.download_rounded : Icons.add_to_home_screen_rounded,
                    size: 17,
                  ),
                  label: Text('Installer OnGère',
                      style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InstallHelpSheet extends StatelessWidget {
  const _InstallHelpSheet({required this.steps, this.note});

  final List<(IconData, String)> steps;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 24, right: 24, top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Installer OnGère',
                style: GoogleFonts.poppins(
                    fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
            const SizedBox(height: 16),
            for (final (i, step) in steps.indexed) ...[
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: const Color(0xFFE67E22),
                    child: Text('${i + 1}',
                        style: GoogleFonts.inter(
                            fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                  const SizedBox(width: 12),
                  Icon(step.$1, color: Colors.white70, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(step.$2,
                        style: GoogleFonts.inter(fontSize: 14, color: Colors.white, height: 1.4)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            if (note != null)
              Text(note!,
                  style: GoogleFonts.inter(fontSize: 12, color: Colors.white54, height: 1.5)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text('J\'ai compris',
                    style: GoogleFonts.inter(
                        fontWeight: FontWeight.w600, color: const Color(0xFFE67E22))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
