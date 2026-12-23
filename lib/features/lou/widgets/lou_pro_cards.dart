import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/lou_pro.dart';

/// Professionnels réellement trouvés : n'affiche que les champs présents en
/// base (aucune note, disponibilité ou lieu inventés).
class LouProCards extends StatelessWidget {
  final List<LouPro> pros;
  final Color accent;
  final ValueChanged<LouPro> onOpen;

  const LouProCards({super.key, required this.pros, required this.accent, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in pros) ...[
          _LouProCard(pro: p, accent: accent, onTap: () => onOpen(p)),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _LouProCard extends StatelessWidget {
  final LouPro pro;
  final Color accent;
  final VoidCallback onTap;

  const _LouProCard({required this.pro, required this.accent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final details = [pro.metier, pro.lieu].whereType<String>().join(' · ');
    return Material(
      color: const Color(0xFF1E293B),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key('lou_pro_${pro.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: accent.withValues(alpha: 0.2),
                child: Text(
                  pro.nom.isNotEmpty ? pro.nom[0].toUpperCase() : '?',
                  style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(pro.nom,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white)),
                        ),
                        if (pro.verifie) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified_rounded, size: 14, color: Color(0xFF38BDF8)),
                        ],
                      ],
                    ),
                    if (details.isNotEmpty)
                      Text(details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(fontSize: 12, color: Colors.white54)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (pro.note != null) ...[
                          const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFBBF24)),
                          const SizedBox(width: 2),
                          Text(pro.note!.toStringAsFixed(1),
                              style: GoogleFonts.inter(fontSize: 12, color: Colors.white70)),
                          const SizedBox(width: 10),
                        ],
                        if (pro.enLigne)
                          _tag('En ligne', const Color(0xFF10B981))
                        else if (pro.disponible)
                          _tag('Disponible', accent),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag(String label, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
        child: Text(label, style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: c)),
      );
}
