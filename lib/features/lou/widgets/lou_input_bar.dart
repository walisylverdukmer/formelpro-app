import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Champ de saisie et bouton d'envoi.
class LouInputBar extends StatefulWidget {
  final Color accent;
  final bool enabled;
  final ValueChanged<String> onSend;

  const LouInputBar({super.key, required this.accent, required this.enabled, required this.onSend});

  @override
  State<LouInputBar> createState() => _LouInputBarState();
}

class _LouInputBarState extends State<LouInputBar> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final t = _ctrl.text.trim();
    if (t.isEmpty || !widget.enabled) return;
    _ctrl.clear();
    widget.onSend(t);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('lou_input'),
                controller: _ctrl,
                focusNode: _focus,
                minLines: 1,
                maxLines: 4,
                maxLength: 800,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _send(),
                style: GoogleFonts.inter(fontSize: 14, color: Colors.white),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Écrivez votre message…',
                  hintStyle: GoogleFonts.inter(fontSize: 14, color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF1E293B),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: widget.enabled ? widget.accent : Colors.white12,
              shape: const CircleBorder(),
              child: IconButton(
                key: const Key('lou_send'),
                tooltip: 'Envoyer',
                onPressed: widget.enabled ? _send : null,
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
