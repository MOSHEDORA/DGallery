import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../services/ai_agent_service.dart';
import '../services/gallery_store.dart';
import 'photo_image.dart';

class AgentSheet extends StatefulWidget {
  final GalleryStore store;
  final ValueChanged<String> onInspectPhoto;
  final ValueChanged<String> onRenamePerson;

  const AgentSheet({
    super.key,
    required this.store,
    required this.onInspectPhoto,
    required this.onRenamePerson,
  });

  static void show(
    BuildContext context, {
    required GalleryStore store,
    required ValueChanged<String> onInspectPhoto,
    required ValueChanged<String> onRenamePerson,
    String? initialPrompt,
  }) {
    if (initialPrompt != null && initialPrompt.trim().isNotEmpty) {
      AiAgentService.execute(store, initialPrompt);
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AgentSheet(
        store: store,
        onInspectPhoto: onInspectPhoto,
        onRenamePerson: onRenamePerson,
      ),
    );
  }

  @override
  State<AgentSheet> createState() => _AgentSheetState();
}

class _AgentSheetState extends State<AgentSheet> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();

  void _send([String? preset]) {
    final text = (preset ?? _ctrl.text).trim();
    if (text.isEmpty) return;
    _ctrl.clear();
    AiAgentService.execute(widget.store, text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _handleChip(AgentActionChip chip) {
    final store = widget.store;
    switch (chip.type) {
      case 'prompt':
        _send(chip.payload as String);
        break;
      case 'tab':
        store.setTab(chip.payload as int);
        Navigator.pop(context);
        break;
      case 'section':
        store.openSection(chip.payload as LibrarySection);
        Navigator.pop(context);
        break;
      case 'filter_person':
        store.applyFilter(ActiveFilter(personId: chip.payload as String));
        Navigator.pop(context);
        break;
      case 'filter_ids':
        store.applyFilter(ActiveFilter(photoIds: List<String>.from(chip.payload as List), label: 'Agent result'));
        Navigator.pop(context);
        break;
      case 'album':
        store.applyFilter(ActiveFilter(albumId: chip.payload as String));
        Navigator.pop(context);
        break;
      case 'inspect':
        Navigator.pop(context);
        widget.onInspectPhoto(chip.payload as String);
        break;
      case 'rename_person':
        widget.onRenamePerson(chip.payload as String);
        break;
    }
  }

  TextSpan _buildRich(String text, TextStyle base) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*');
    var idx = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > idx) spans.add(TextSpan(text: text.substring(idx, m.start)));
      if (m.group(1) != null) {
        spans.add(TextSpan(text: m.group(1), style: base.copyWith(fontWeight: FontWeight.w700)));
      } else if (m.group(2) != null) {
        spans.add(TextSpan(text: m.group(2), style: base.copyWith(fontStyle: FontStyle.italic)));
      }
      idx = m.end;
    }
    if (idx < text.length) spans.add(TextSpan(text: text.substring(idx)));
    return TextSpan(style: base, children: spans);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        return Container(
          height: MediaQuery.of(context).size.height * 0.84,
          margin: EdgeInsets.only(bottom: bottomInset),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Column(
            children: [
              // Handle + header
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.auto_awesome, color: scheme.primary, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('DGallery Agent', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          Text('Answers · Filters · Undoable edits', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: store.canUndo
                          ? () {
                              final label = store.undoLast();
                              if (label != null) {
                                store.addMessage(AgentMessage(
                                  id: 'undo_${DateTime.now().millisecondsSinceEpoch}',
                                  isUser: false,
                                  text: 'Undid: **$label**.',
                                ));
                              }
                            }
                          : null,
                      child: const Text('Undo'),
                    ),
                    IconButton(
                      tooltip: 'Clear chat',
                      onPressed: store.clearChat,
                      icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),

              // Message stream
              Expanded(
                child: ListView.separated(
                  controller: _scroll,
                  padding: const EdgeInsets.all(14),
                  itemCount: store.messages.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final m = store.messages[i];
                    if (m.isUser) {
                      return Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 290),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(18),
                              topRight: Radius.circular(4),
                              bottomLeft: Radius.circular(18),
                              bottomRight: Radius.circular(18),
                            ),
                          ),
                          child: Text(m.text, style: TextStyle(color: scheme.onPrimary, fontSize: 13.5)),
                        ),
                      );
                    }

                    final thumbs = m.previewIds.take(6).map(store.photoById).whereType<GalleryPhoto>().toList();
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 330),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(4),
                            topRight: Radius.circular(18),
                            bottomLeft: Radius.circular(18),
                            bottomRight: Radius.circular(18),
                          ),
                          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.55)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RichText(
                              text: _buildRich(
                                m.text,
                                TextStyle(color: scheme.onSurface, fontSize: 13.2, height: 1.42),
                              ),
                            ),
                            if (m.receipt != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.teal.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle, color: Colors.teal, size: 15),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        m.receipt!,
                                        style: const TextStyle(color: Colors.teal, fontSize: 12, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    if (m.canUndo && store.canUndo)
                                      GestureDetector(
                                        onTap: () {
                                          final l = store.undoLast();
                                          if (l != null) {
                                            store.addMessage(AgentMessage(id: 'u_${DateTime.now().millisecondsSinceEpoch}', isUser: false, text: 'Undid: **$l**.'));
                                          }
                                        },
                                        child: Text('Undo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, decoration: TextDecoration.underline, color: scheme.onSurface)),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            if (thumbs.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 64,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: thumbs.length,
                                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                                  itemBuilder: (_, idx) {
                                    final ph = thumbs[idx];
                                    return GestureDetector(
                                      onTap: () {
                                        Navigator.pop(context);
                                        widget.onInspectPhoto(ph.id);
                                      },
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: SizedBox(
                                          width: 82,
                                          child: DGalleryImage(path: ph.path, isLocalFile: ph.isLocalFile),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                            if (m.actions.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: m.actions
                                    .map((a) => ActionChip(
                                          label: Text(a.label, style: const TextStyle(fontSize: 12)),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => _handleChip(a),
                                        ))
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Suggested prompts horizontal strip
              Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  scrollDirection: Axis.horizontal,
                  itemCount: AiAgentService.suggestedPrompts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final prompt = AiAgentService.suggestedPrompts[i];
                    return ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(prompt, style: const TextStyle(fontSize: 12)),
                      onPressed: () => _send(prompt),
                    );
                  },
                ),
              ),

              // Input bar
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Ask or tell me to do anything…',
                          filled: true,
                          fillColor: scheme.surfaceContainerLow,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: scheme.outlineVariant),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _send,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 46),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Icon(Icons.arrow_upward_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
