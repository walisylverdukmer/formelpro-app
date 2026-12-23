import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:formelpro/services/notification_router.dart';

import '../models/lou_action.dart';
import '../models/lou_message.dart';
import '../models/lou_pro.dart';
import '../services/lou_bridge.dart';
import '../services/lou_controller.dart';
import '../widgets/lou_action_widgets.dart';
import '../widgets/lou_avatar.dart';
import '../widgets/lou_input_bar.dart';
import '../widgets/lou_message_bubble.dart';
import '../widgets/lou_pro_cards.dart';

/// Ouvre la discussion avec Lou par-dessus la page courante.
Future<void> showLouChat([LouController? controller]) async {
  final ctx = navigatorKey.currentContext;
  if (ctx == null || LouBridge.chatOpen.value) return;
  final c = controller ?? LouController.instance;
  c.open();
  LouBridge.chatOpen.value = true;
  try {
    await showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 520),
      routeSettings: const RouteSettings(name: 'lou'),
      builder: (_) => LouChatSheet(controller: c),
    );
  } finally {
    LouBridge.chatOpen.value = false;
  }
}

class LouChatSheet extends StatefulWidget {
  final LouController controller;
  const LouChatSheet({super.key, required this.controller});

  @override
  State<LouChatSheet> createState() => _LouChatSheetState();
}

class _LouChatSheetState extends State<LouChatSheet> {
  final _scroll = ScrollController();
  LouController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom(jump: true));
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    _scroll.dispose();
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _toBottom());
  }

  void _toBottom({bool jump = false}) {
    if (!_scroll.hasClients) return;
    final end = _scroll.position.maxScrollExtent;
    jump
        ? _scroll.jumpTo(end)
        : _scroll.animateTo(end, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> _onAction(LouMessage m) async {
    final accent = _c.user.accent;
    await _c.runAction(
      m,
      (a) => showLouConfirmation(context, a, accent),
      beforeExecute: (LouAction a) {
        // Les actions de navigation s'ouvrent à la place du panneau.
        if (!a.isServerSide && mounted) Navigator.of(context).pop();
      },
    );
  }

  // La fiche s'ouvre à la place du panneau ; la conversation est conservée.
  void _openPro(LouPro pro) {
    Navigator.of(context).pop();
    _c.openPro(pro);
  }

  Future<void> _newConversation() async {
    _c.reset();
    _c.open();
  }

  @override
  Widget build(BuildContext context) {
    final accent = _c.user.accent;
    final h = MediaQuery.of(context).size.height;
    final msgs = _c.messages;
    final lastLou = msgs.lastIndexWhere((m) => !m.isUser);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: h * 0.82,
        decoration: const BoxDecoration(
          color: Color(0xFF0F172A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            _buildHeader(accent),
            const Divider(height: 1, color: Colors.white10),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                itemCount: msgs.length + (_c.loading ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i >= msgs.length) return LouTypingIndicator(accent: accent);
                  return _buildMessage(msgs[i], accent, isLastLou: i == lastLou && !_c.loading);
                },
              ),
            ),
            LouInputBar(
              accent: accent,
              enabled: !_c.loading,
              onSend: _c.send,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              LouAvatar(accent: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lou', style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
                    Text("Votre assistant OnGère · sans historique",
                        style: GoogleFonts.inter(fontSize: 12, color: Colors.white38)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Nouvelle conversation',
                onPressed: _c.loading ? null : _newConversation,
                icon: const Icon(Icons.refresh_rounded, color: Colors.white54),
              ),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white54),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(LouMessage m, Color accent, {required bool isLastLou}) {
    final footer = <Widget>[
      if (m.pros.isNotEmpty)
        LouProCards(pros: m.pros, accent: accent, onOpen: _openPro),
      if (m.action != null && m.actionState != LouActionState.cancelled)
        LouActionButton(
          action: m.action!,
          state: m.actionState,
          accent: accent,
          onTap: () => _onAction(m),
        ),
      if (m.isError && m.retryText != null) LouRetryButton(onTap: () => _c.retry(m)),
      if (isLastLou && m.suggestions.isNotEmpty)
        LouSuggestions(items: m.suggestions, accent: accent, onTap: _c.send),
    ];
    return LouMessageBubble(
      message: m,
      accent: accent,
      footer: footer.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < footer.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  footer[i],
                ],
              ],
            ),
    );
  }
}
