import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/lou_chat_sheet.dart';
import '../services/lou_bridge.dart';
import '../services/lou_controller.dart';
import 'lou_avatar.dart';

/// Enveloppe l'application et superpose le bouton flottant de Lou.
/// Placé dans MaterialApp.builder : visible sur toutes les pages, visiteurs
/// compris. Se masque quand le clavier est ouvert ou la discussion affichée,
/// et reste au-dessus de la barre de navigation du bas.
class LouLauncher extends StatelessWidget {
  final Widget child;
  const LouLauncher({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom > 0;
    return Stack(
      children: [
        child,
        ValueListenableBuilder<bool>(
          valueListenable: LouBridge.chatOpen,
          builder: (_, open, __) {
            final visible = !open && !keyboard;
            return Positioned(
              right: 16,
              bottom: mq.padding.bottom + 84,
              child: IgnorePointer(
                ignoring: !visible,
                child: AnimatedOpacity(
                  opacity: visible ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const _LouFab(),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _LouFab extends StatelessWidget {
  const _LouFab();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LouController.instance,
      builder: (_, __) {
        final accent = LouController.instance.user.accent;
        return Semantics(
          button: true,
          label: "Ouvrir Lou, l'assistant OnGère",
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('lou_fab'),
              onTap: showLouChat,
              borderRadius: BorderRadius.circular(28),
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(color: accent.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 6)),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LouAvatar(accent: accent, size: 36),
                    const SizedBox(width: 8),
                    Text('Lou',
                        style: GoogleFonts.poppins(
                            fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
