import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/lou_message.dart';
import 'lou_avatar.dart';

/// Bulle de message : utilisateur à droite (couleur pays), Lou à gauche.
class LouMessageBubble extends StatelessWidget {
  final LouMessage message;
  final Color accent;
  final Widget? footer;

  const LouMessageBubble({
    super.key,
    required this.message,
    required this.accent,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final maxW = MediaQuery.of(context).size.width * 0.78;
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxW > 360 ? 360 : maxW),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isUser
            ? accent
            : message.isError
                ? const Color(0xFF3B1D24)
                : const Color(0xFF1E293B),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(isUser ? 20 : 6),
          bottomRight: Radius.circular(isUser ? 6 : 20),
        ),
        border: message.isError
            ? Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.4))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.isError) ...[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off_rounded, size: 14, color: Color(0xFFFCA5A5)),
                const SizedBox(width: 6),
                Text('Oups', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFFFCA5A5))),
              ],
            ),
            const SizedBox(height: 4),
          ],
          SelectableText(
            message.text,
            style: GoogleFonts.inter(fontSize: 14, color: Colors.white, height: 1.45),
          ),
          if (message.fromExternalAi) ...[
            const SizedBox(height: 6),
            Text('Réponse IA',
                style: GoogleFonts.inter(fontSize: 11, color: Colors.white38, fontStyle: FontStyle.italic)),
          ],
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            LouAvatar(accent: accent, size: 28),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                bubble,
                if (footer != null) ...[const SizedBox(height: 8), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Indicateur « Lou écrit… ».
class LouTypingIndicator extends StatelessWidget {
  final Color accent;
  const LouTypingIndicator({super.key, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          LouAvatar(accent: accent, size: 28),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                ),
                const SizedBox(width: 10),
                Text('Lou réfléchit…', style: GoogleFonts.inter(fontSize: 13, color: Colors.white54)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
