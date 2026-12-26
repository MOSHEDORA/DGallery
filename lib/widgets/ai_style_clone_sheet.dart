import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../screens/video_editor_screen.dart';
import '../services/ai_style_clone_service.dart';
import '../services/gallery_store.dart';
import 'photo_image.dart';

class AiStyleCloneSheet extends StatefulWidget {
  final GalleryStore store;
  final bool startInPromptMode;
  final List<GalleryMedia>? fixedRawMedia;
  final ValueChanged<AiEditedProject>? onProjectReady;

  const AiStyleCloneSheet({
    super.key,
    required this.store,
    this.startInPromptMode = false,
    this.fixedRawMedia,
    this.onProjectReady,
  });

  static Future<void> show(
    BuildContext context, {
    required GalleryStore store,
    bool startInPromptMode = false,
    List<GalleryMedia>? fixedRawMedia,
    ValueChanged<AiEditedProject>? onProjectReady,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AiStyleCloneSheet(
        store: store,
        startInPromptMode: startInPromptMode,
        fixedRawMedia: fixedRawMedia,
        onProjectReady: onProjectReady,
      ),
    );
  }

  @override
  State<AiStyleCloneSheet> createState() => _AiStyleCloneSheetState();
}

class _AiStyleCloneSheetState extends State<AiStyleCloneSheet> {
  static const _promptChips = [
    'Fast beat travel reel',
    'Neon glitch night vibe',
    'Golden romantic slow-mo',
    'Vintage 90s VHS diary',
    'Moody B&W cinema film',
    'Happy birthday vlog',
  ];

  late bool _promptMode;
  final _promptCtrl = TextEditingController();

  GalleryMedia? _refGalleryVideo;
  String? _refFilePath;
  String? _refFileName;

  final Set<String> _selectedRawIds = {};
  bool _useRefAudio = true;
  bool _smartOrder = true;
  bool _autoCaptions = true;

  bool _running = false;
  double _progress = 0.0;
  String _stage = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _promptMode = widget.startInPromptMode;
    if (widget.fixedRawMedia != null) {
      for (final m in widget.fixedRawMedia!) {
        _selectedRawIds.add(m.id);
      }
    }
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickRefFromFiles() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.video,
        dialogTitle: 'Select Reference Video to Clone Style',
      );
      if (picked.isEmpty || picked.first.path == null) return;
      setState(() {
        _refGalleryVideo = null;
        _refFilePath = picked.first.path;
        _refFileName = picked.first.name;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Could not pick video: $e');
    }
  }

  void _pickRefFromGallery() {
    final videos = widget.store.activeItems.where((m) => m.isVideo).toList();
    if (videos.isEmpty) {
      setState(() => _error = 'No videos in gallery yet — tap "From Files" instead.');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        expand: false,
        builder: (_, sc) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Choose Reference Video', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: GridView.builder(
                controller: sc,
                padding: const EdgeInsets.all(10),
                itemCount: videos.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemBuilder: (_, i) {
                  final v = videos[i];
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _refGalleryVideo = v;
                        _refFilePath = null;
                        _refFileName = v.title;
                        _selectedRawIds.remove(v.id);
                        _error = null;
                      });
                      Navigator.pop(ctx);
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DGalleryMediaImage(media: v, thumbSize: 220),
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(v.formattedDuration, style: const TextStyle(color: Colors.white, fontSize: 10)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _autoPickBest() {
    final pool = widget.store.activeItems
        .where((m) => m.id != _refGalleryVideo?.id)
        .toList();
    if (pool.isEmpty) return;
    final ordered = AiStyleCloneService.smartOrderClips(pool);
    setState(() {
      _selectedRawIds
        ..clear()
        ..addAll(ordered.take(math.min(6, ordered.length)).map((m) => m.id));
      _error = null;
    });
  }

  Future<void> _runAiEdit() async {
    final rawMedia = widget.fixedRawMedia != null
        ? widget.fixedRawMedia!
        : _selectedRawIds
            .map(widget.store.mediaById)
            .whereType<GalleryMedia>()
            .toList();

    if (rawMedia.isEmpty) {
      setState(() => _error = 'Select at least 1 raw photo or video (or tap Auto-Pick Best 6).');
      return;
    }

    if (!_promptMode && _refGalleryVideo == null && _refFilePath == null) {
      setState(() => _error = 'Pick a reference video first (from Gallery or Files).');
      return;
    }

    setState(() {
      _running = true;
      _progress = 0.05;
      _stage = _promptMode ? 'Planning AI edit style…' : 'Opening reference video…';
      _error = null;
    });

    try {
      ReferenceStyleProfile style;
      if (_promptMode) {
        final prompt = _promptCtrl.text.trim().isEmpty
            ? 'dynamic cinematic travel reel'
            : _promptCtrl.text.trim();
        style = await AiStyleCloneService.planStyleFromPrompt(
          prompt,
          llm: widget.store.llm,
        );
        if (mounted) {
          setState(() {
            _progress = 0.65;
            _stage = 'Cutting, grading & applying transitions…';
          });
        }
      } else {
        String? path = _refFilePath;
        if (path == null && _refGalleryVideo != null) {
          final f = _refGalleryVideo!.assetEntity != null
              ? await _refGalleryVideo!.assetEntity!.file
              : null;
          path = f?.path ?? _refGalleryVideo!.localFilePath;
        }
        if (path == null) {
          throw Exception('Could not access the selected reference video file.');
        }

        style = await AiStyleCloneService.analyzeReferenceVideo(
          path,
          displayName: _refFileName,
          extractAudio: _useRefAudio,
          onProgress: (p, st) {
            if (mounted) {
              setState(() {
                _progress = p * 0.85;
                _stage = st;
              });
            }
          },
        );
      }

      if (mounted) {
        setState(() {
          _progress = 0.92;
          _stage = 'Assembling your AI-edited timeline…';
        });
      }

      final project = await AiStyleCloneService.buildEditedProject(
        rawMedia: rawMedia,
        style: style,
        useRefAudio: _useRefAudio,
        smartOrder: _smartOrder,
        autoCaptions: _autoCaptions,
        llm: widget.store.llm,
      );

      if (!mounted) return;
      Navigator.pop(context);

      if (widget.onProjectReady != null) {
        widget.onProjectReady!(project);
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VideoEditorScreen(
              store: widget.store,
              initialClips: project.clips,
              aspectId: project.style.aspectId,
              filterId: project.style.filterId,
              initialFilterIntensity: project.style.filterIntensity,
              effectId: project.style.effectId,
              initialBrightness: project.style.brightness,
              initialContrast: project.style.contrast,
              initialSaturation: project.style.saturation,
              initialTitle: project.titleOverlay,
              initialCaptions: project.captions,
              initialBlurBackground: project.style.blurBackground,
              initialMotion: project.style.motion,
              initialMusicPath: project.musicPath,
              initialMusicName: project.musicName,
              initialAiSummary: project.style.summary,
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = 'AI edit failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final availableRaw = widget.store.activeItems
        .where((m) => m.id != _refGalleryVideo?.id)
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: widget.fixedRawMedia != null ? 0.66 : 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, sc) {
        if (_running) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Color(0xFF14B8A6)),
                  const SizedBox(height: 18),
                  Text(
                    '${(_progress * 100).round()}%',
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(_stage, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 7,
                      color: const Color(0xFF14B8A6),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(99)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF0F766E), Color(0xFF4F46E5)]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.auto_awesome, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('AI Auto-Editor', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                      Text(
                        widget.store.llm.isLoaded
                            ? 'FFmpeg Style DNA + ${widget.store.llm.activeModelName}'
                            : '100% on-device FFmpeg Style DNA + smart auto-edit',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Mode Switcher
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, icon: Icon(Icons.video_library_outlined, size: 17), label: Text('Clone Ref Video')),
                ButtonSegment(value: true, icon: Icon(Icons.text_fields_rounded, size: 17), label: Text('AI Prompt Edit')),
              ],
              selected: {_promptMode},
              onSelectionChanged: (s) => setState(() {
                _promptMode = s.first;
                _error = null;
              }),
            ),
            const SizedBox(height: 16),

            if (!_promptMode) ...[
              Text('1. Reference Video (Style to Copy)', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              if (_refFileName != null)
                Card(
                  elevation: 0,
                  color: const Color(0xFF14B8A6).withValues(alpha: 0.12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: const Color(0xFF14B8A6).withValues(alpha: 0.55)),
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.movie_filter_rounded, color: Color(0xFF0D9488)),
                    title: Text(_refFileName!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    subtitle: const Text('AI will clone cuts, color, FX, transitions & audio', style: TextStyle(fontSize: 11.5)),
                    trailing: IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() {
                        _refGalleryVideo = null;
                        _refFilePath = null;
                        _refFileName = null;
                      }),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickRefFromGallery,
                        icon: const Icon(Icons.perm_media_outlined, size: 18),
                        label: const Text('From Gallery'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickRefFromFiles,
                        icon: const Icon(Icons.folder_open_outlined, size: 18),
                        label: const Text('From Files'),
                      ),
                    ),
                  ],
                ),
            ] else ...[
              Text('1. Describe the Edit Style', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              TextField(
                controller: _promptCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'e.g. "Fast cyberpunk neon reel with glitch cuts and punchy beat"',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _promptChips
                    .map((p) => ActionChip(
                          label: Text(p, style: const TextStyle(fontSize: 11.5)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _promptCtrl.text = p),
                        ))
                    .toList(),
              ),
            ],
            const SizedBox(height: 14),

            // AI Options
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (!_promptMode)
                  FilterChip(
                    label: const Text('Use Ref Audio', style: TextStyle(fontSize: 11.5)),
                    selected: _useRefAudio,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) => setState(() => _useRefAudio = v),
                  ),
                FilterChip(
                  label: const Text('Smart Hook Order', style: TextStyle(fontSize: 11.5)),
                  selected: _smartOrder,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _smartOrder = v),
                ),
                FilterChip(
                  label: const Text('Auto Title & Captions', style: TextStyle(fontSize: 11.5)),
                  selected: _autoCaptions,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _autoCaptions = v),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (widget.fixedRawMedia == null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('2. Raw Photos & Videos (${_selectedRawIds.length})', style: Theme.of(context).textTheme.labelLarge),
                  TextButton.icon(
                    onPressed: _autoPickBest,
                    icon: const Icon(Icons.auto_fix_high, size: 16),
                    label: const Text('Auto-Pick Best 6', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: math.min(availableRaw.length, 30),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                ),
                itemBuilder: (_, i) {
                  final m = availableRaw[i];
                  final sel = _selectedRawIds.contains(m.id);
                  return GestureDetector(
                    onTap: () => setState(() {
                      if (sel) {
                        _selectedRawIds.remove(m.id);
                      } else {
                        _selectedRawIds.add(m.id);
                      }
                      _error = null;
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
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(m.formattedDuration, style: const TextStyle(color: Colors.white, fontSize: 9.5)),
                              ),
                            ),
                          if (sel)
                            Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF14B8A6).withValues(alpha: 0.34),
                                border: Border.all(color: const Color(0xFF14B8A6), width: 3),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              alignment: Alignment.topRight,
                              padding: const EdgeInsets.all(4),
                              child: const CircleAvatar(
                                radius: 10,
                                backgroundColor: Color(0xFF14B8A6),
                                child: Icon(Icons.check, size: 13, color: Colors.black),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
            ] else ...[
              Text(
                'Applying style to your ${widget.fixedRawMedia!.length} timeline clip(s).',
                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
            ],

            if (_error != null) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(_error!, style: TextStyle(color: scheme.error, fontSize: 12.5)),
              ),
            ],

            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _runAiEdit,
                icon: const Icon(Icons.auto_awesome),
                label: Text(
                  _promptMode ? 'Generate AI Edit' : 'Analyze Ref & Auto-Edit',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
