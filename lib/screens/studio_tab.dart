import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/studio_models.dart';
import '../services/gallery_store.dart';
import '../widgets/ai_style_clone_sheet.dart';
import '../widgets/local_llm_sheet.dart';
import '../widgets/photo_image.dart';
import 'photo_editor_screen.dart';
import 'video_editor_screen.dart';

class StudioTab extends StatefulWidget {
  final GalleryStore store;
  const StudioTab({super.key, required this.store});

  @override
  State<StudioTab> createState() => _StudioTabState();
}

class _StudioTabState extends State<StudioTab> {
  String _selectedCat = 'All';
  static const _cats = ['All', 'Reels', 'Travel', 'Memories', 'Fast Cuts', 'Aesthetic'];

  void _pickAndLaunchPhotoEditor() {
    final photos = widget.store.activeItems.where((m) => !m.isVideo).toList();
    if (photos.isEmpty) {
      _snack('No photos available yet.');
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, sc) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Choose a Photo to Edit', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: GridView.builder(
                controller: sc,
                padding: const EdgeInsets.all(10),
                itemCount: photos.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 6, mainAxisSpacing: 6),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => PhotoEditorScreen(media: photos[i], store: widget.store)));
                  },
                  child: ClipRRect(borderRadius: BorderRadius.circular(10), child: DGalleryMediaImage(media: photos[i], thumbSize: 220)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _pickAndLaunchVideoEditor({StudioTemplate? template}) {
    final media = widget.store.activeItems;
    if (media.isEmpty) {
      _snack('No photos or videos found on your device.');
      return;
    }

    final chosen = <String>{};
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => DraggableScrollableSheet(
          initialChildSize: 0.8,
          maxChildSize: 0.94,
          expand: false,
          builder: (_, sc) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(template == null ? 'Select Clips for Video' : 'Template: ${template.title}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          Text(template != null ? 'Pick ${template.minClips}+ photos or videos' : 'Mix photos and videos freely', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final auto = media.take(math.min(media.length, 4)).map((m) => m.id).toList();
                        Navigator.pop(ctx);
                        _launchWithIds(auto, template: template);
                      },
                      child: const Text('Auto-Fill'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  controller: sc,
                  padding: const EdgeInsets.all(10),
                  itemCount: media.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 6, mainAxisSpacing: 6),
                  itemBuilder: (_, i) {
                    final m = media[i];
                    final sel = chosen.contains(m.id);
                    return GestureDetector(
                      onTap: () => setS(() {
                        if (sel) {
                          chosen.remove(m.id);
                        } else {
                          chosen.add(m.id);
                        }
                      }),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            DGalleryMediaImage(media: m, thumbSize: 220),
                            if (m.isVideo)
                              Positioned(
                                right: 4,
                                bottom: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(6)),
                                  child: Text(m.formattedDuration, style: const TextStyle(color: Colors.white, fontSize: 10)),
                                ),
                              ),
                            if (sel)
                              Container(
                                decoration: BoxDecoration(color: const Color(0xFF14B8A6).withValues(alpha: 0.35), border: Border.all(color: const Color(0xFF14B8A6), width: 3), borderRadius: BorderRadius.circular(10)),
                                alignment: Alignment.topRight,
                                padding: const EdgeInsets.all(5),
                                child: const CircleAvatar(radius: 10, backgroundColor: Color(0xFF14B8A6), child: Icon(Icons.check, size: 13, color: Colors.black)),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: chosen.isEmpty
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              _launchWithIds(chosen.toList(), template: template);
                            },
                      child: Text('Open Editor (${chosen.length})'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _launchWithIds(List<String> ids, {StudioTemplate? template}) {
    final clips = <TimelineClip>[];
    for (var i = 0; i < ids.length; i++) {
      final m = widget.store.mediaById(ids[i]);
      if (m == null) continue;
      final dur = m.isVideo ? math.max(1.0, m.durationSeconds.toDouble()) : (template?.clipDurationSec ?? 2.5);
      clips.add(TimelineClip(
        id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
        media: m,
        startSec: 0,
        endSec: template != null && m.isVideo ? math.min(dur, template.clipDurationSec * 1.6) : dur,
        sourceDurationSec: dur,
        transitionId: i == 0 ? 'cut' : (template?.transitionId ?? 'fade'),
        motion: m.isVideo ? ClipMotion.none : (template?.motion ?? ClipMotion.zoomIn),
      ));
    }
    if (clips.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoEditorScreen(
          store: widget.store,
          initialClips: clips,
          aspectId: template?.aspectId ?? '9_16',
          filterId: template?.filterId ?? 'none',
          effectId: template?.effectId ?? 'none',
          initialTitle: template?.defaultText,
          initialBlurBackground: template?.blurBackground ?? true,
          initialMotion: template?.motion ?? ClipMotion.zoomIn,
        ),
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final filteredTemplates = _selectedCat == 'All'
        ? StudioTemplate.templates
        : StudioTemplate.templates.where((t) => t.category == _selectedCat).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
      children: [
        // Hero AI Style Clone & Prompt Auto-Edit Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0F766E), Color(0xFF3730A3)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('AI Style Clone', style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800)),
                        Text('Give a reference video + raw clips → AI edits like it', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF0F172A),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => AiStyleCloneSheet.show(context, store: widget.store),
                      icon: const Icon(Icons.video_library_outlined, size: 17),
                      label: const Text('Clone Video', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => AiStyleCloneSheet.show(
                        context,
                        store: widget.store,
                        startInPromptMode: true,
                      ),
                      icon: const Icon(Icons.text_fields_rounded, size: 17),
                      label: const Text('Prompt Edit', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Hero Create Row
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _pickAndLaunchVideoEditor(),
                child: Container(
                  height: 112,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF0F766E), Color(0xFF14B8A6)]),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(Icons.video_call_rounded, color: Colors.white, size: 30),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('New Video', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                          Text('Cut · Transitions · FX', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: _pickAndLaunchPhotoEditor,
                child: Container(
                  height: 112,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(Icons.auto_fix_high, color: scheme.primary, size: 28),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Edit Photo', style: TextStyle(color: scheme.onSurface, fontSize: 15, fontWeight: FontWeight.w800)),
                          Text('Filters · Text · Draw', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Quick Auto-Reel Card
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))),
          child: ListTile(
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.movie_filter_outlined, color: scheme.primary),
            ),
            title: const Text('Instant Auto-Reel', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: const Text('Auto-builds a reel from your latest 4 photos & videos'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 15),
            onTap: () {
              final recent = widget.store.activeItems.take(4).map((m) => m.id).toList();
              if (recent.isEmpty) {
                _snack('No device media available.');
                return;
              }
              _launchWithIds(recent, template: StudioTemplate.templates.first);
            },
          ),
        ),
        const SizedBox(height: 10),

        // Free Offline Local AI Models Card
        AnimatedBuilder(
          animation: widget.store.llm,
          builder: (context, _) {
            final llm = widget.store.llm;
            final ready = llm.isLoaded && llm.activeModelName != null;
            return Card(
              elevation: 0,
              color: ready ? const Color(0xFF14B8A6).withValues(alpha: 0.12) : scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: ready ? const Color(0xFF14B8A6).withValues(alpha: 0.55) : scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: ListTile(
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: (ready ? const Color(0xFF14B8A6) : scheme.primary).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.memory_rounded, color: ready ? const Color(0xFF0D9488) : scheme.primary),
                ),
                title: const Text('Free Offline Local LLMs', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                subtitle: Text(
                  ready
                      ? 'Active: ${llm.activeModelName} · Zero API key'
                      : 'Download SmolLM2 / Qwen2.5 / Llama 3.2 (HuggingFace GGUF)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 15),
                onTap: () => LocalLlmSheet.show(context, widget.store.llm),
              ),
            );
          },
        ),
        const SizedBox(height: 20),

        // Templates Section
        Text('Templates', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _cats.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, i) => ChoiceChip(
              label: Text(_cats[i], style: const TextStyle(fontSize: 12)),
              selected: _selectedCat == _cats[i],
              onSelected: (_) => setState(() => _selectedCat = _cats[i]),
            ),
          ),
        ),
        const SizedBox(height: 12),

        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: filteredTemplates.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 0.86),
          itemBuilder: (_, i) {
            final t = filteredTemplates[i];
            final aspect = StudioAspect.byId(t.aspectId);
            return GestureDetector(
              onTap: () => _pickAndLaunchVideoEditor(template: t),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [t.colorA, t.colorB]),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(99)),
                          child: Text(aspect.label, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600)),
                        ),
                        const Icon(Icons.play_circle_outline, color: Colors.white, size: 20),
                      ],
                    ),
                    const Spacer(),
                    Text(t.title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(t.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(10)),
                      alignment: Alignment.center,
                      child: const Text('Use Template', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
