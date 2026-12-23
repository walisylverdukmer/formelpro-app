import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/lou_action.dart';
import '../models/lou_message.dart';

/// Bouton d'action guidée sous un message de Lou.
class LouActionButton extends StatelessWidget {
  final LouAction action;
  final LouActionState state;
  final Color accent;
  final VoidCallback onTap;

  const LouActionButton({
    super.key,
    required this.action,
    required this.state,
    required this.accent,
    required this.onTap,
  });

  IconData get _icon => switch (action.type) {
        'search_service' => Icons.search_rounded,
        'prepare_request' => Icons.edit_note_rounded,
        'start_signup' => Icons.person_add_alt_1_rounded,
        'prefill_profile' => Icons.assignment_ind_rounded,
        'update_profile' => Icons.save_rounded,
        _ => Icons.arrow_forward_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final done = state == LouActionState.done;
    final running = state == LouActionState.running;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: running ? null : onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: done ? Colors.white.withValues(alpha: 0.06) : accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: done ? Colors.white12 : accent.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (running)
                SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: accent))
              else
                Icon(done ? Icons.check_circle_rounded : _icon, size: 18, color: done ? Colors.white54 : accent),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  action.label,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: done ? Colors.white54 : Colors.white,
                  ),
                ),
              ),
              if (action.mustConfirm && !done) ...[
                const SizedBox(width: 6),
                const Icon(Icons.verified_user_outlined, size: 14, color: Colors.white38),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Suggestions de réponses rapides.
class LouSuggestions extends StatelessWidget {
  final List<String> items;
  final Color accent;
  final ValueChanged<String> onTap;

  const LouSuggestions({super.key, required this.items, required this.accent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [for (final s in items) _chip(s)],
    );
  }

  Widget _chip(String s) => ActionChip(
        label: Text(s),
        labelStyle: GoogleFonts.inter(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w500),
        backgroundColor: const Color(0xFF0F172A),
        side: BorderSide(color: accent.withValues(alpha: 0.5)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onPressed: () => onTap(s),
      );
}

/// Bouton « Réessayer » sous un message d'erreur.
class LouRetryButton extends StatelessWidget {
  final VoidCallback onTap;
  const LouRetryButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.refresh_rounded, size: 16, color: Colors.white70),
      label: Text('Réessayer', style: GoogleFonts.inter(fontSize: 13, color: Colors.white70)),
      style: TextButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

/// Fenêtre de confirmation obligatoire avant une action sensible.
Future<bool> showLouConfirmation(BuildContext context, LouAction action, Color accent) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1E293B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text('Confirmation',
          style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
      content: SingleChildScrollView(
        child: Text(action.confirmationText,
            style: GoogleFonts.inter(fontSize: 14, color: Colors.white70, height: 1.5)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Annuler', style: GoogleFonts.inter(color: Colors.white54)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: accent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Text('Confirmer', style: GoogleFonts.inter(color: Colors.white, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
  return ok == true;
}
