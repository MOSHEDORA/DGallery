import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/studio_models.dart';
import '../services/ai_style_clone_service.dart';
import '../services/gallery_store.dart';
import '../services/media_export_service.dart';
import '../widgets/ai_style_clone_sheet.dart';
import '../widgets/photo_image.dart';

class _VideoEditorSnapshot {
  final List<TimelineClip> clips;
  final String aspectId;
  final String filterId;
  final double filterIntensity;
  final String effectId;
  final bool blurBackground;
  final double brightness;
  final double contrast;
  final double saturation;
  final String? titleOverlay;
  final List<TimedCaption> captions;
  final String? musicPath;
  final String? musicName;
  final double musicVolume;
  final double originalVolume;
  final bool fadeAudio;

  _VideoEditorSnapshot({
    required this.clips,
    required this.aspectId,
    required this.filterId,
    required this.filterIntensity,
    required this.effectId,
    required this.blurBackground,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.titleOverlay,
    required this.captions,
    required this.musicPath,
    required this.musicName,
    required this.musicVolume,
    required this.originalVolume,
    required this.fadeAudio,
  });
}

class VideoEditorScreen extends StatefulWidget {
  final GalleryStore store;
  final List<TimelineClip> initialClips;
  final String aspectId;
  final String filterId;
  final double initialFilterIntensity;
  final String effectId;
  final double initialBrightness;
  final double initialContrast;
  final double initialSaturation;
  final String? initialTitle;
  final List<TimedCaption>? initialCaptions;
  final bool initialBlurBackground;
  final ClipMotion initialMotion;
  final String? initialMusicPath;
  final String? initialMusicName;
  final String? initialAiSummary;

  const VideoEditorScreen({
    super.key,
    required this.store,
    required this.initialClips,
    this.aspectId = '9_16',
    this.filterId = 'none',
    this.initialFilterIntensity = 1.0,
    this.effectId = 'none',
    this.initialBrightness = 0.0,
    this.initialContrast = 1.0,
    this.initialSaturation = 1.0,
    this.initialTitle,
    this.initialCaptions,
    this.initialBlurBackground = true,
    this.initialMotion = ClipMotion.none,
    this.initialMusicPath,
    this.initialMusicName,
    this.initialAiSummary,
  });

  @override
  State<VideoEditorScreen> createState() => _VideoEditorScreenState();
}

class _VideoEditorScreenState extends State<VideoEditorScreen> {
  static const _accent = Color(0xFF14B8A6);
  static const _speedOptions = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0, 4.0];
  static const _captionColors = [
    Colors.white,
    Color(0xFFFDE047),
    Color(0xFF2DD4BF),
    Color(0xFFFB7185),
    Color(0xFF93C5FD),
    Color(0xFFC4B5FD),
  ];

  late List<TimelineClip> _clips;
  late String _aspectId;
  late String _filterId;
  double _filterIntensity = 1.0;
  late String _effectId;
  late bool _blurBackground;
  double _brightness = 0.0; // -0.4 .. 0.4
  double _contrast = 1.0; // 0.5 .. 1.8
  double _saturation = 1.0; // 0.0 .. 2.0
  String? _titleOverlay;
  String? _aiSummary;
  List<TimedCaption> _captions = [];

  String? _musicPath;
  String? _musicName;
  double _musicVolume = 0.65;
  double _originalVolume = 1.0;
  bool _fadeAudio = true;

  ExportQuality _exportQuality = ExportQuality.hd720;

  final List<_VideoEditorSnapshot> _undoStack = [];
  final List<_VideoEditorSnapshot> _redoStack = [];

  int _activeIndex = 0;
  String _tool = 'edit';
  bool _isPlaying = false;
  double _currentPlaySec = 0.0;
  Timer? _photoTimer;
  VideoPlayerController? _videoCtrl;
  String? _loadedClipId;

  bool _aiBusy = false;
  bool _exporting = false;
  double _exportProgress = 0.0;
  String _exportStage = '';

  @override
  void initState() {
    super.initState();
    _clips = widget.initialClips.map((c) {
      final cloned = c.clone();
      if (!cloned.media.isVideo && cloned.motion == ClipMotion.none && widget.initialMotion != ClipMotion.none) {
        cloned.motion = widget.initialMotion;
      }
      return cloned;
    }).toList();
    _aspectId = widget.aspectId;
    _filterId = widget.filterId;
    _filterIntensity = widget.initialFilterIntensity.clamp(0.0, 1.0);
    _effectId = widget.effectId;
    _brightness = widget.initialBrightness.clamp(-0.4, 0.4);
    _contrast = widget.initialContrast.clamp(0.5, 1.8);
    _saturation = widget.initialSaturation.clamp(0.0, 2.0);
    _blurBackground = widget.initialBlurBackground;
    _titleOverlay = widget.initialTitle;
    _musicPath = widget.initialMusicPath;
    _musicName = widget.initialMusicName;
    _aiSummary = widget.initialAiSummary;
    if (widget.initialCaptions != null) {
      _captions = widget.initialCaptions!
          .map((c) => TimedCaption(id: c.id, text: c.text, startSec: c.startSec, endSec: c.endSec, color: c.color))
          .toList();
    }
    if (_aiSummary != null) _tool = 'ai';
    if (_clips.isNotEmpty) _loadActiveClip(autoPlay: false);
  }

  @override
  void dispose() {
    _photoTimer?.cancel();
    _videoCtrl?.dispose();
    super.dispose();
  }

  _VideoEditorSnapshot _captureSnapshot() => _VideoEditorSnapshot(
        clips: _clips.map((c) => c.clone()).toList(),
        aspectId: _aspectId,
        filterId: _filterId,
        filterIntensity: _filterIntensity,
        effectId: _effectId,
        blurBackground: _blurBackground,
        brightness: _brightness,
        contrast: _contrast,
        saturation: _saturation,
        titleOverlay: _titleOverlay,
        captions: _captions
            .map((c) => TimedCaption(
                  id: c.id,
                  text: c.text,
                  startSec: c.startSec,
                  endSec: c.endSec,
                  color: c.color,
                ))
            .toList(),
        musicPath: _musicPath,
        musicName: _musicName,
        musicVolume: _musicVolume,
        originalVolume: _originalVolume,
        fadeAudio: _fadeAudio,
      );

  void _pushUndo() {
    _undoStack.add(_captureSnapshot());
    if (_undoStack.length > 25) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _restoreSnapshot(_VideoEditorSnapshot s) {
    setState(() {
      _clips = s.clips.map((c) => c.clone()).toList();
      _aspectId = s.aspectId;
      _filterId = s.filterId;
      _filterIntensity = s.filterIntensity;
      _effectId = s.effectId;
      _blurBackground = s.blurBackground;
      _brightness = s.brightness;
      _contrast = s.contrast;
      _saturation = s.saturation;
      _titleOverlay = s.titleOverlay;
      _captions = s.captions
          .map((c) => TimedCaption(
                id: c.id,
                text: c.text,
                startSec: c.startSec,
                endSec: c.endSec,
                color: c.color,
              ))
          .toList();
      _musicPath = s.musicPath;
      _musicName = s.musicName;
      _musicVolume = s.musicVolume;
      _originalVolume = s.originalVolume;
      _fadeAudio = s.fadeAudio;
      _activeIndex = _clips.isEmpty ? 0 : _activeIndex.clamp(0, _clips.length - 1);
    });
    _loadActiveClip(autoPlay: false);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_captureSnapshot());
    _restoreSnapshot(_undoStack.removeLast());
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_captureSnapshot());
    _restoreSnapshot(_redoStack.removeLast());
  }

  TimelineClip? get _activeClip =>
      _clips.isEmpty ? null : _clips[_activeIndex.clamp(0, _clips.length - 1)];

  double get _totalDuration => _clips.fold<double>(0.0, (a, c) => a + c.outputDuration);

  double get _globalPlaySec {
    var acc = 0.0;
    for (var i = 0; i < _activeIndex && i < _clips.length; i++) {
      acc += _clips[i].outputDuration;
    }
    return acc + _currentPlaySec;
  }

  TimedCaption? get _activeCaptionAtPlayhead {
    final t = _globalPlaySec;
    for (final cap in _captions) {
      if (t >= cap.startSec && t <= cap.endSec) return cap;
    }
    return null;
  }

  Future<void> _loadActiveClip({required bool autoPlay}) async {
    _photoTimer?.cancel();
    final clip = _activeClip;
    if (clip == null) return;

    if (_loadedClipId == clip.id && _videoCtrl != null && clip.media.isVideo) {
      await _videoCtrl!.setPlaybackSpeed(clip.speed.clamp(0.25, 4.0));
      await _videoCtrl!.setVolume(clip.muted ? 0 : _originalVolume.clamp(0.0, 1.0));
      if (autoPlay) await _videoCtrl!.play();
      return;
    }

    await _videoCtrl?.dispose();
    _videoCtrl = null;
    _loadedClipId = clip.id;
    _currentPlaySec = 0.0;

    if (clip.media.isVideo) {
      try {
        final file = clip.media.assetEntity != null ? await clip.media.assetEntity!.file : null;
        if (file == null) return;
        final ctrl = VideoPlayerController.file(file);
        await ctrl.initialize();
        final realDur = ctrl.value.duration.inMilliseconds / 1000.0;
        if (realDur > 0.3 && (clip.sourceDurationSec - realDur).abs() > 0.5) {
          clip.sourceDurationSec = realDur;
          if (clip.endSec > realDur || clip.endSec <= clip.startSec) clip.endSec = realDur;
        }
        await ctrl.seekTo(Duration(milliseconds: (clip.startSec * 1000).round()));
        await ctrl.setPlaybackSpeed(clip.speed.clamp(0.25, 4.0));
        await ctrl.setVolume(clip.muted ? 0 : _originalVolume.clamp(0.0, 1.0));
        ctrl.addListener(_onVideoTick);
        if (mounted) {
          setState(() => _videoCtrl = ctrl);
          if (autoPlay) await ctrl.play();
        }
      } catch (_) {}
    } else {
      if (mounted) setState(() {});
      if (autoPlay) _startPhotoTick();
    }
  }

  void _onVideoTick() {
    final c = _videoCtrl;
    final clip = _activeClip;
    if (c == null || clip == null || !mounted) return;
    final posSec = c.value.position.inMilliseconds / 1000.0;
    setState(() {
      _currentPlaySec = (posSec - clip.startSec).clamp(0.0, clip.trimmedDuration) / clip.speed;
    });
    if (_isPlaying && (posSec >= clip.endSec - 0.05 || c.value.isCompleted)) {
      _advanceClip();
    }
  }

  void _startPhotoTick() {
    _photoTimer?.cancel();
    _photoTimer = Timer.periodic(const Duration(milliseconds: 60), (t) {
      final clip = _activeClip;
      if (!_isPlaying || clip == null || !mounted) {
        t.cancel();
        return;
      }
      setState(() => _currentPlaySec += 0.06);
      if (_currentPlaySec >= clip.outputDuration) {
        t.cancel();
        _advanceClip();
      }
    });
  }

  void _advanceClip() {
    if (_activeIndex < _clips.length - 1) {
      setState(() => _activeIndex++);
      _loadActiveClip(autoPlay: true);
    } else {
      setState(() {
        _isPlaying = false;
        _activeIndex = 0;
        _currentPlaySec = 0.0;
      });
      _loadActiveClip(autoPlay: false);
    }
  }

  Future<void> _togglePlay() async {
    if (_clips.isEmpty) return;
    if (_isPlaying) {
      _photoTimer?.cancel();
      await _videoCtrl?.pause();
      setState(() => _isPlaying = false);
    } else {
      setState(() => _isPlaying = true);
      final clip = _activeClip!;
      if (clip.media.isVideo && _videoCtrl != null) {
        await _videoCtrl!.play();
      } else {
        _startPhotoTick();
      }
    }
  }

  void _splitActiveClip() {
    final clip = _activeClip;
    if (clip == null) return;
    final splitOffset = clip.media.isVideo && _currentPlaySec > 0.3 && _currentPlaySec < clip.outputDuration - 0.3
        ? clip.startSec + (_currentPlaySec * clip.speed)
        : (clip.startSec + clip.endSec) / 2;
    if (splitOffset - clip.startSec < 0.3 || clip.endSec - splitOffset < 0.3) {
      _snack('Clip is too short to split.');
      return;
    }
    _pushUndo();
    final second = clip.clone()
      ..startSec = splitOffset
      ..endSec = clip.endSec
      ..transitionId = 'cut';
    setState(() {
      clip.endSec = splitOffset;
      _clips.insert(_activeIndex + 1, second);
      _activeIndex++;
    });
    _loadActiveClip(autoPlay: false);
    _snack('Split clip into 2 segments');
  }

  void _duplicateActiveClip() {
    final clip = _activeClip;
    if (clip == null) return;
    _pushUndo();
    setState(() {
      _clips.insert(_activeIndex + 1, clip.clone());
      _activeIndex++;
    });
    _loadActiveClip(autoPlay: false);
  }

  void _freezeActiveClip() {
    final clip = _activeClip;
    if (clip == null) return;
    _pushUndo();
    final frozen = TimelineClip(
      id: 'freeze_${DateTime.now().microsecondsSinceEpoch}',
      media: clip.media,
      startSec: 0,
      endSec: 1.5,
      sourceDurationSec: 1.5,
      transitionId: 'fade',
      motion: ClipMotion.zoomIn,
    );
    setState(() {
      _clips.insert(_activeIndex + 1, frozen);
      _activeIndex++;
    });
    _loadActiveClip(autoPlay: false);
    _snack('Inserted 1.5s freeze clip');
  }

  void _moveActiveClip(int delta) {
    final target = _activeIndex + delta;
    if (target < 0 || target >= _clips.length) return;
    _pushUndo();
    setState(() {
      final item = _clips.removeAt(_activeIndex);
      _clips.insert(target, item);
      _activeIndex = target;
    });
    _loadActiveClip(autoPlay: false);
  }

  void _deleteActiveClip() {
    if (_clips.length <= 1) {
      _snack('Keep at least 1 clip in the timeline.');
      return;
    }
    _pushUndo();
    setState(() {
      _clips.removeAt(_activeIndex);
      _activeIndex = _activeIndex.clamp(0, _clips.length - 1);
    });
    _loadActiveClip(autoPlay: false);
  }

  void _addClipsFromLibrary() {
    final available = widget.store.activeItems;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14161C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, sc) => Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('Add Clip from Gallery', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: GridView.builder(
                controller: sc,
                padding: const EdgeInsets.all(10),
                itemCount: available.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 6, mainAxisSpacing: 6),
                itemBuilder: (_, i) {
                  final m = available[i];
                  return GestureDetector(
                    onTap: () {
                      _pushUndo();
                      final dur = m.isVideo ? math.max(1.0, m.durationSeconds.toDouble()) : 2.5;
                      setState(() {
                        _clips.add(TimelineClip(
                          id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
                          media: m,
                          startSec: 0,
                          endSec: dur,
                          sourceDurationSec: dur,
                          transitionId: 'fade',
                          motion: m.isVideo ? ClipMotion.none : ClipMotion.zoomIn,
                        ));
                      });
                      Navigator.pop(ctx);
                      _snack('Added "${m.title}"');
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          DGalleryMediaImage(media: m, thumbSize: 200),
                          if (m.isVideo)
                            Positioned(
                              right: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(6)),
                                child: Text(m.formattedDuration, style: const TextStyle(color: Colors.white, fontSize: 10)),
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

  Future<void> _pickMusicTrack() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.audio,
        dialogTitle: 'Select Background Music (MP3 / M4A / WAV)',
      );
      if (picked.isEmpty || picked.first.path == null) return;
      _pushUndo();
      setState(() {
        _musicPath = picked.first.path;
        _musicName = picked.first.name;
      });
      _snack('Added music: ${picked.first.name}');
    } catch (e) {
      _snack('Could not pick audio file: $e');
    }
  }

  Future<void> _generateAiTitle() async {
    if (_aiBusy) return;
    setState(() => _aiBusy = true);
    final names = _clips.take(3).map((c) => c.media.title).join(', ');
    final city = _clips.firstOrNull?.media.place.city;
    final hint = city != null && city.isNotEmpty ? '$names in $city' : names;
    final suggested = await widget.store.llm.suggestCreativeTitle(
      hint: hint.isEmpty ? 'highlight reel' : hint,
      isVideo: true,
    );
    if (!mounted) return;
    _pushUndo();
    setState(() {
      _titleOverlay = suggested;
      _aiBusy = false;
    });
    _snack(widget.store.llm.isLoaded
        ? 'AI title generated locally by ${widget.store.llm.activeModelName}!'
        : 'Applied smart title (download a free LLM in Studio/Agent for custom AI titles).');
  }

  void _applyTemplate(StudioTemplate tpl) {
    _pushUndo();
    setState(() {
      _aspectId = tpl.aspectId;
      _filterId = tpl.filterId;
      _filterIntensity = 1.0;
      _effectId = tpl.effectId;
      _blurBackground = tpl.blurBackground;
      if (tpl.defaultText != null) _titleOverlay = tpl.defaultText;
      for (var i = 0; i < _clips.length; i++) {
        final c = _clips[i];
        c.transitionId = i == 0 ? 'cut' : tpl.transitionId;
        if (!c.media.isVideo) {
          c.startSec = 0;
          c.endSec = tpl.clipDurationSec;
          c.sourceDurationSec = tpl.clipDurationSec;
          c.motion = tpl.motion;
        }
      }
    });
    _snack('Applied "${tpl.title}" template');
  }

  void _editTitleOverlay() {
    final ctrl = TextEditingController(text: _titleOverlay ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Video Title Overlay'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. SUMMER 2026', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _pushUndo();
              setState(() => _titleOverlay = null);
              Navigator.pop(ctx);
            },
            child: const Text('Remove'),
          ),
          FilledButton(
            onPressed: () {
              _pushUndo();
              setState(() => _titleOverlay = ctrl.text.trim().isEmpty ? null : ctrl.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _openCaptionDialog({TimedCaption? existing}) {
    final total = math.max(1.0, _totalDuration);
    final textCtrl = TextEditingController(text: existing?.text ?? '');
    var start = existing?.startSec ?? _globalPlaySec.clamp(0.0, math.max(0.0, total - 0.5));
    var end = existing?.endSec ?? math.min(total, start + 2.5);
    var color = existing?.color ?? Colors.white;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'Add Timed Caption' : 'Edit Caption'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: textCtrl,
                  autofocus: true,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Subtitle text shown on video…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Timing: ${start.toStringAsFixed(1)}s – ${end.toStringAsFixed(1)}s (of ${total.toStringAsFixed(1)}s)', style: const TextStyle(fontSize: 12)),
                RangeSlider(
                  values: RangeValues(start.clamp(0.0, total), end.clamp(start, total)),
                  min: 0.0,
                  max: total,
                  activeColor: _accent,
                  onChanged: (rv) => setS(() {
                    start = rv.start;
                    end = math.max(rv.start + 0.3, rv.end).clamp(0.3, total);
                  }),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: _captionColors
                      .map((c) => GestureDetector(
                            onTap: () => setS(() => color = c),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(color: color == c ? _accent : Colors.grey, width: color == c ? 3 : 1),
                              ),
                            ),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  _pushUndo();
                  setState(() => _captions.removeWhere((c) => c.id == existing.id));
                  Navigator.pop(ctx);
                },
                child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final t = textCtrl.text.trim();
                if (t.isEmpty) return;
                _pushUndo();
                setState(() {
                  if (existing == null) {
                    _captions.add(TimedCaption(
                      id: 'cap_${DateTime.now().microsecondsSinceEpoch}',
                      text: t,
                      startSec: start,
                      endSec: end,
                      color: color,
                    ));
                  } else {
                    existing.text = t;
                    existing.startSec = start;
                    existing.endSec = end;
                    existing.color = color;
                  }
                  _captions.sort((a, b) => a.startSec.compareTo(b.startSec));
                });
                Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addAiCaption() async {
    if (_aiBusy) return;
    setState(() => _aiBusy = true);
    final clip = _activeClip;
    final hint = clip != null
        ? '${clip.media.title} ${clip.media.place.city ?? ''}'.trim()
        : 'short video moment';
    final suggestion = await widget.store.llm.suggestCreativeTitle(hint: hint, isVideo: true);
    if (!mounted) return;
    final total = math.max(1.0, _totalDuration);
    final start = _globalPlaySec.clamp(0.0, math.max(0.0, total - 0.5)).toDouble();
    final end = math.min(total, start + 2.5);
    _pushUndo();
    setState(() {
      _captions.add(TimedCaption(
        id: 'cap_${DateTime.now().microsecondsSinceEpoch}',
        text: suggestion,
        startSec: start,
        endSec: end,
      ));
      _captions.sort((a, b) => a.startSec.compareTo(b.startSec));
      _aiBusy = false;
    });
    _snack('Added caption "$suggestion" (${start.toStringAsFixed(1)}s–${end.toStringAsFixed(1)}s)');
  }

  void _showExportSheet() {
    final aspect = StudioAspect.byId(_aspectId);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF171A21),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final (w, h) = aspect.dimensionsFor(_exportQuality);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Export Video MP4', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(
                    '${_clips.length} clip${_clips.length == 1 ? '' : 's'} · ${_fmtSec(_totalDuration)} · ${_blurBackground ? 'Blurred BG' : 'Black Fill'}'
                    '${_captions.isNotEmpty ? ' · ${_captions.length} caption(s)' : ''}'
                    '${_musicPath != null ? ' · Music mixed' : ''}',
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  const Text('Resolution', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ExportQuality.values.map((q) {
                      final sel = _exportQuality == q;
                      return ChoiceChip(
                        label: Text(q.label),
                        selected: sel,
                        onSelected: (_) {
                          setS(() => _exportQuality = q);
                          setState(() => _exportQuality = q);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Text('Output: $w×$h · 30 fps H.264/AAC MP4', style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(vertical: 13)),
                      onPressed: () {
                        Navigator.pop(ctx);
                        _exportVideo();
                      },
                      icon: const Icon(Icons.file_upload_outlined),
                      label: Text('Export $w×$h MP4', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportVideo() async {
    _photoTimer?.cancel();
    await _videoCtrl?.pause();
    setState(() {
      _isPlaying = false;
      _exporting = true;
      _exportProgress = 0.02;
      _exportStage = 'Preparing timeline…';
    });

    final res = await MediaExportService.exportVideoProject(
      clips: _clips,
      aspect: StudioAspect.byId(_aspectId),
      quality: _exportQuality,
      blurBackground: _blurBackground,
      filter: StudioFilterPreset.byId(_filterId),
      effect: StudioEffect.byId(_effectId),
      brightness: _brightness,
      contrast: _contrast,
      saturation: _saturation,
      titleOverlay: _titleOverlay,
      captions: _captions,
      musicPath: _musicPath,
      musicVolume: _musicVolume,
      originalVolume: _originalVolume,
      fadeAudio: _fadeAudio,
      onProgress: (p, stage) {
        if (mounted) setState(() { _exportProgress = p; _exportStage = stage; });
      },
    );

    if (!mounted) return;
    setState(() => _exporting = false);

    if (res.ok) {
      widget.store.scanDeviceMedia(requestPermission: false, runAnalysis: false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Exported video MP4 straight to your gallery!'), behavior: SnackBarBehavior.floating),
      );
      Navigator.pop(context);
    } else {
      _snack(res.error ?? 'Export failed');
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  String _fmtSec(double s) {
    final sec = s.round().clamp(0, 99999);
    return '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';
  }

  String _motionLabel(ClipMotion m) => switch (m) {
        ClipMotion.none => 'None',
        ClipMotion.zoomIn => 'Zoom In',
        ClipMotion.zoomOut => 'Zoom Out',
        ClipMotion.panLeft => 'Pan Left',
        ClipMotion.panRight => 'Pan Right',
      };

  List<double> _combinedMatrix(StudioFilterPreset filter) {
    final base = filter.blendedMatrix(_filterIntensity);
    final b = _brightness * 255.0;
    final c = _contrast;
    final s = _saturation;
    final t = (1.0 - c) * 128.0 + b;

    // Apply saturation + contrast + brightness on top of the blended filter matrix
    final invS = 1.0 - s;
    final rw = 0.299 * invS;
    final gw = 0.587 * invS;
    final bw = 0.114 * invS;

    final adj = <double>[
      (rw + s) * c, gw * c, bw * c, 0, t,
      rw * c, (gw + s) * c, bw * c, 0, t,
      rw * c, gw * c, (bw + s) * c, 0, t,
      0, 0, 0, 1, 0,
    ];

    // Multiply adj * base (4x5 color matrices)
    final out = List<double>.filled(20, 0);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 5; col++) {
        double sum = 0;
        for (var k = 0; k < 4; k++) {
          sum += adj[row * 5 + k] * base[k * 5 + col];
        }
        if (col == 4) sum += adj[row * 5 + 4];
        out[row * 5 + col] = sum;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final clip = _activeClip;
    final aspect = StudioAspect.byId(_aspectId);
    final filter = StudioFilterPreset.byId(_filterId);
    final effect = StudioEffect.byId(_effectId);
    final ratio = aspect.ratio ?? (clip?.media.aspectRatio ?? 9 / 16);
    final activeCaption = _activeCaptionAtPlayhead;

    return Scaffold(
      backgroundColor: const Color(0xFF0D0E12),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14161C),
        foregroundColor: Colors.white,
        title: Text('${aspect.label} · ${_fmtSec(_totalDuration)}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        actions: [
          IconButton(
            tooltip: 'Undo',
            onPressed: _undoStack.isNotEmpty ? _undo : null,
            icon: const Icon(Icons.undo, size: 20),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: _redoStack.isNotEmpty ? _redo : null,
            icon: const Icon(Icons.redo, size: 20),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.icon(
              onPressed: _exporting ? null : _showExportSheet,
              style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.black, visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.file_upload_outlined, size: 17),
              label: const Text('Export', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (_aiSummary != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                  color: const Color(0xFF0F766E).withValues(alpha: 0.25),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: _accent, size: 15),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _aiSummary!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        icon: const Icon(Icons.close, color: Colors.white70, size: 15),
                        onPressed: () => setState(() => _aiSummary = null),
                      ),
                    ],
                  ),
                ),
              // Preview Stage
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: AspectRatio(
                      aspectRatio: ratio.clamp(0.48, 1.9),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: GestureDetector(
                          onTap: _togglePlay,
                          child: Container(
                            color: Colors.black,
                            child: clip == null
                                ? const Center(child: Text('No clips', style: TextStyle(color: Colors.white54)))
                                : Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (_blurBackground)
                                        IgnorePointer(
                                          child: ImageFiltered(
                                            imageFilter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                                            child: ColorFiltered(
                                              colorFilter: ColorFilter.matrix(_combinedMatrix(filter)),
                                              child: DGalleryMediaImage(media: clip.media, thumbSize: 280, fit: BoxFit.cover),
                                            ),
                                          ),
                                        ),
                                      AnimatedSwitcher(
                                        duration: Duration(milliseconds: clip.transitionId == 'cut' ? 60 : (clip.transitionDurationSec * 1000).round().clamp(150, 900)),
                                        child: Transform(
                                          key: ValueKey('${clip.id}_${clip.rotateQuarter}_${clip.flipH}'),
                                          alignment: Alignment.center,
                                          transform: Matrix4.identity()
                                            ..scaleByDouble(clip.flipH || effect.id == 'mirror' ? -1.0 : 1.0, 1.0, 1.0, 1.0)
                                            ..rotateZ(clip.rotateQuarter * math.pi / 2),
                                          child: _buildFilteredPreview(clip, filter, effect),
                                        ),
                                      ),
                                      if (effect.id == 'vignette' || effect.id == 'vhs')
                                        IgnorePointer(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              gradient: RadialGradient(radius: 0.9, colors: [Colors.transparent, Colors.black.withValues(alpha: 0.65)]),
                                            ),
                                          ),
                                        ),
                                      if (effect.id == 'cinema_bars')
                                        IgnorePointer(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Container(height: 28, color: Colors.black),
                                              Container(height: 28, color: Colors.black),
                                            ],
                                          ),
                                        ),
                                      if (effect.id == 'glitch')
                                        Positioned(
                                          top: 10,
                                          right: 10,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: Colors.pinkAccent.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(6)),
                                            child: const Text('RGB GLITCH', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                                          ),
                                        ),
                                      if (effect.id == 'duotone')
                                        IgnorePointer(
                                          child: Container(color: const Color(0xFF0E7490).withValues(alpha: 0.22)),
                                        ),
                                      if (_titleOverlay != null && _titleOverlay!.isNotEmpty)
                                        Positioned(
                                          left: 14,
                                          right: 14,
                                          top: 22,
                                          child: Center(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.58), borderRadius: BorderRadius.circular(10)),
                                              child: Text(_titleOverlay!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 1.0)),
                                            ),
                                          ),
                                        ),
                                      if (activeCaption != null)
                                        Positioned(
                                          left: 14,
                                          right: 14,
                                          bottom: 22,
                                          child: Center(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(10)),
                                              child: Text(
                                                activeCaption.text,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(color: activeCaption.color, fontSize: 14.5, fontWeight: FontWeight.w800),
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (!clip.media.isVideo && clip.motion != ClipMotion.none)
                                        Positioned(
                                          left: 8,
                                          bottom: 8,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.58), borderRadius: BorderRadius.circular(6)),
                                            child: Text(_motionLabel(clip.motion), style: const TextStyle(color: _accent, fontSize: 9.5, fontWeight: FontWeight.w700)),
                                          ),
                                        ),
                                      if (!_isPlaying)
                                        const Center(child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 54)),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Playback Bar
              Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                color: const Color(0xFF14161C),
                child: Row(
                  children: [
                    Text('${_fmtSec(_globalPlaySec)} / ${_fmtSec(_totalDuration)}', style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontFamily: 'monospace')),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _activeIndex > 0 ? () { setState(() => _activeIndex--); _loadActiveClip(autoPlay: _isPlaying); } : null,
                      icon: const Icon(Icons.skip_previous, color: Colors.white, size: 22),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _togglePlay,
                      icon: Icon(_isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled, color: _accent, size: 30),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _activeIndex < _clips.length - 1 ? () { setState(() => _activeIndex++); _loadActiveClip(autoPlay: _isPlaying); } : null,
                      icon: const Icon(Icons.skip_next, color: Colors.white, size: 22),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () {
                        _pushUndo();
                        setState(() => _blurBackground = !_blurBackground);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: _blurBackground ? _accent.withValues(alpha: 0.2) : const Color(0xFF232630),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _blurBackground ? _accent : Colors.white24),
                        ),
                        child: Text(_blurBackground ? 'Blur BG' : 'Black BG', style: TextStyle(color: _blurBackground ? _accent : Colors.white70, fontSize: 10, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),

              // Multi-Clip Filmstrip Timeline
              Container(
                height: 78,
                color: const Color(0xFF0E1015),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  children: [
                    for (var i = 0; i < _clips.length; i++) ...[
                      if (i > 0)
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _activeIndex = i;
                              _tool = 'transition';
                            });
                            _loadActiveClip(autoPlay: false);
                          },
                          child: Container(
                            width: 30,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: _clips[i].transitionId != 'cut' ? _accent.withValues(alpha: 0.25) : const Color(0xFF232630),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: _clips[i].transitionId != 'cut' ? _accent : Colors.white24),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(StudioTransition.byId(_clips[i].transitionId).icon, size: 13, color: Colors.white),
                                if (_clips[i].transitionId != 'cut')
                                  Text('${_clips[i].transitionDurationSec.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white70, fontSize: 8)),
                              ],
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: () {
                          setState(() => _activeIndex = i);
                          _loadActiveClip(autoPlay: false);
                        },
                        child: Container(
                          width: (_clips[i].outputDuration * 26).clamp(58.0, 160.0),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _activeIndex == i ? _accent : Colors.white24, width: _activeIndex == i ? 2.5 : 1),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                DGalleryMediaImage(media: _clips[i].media, thumbSize: 160),
                                Positioned(
                                  left: 4,
                                  bottom: 3,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(4)),
                                    child: Text('${_clips[i].outputDuration.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w600)),
                                  ),
                                ),
                                if (_clips[i].muted || _clips[i].reversed)
                                  Positioned(
                                    right: 4,
                                    top: 3,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_clips[i].muted) const Icon(Icons.volume_off, size: 12, color: Colors.white),
                                        if (_clips[i].reversed) const Icon(Icons.replay, size: 12, color: _accent),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _addClipsFromLibrary,
                      child: Container(
                        width: 56,
                        decoration: BoxDecoration(
                          color: const Color(0xFF20232C),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const Icon(Icons.add, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),

              // Active Tool Panel
              Container(
                color: const Color(0xFF14161C),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: _buildToolPanel(clip),
              ),

              // Bottom CapCut Action Dock
              SafeArea(
                top: false,
                child: Container(
                  height: 58,
                  color: const Color(0xFF0E1015),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    children: [
                      _dockBtn('ai', 'AI Studio', Icons.auto_awesome),
                      _dockBtn('edit', 'Edit', Icons.content_cut),
                      _dockBtn('trim', 'Trim', Icons.tune),
                      _dockBtn('speed', 'Speed', Icons.speed),
                      _dockBtn('motion', 'Motion', Icons.animation),
                      _dockBtn('transition', 'Transition', Icons.compare_arrows),
                      _dockBtn('filters', 'Filters', Icons.filter_vintage_outlined),
                      _dockBtn('adjust', 'Adjust', Icons.brightness_6_outlined),
                      _dockBtn('effects', 'Effects', Icons.auto_fix_high),
                      _dockBtn('audio', 'Audio', Icons.music_note_outlined),
                      _dockBtn('captions', 'Captions', Icons.closed_caption_outlined),
                      _dockBtn('text', 'Title', Icons.text_fields),
                      _dockBtn('canvas', 'Canvas', Icons.aspect_ratio),
                      _dockBtn('templates', 'Templates', Icons.dashboard_customize_outlined),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Live FFmpeg Export Progress Modal
          if (_exporting)
            Container(
              color: Colors.black.withValues(alpha: 0.78),
              alignment: Alignment.center,
              child: Container(
                width: 280,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(color: const Color(0xFF1B1E26), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white12)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: _accent),
                    const SizedBox(height: 16),
                    Text('${(_exportProgress * 100).round()}%', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(_exportStage, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(value: _exportProgress, color: _accent, backgroundColor: Colors.white12, minHeight: 6),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFilteredPreview(TimelineClip clip, StudioFilterPreset filter, StudioEffect effect) {
    Widget child;
    if (clip.media.isVideo && _videoCtrl != null && _videoCtrl!.value.isInitialized && _loadedClipId == clip.id) {
      child = Center(
        child: AspectRatio(
          aspectRatio: _videoCtrl!.value.aspectRatio > 0 ? _videoCtrl!.value.aspectRatio : 16 / 9,
          child: VideoPlayer(_videoCtrl!),
        ),
      );
    } else {
      child = DGalleryMediaImage(media: clip.media, isOriginal: true, fit: BoxFit.contain);
    }
    child = ColorFiltered(colorFilter: ColorFilter.matrix(_combinedMatrix(filter)), child: child);
    if (effect.id == 'blur') child = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 2.8, sigmaY: 2.8), child: child);
    if (effect.id == 'dream') child = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0), child: child);
    return child;
  }

  Widget _dockBtn(String id, String label, IconData icon) {
    final active = _tool == id;
    final c = active ? _accent : Colors.white70;
    return InkWell(
      onTap: () => setState(() => _tool = id),
      child: SizedBox(
        width: 66,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: c, size: 20),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c, fontSize: 10, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  void _applyAiProject(AiEditedProject p) {
    _pushUndo();
    setState(() {
      _clips = p.clips.map((c) => c.clone()).toList();
      _aspectId = p.style.aspectId;
      _filterId = p.style.filterId;
      _filterIntensity = p.style.filterIntensity;
      _effectId = p.style.effectId;
      _brightness = p.style.brightness;
      _contrast = p.style.contrast;
      _saturation = p.style.saturation;
      _blurBackground = p.style.blurBackground;
      _titleOverlay = p.titleOverlay;
      _captions = p.captions;
      if (p.musicPath != null) {
        _musicPath = p.musicPath;
        _musicName = p.musicName;
      }
      _aiSummary = p.style.summary;
      _activeIndex = 0;
    });
    _loadActiveClip(autoPlay: false);
    _snack('AI applied "${p.style.filterName}" style & ${p.style.pacingLabel} cuts!');
  }

  void _aiAutoColor() {
    _pushUndo();
    setState(() {
      _brightness = 0.04;
      _contrast = 1.14;
      _saturation = 1.18;
      if (_filterId == 'none') {
        _filterId = 'vivid';
        _filterIntensity = 0.65;
      }
    });
    _snack('Applied AI Auto-Color balance');
  }

  void _aiSmartReorder() {
    if (_clips.length < 2) return;
    _pushUndo();
    final orderedMedia = AiStyleCloneService.smartOrderClips(_clips.map((c) => c.media).toList());
    final byMediaId = <String, List<TimelineClip>>{};
    for (final c in _clips) {
      byMediaId.putIfAbsent(c.media.id, () => []).add(c);
    }
    final nextClips = <TimelineClip>[];
    for (final m in orderedMedia) {
      final bucket = byMediaId[m.id];
      if (bucket != null && bucket.isNotEmpty) {
        nextClips.add(bucket.removeAt(0));
      }
    }
    for (var i = 0; i < nextClips.length; i++) {
      if (i == 0) nextClips[i].transitionId = 'cut';
    }
    setState(() {
      _clips = nextClips;
      _activeIndex = 0;
    });
    _loadActiveClip(autoPlay: false);
    _snack('Reordered clips with hero/smiling hook first!');
  }

  void _aiApplyPacing(double targetSec, String transitionId, String label) {
    _pushUndo();
    setState(() {
      for (var i = 0; i < _clips.length; i++) {
        final c = _clips[i];
        c.transitionId = i == 0 ? 'cut' : transitionId;
        c.transitionDurationSec = targetSec <= 1.2 ? 0.25 : 0.45;
        if (!c.media.isVideo) {
          c.startSec = 0;
          c.endSec = targetSec;
          c.sourceDurationSec = targetSec;
        } else if (c.sourceDurationSec > targetSec + 0.5) {
          c.startSec = ((c.sourceDurationSec - targetSec) * 0.35).clamp(0.0, c.sourceDurationSec - targetSec);
          c.endSec = c.startSec + targetSec;
        }
      }
    });
    _loadActiveClip(autoPlay: false);
    _snack('Applied $label (~${targetSec.toStringAsFixed(1)}s cuts)');
  }

  Future<void> _aiAutoCaptionsAll() async {
    if (_aiBusy || _clips.isEmpty) return;
    setState(() => _aiBusy = true);
    _pushUndo();
    final generated = <TimedCaption>[];
    double cursor = 0.0;
    for (var i = 0; i < _clips.length; i++) {
      final c = _clips[i];
      final m = c.media;
      if (i < 5) {
        String text;
        if (widget.store.llm.isLoaded && i == 0) {
          text = await widget.store.llm.suggestCreativeTitle(
            hint: '${m.title} ${m.place.city ?? ''} ${m.timeOfDay}',
            isVideo: true,
          );
        } else if (m.place.city != null && m.place.city!.isNotEmpty) {
          text = i == 0 ? '📍 ${m.place.city}' : '${m.place.city} · ${m.timeOfDay}';
        } else if (m.hasSmilingFace) {
          text = i == 0 ? 'Best moments ✨' : 'All smiles';
        } else {
          text = i == 0 ? '${m.timeOfDay} vibes' : m.category;
        }
        generated.add(TimedCaption(
          id: 'aicap_${DateTime.now().microsecondsSinceEpoch}_$i',
          text: text,
          startSec: cursor + 0.08,
          endSec: cursor + math.max(0.7, c.outputDuration - 0.12),
          color: i == 0 ? const Color(0xFFFDE047) : Colors.white,
        ));
      }
      cursor += c.outputDuration;
    }
    if (!mounted) return;
    setState(() {
      _captions = generated;
      _aiBusy = false;
    });
    _snack('Generated ${generated.length} timed caption(s)!');
  }

  Widget _buildToolPanel(TimelineClip? clip) {
    if (clip == null) return const SizedBox.shrink();
    switch (_tool) {
      case 'ai':
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _miniAction(Icons.video_library_outlined, 'Clone Ref Video', () {
                AiStyleCloneSheet.show(
                  context,
                  store: widget.store,
                  fixedRawMedia: _clips.map((c) => c.media).toList(),
                  onProjectReady: _applyAiProject,
                );
              }),
              _miniAction(Icons.auto_awesome, 'AI Prompt Edit', () {
                AiStyleCloneSheet.show(
                  context,
                  store: widget.store,
                  startInPromptMode: true,
                  fixedRawMedia: _clips.map((c) => c.media).toList(),
                  onProjectReady: _applyAiProject,
                );
              }),
              _miniAction(Icons.auto_fix_high, 'Auto-Color', _aiAutoColor),
              _miniAction(Icons.closed_caption_outlined, _aiBusy ? 'Working…' : 'Auto-Captions', _aiAutoCaptionsAll),
              _miniAction(Icons.sort, 'Hook Order', _aiSmartReorder),
              _miniAction(Icons.bolt, 'Fast 1.0s', () => _aiApplyPacing(1.0, 'zoomin', 'Fast Beat')),
              _miniAction(Icons.timelapse, 'Balanced 2.0s', () => _aiApplyPacing(2.0, 'slideleft', 'Balanced')),
              _miniAction(Icons.theaters_outlined, 'Cinema 3.2s', () => _aiApplyPacing(3.2, 'fade', 'Cinema')),
              _miniAction(Icons.title, 'AI Title', _generateAiTitle),
            ],
          ),
        );

      case 'edit':
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _miniAction(Icons.content_cut, 'Split', _splitActiveClip),
              _miniAction(Icons.copy_all, 'Duplicate', _duplicateActiveClip),
              _miniAction(Icons.ac_unit, 'Freeze', _freezeActiveClip),
              _miniAction(Icons.arrow_back, 'Move Left', () => _moveActiveClip(-1)),
              _miniAction(Icons.arrow_forward, 'Move Right', () => _moveActiveClip(1)),
              _miniAction(Icons.rotate_right, 'Rotate', () { _pushUndo(); setState(() => clip.rotateQuarter = (clip.rotateQuarter + 1) % 4); }),
              _miniAction(Icons.flip, 'Flip', () { _pushUndo(); setState(() => clip.flipH = !clip.flipH); }),
              _miniAction(clip.muted ? Icons.volume_off : Icons.volume_up, clip.muted ? 'Unmute' : 'Mute', () {
                _pushUndo();
                setState(() => clip.muted = !clip.muted);
                _videoCtrl?.setVolume(clip.muted ? 0 : _originalVolume.clamp(0.0, 1.0));
              }),
              _miniAction(Icons.replay, clip.reversed ? 'Normal' : 'Reverse', () { _pushUndo(); setState(() => clip.reversed = !clip.reversed); }),
              _miniAction(Icons.delete_outline, 'Delete', _deleteActiveClip, danger: true),
            ],
          ),
        );

      case 'trim':
        if (!clip.media.isVideo) {
          return Row(
            children: [
              const Text('Photo Duration', style: TextStyle(color: Colors.white70, fontSize: 12)),
              Expanded(
                child: Slider(
                  value: clip.endSec.clamp(0.5, 10.0),
                  min: 0.5,
                  max: 10.0,
                  activeColor: _accent,
                  onChangeStart: (_) => _pushUndo(),
                  onChanged: (v) => setState(() { clip.startSec = 0; clip.endSec = v; clip.sourceDurationSec = v; }),
                ),
              ),
              Text('${clip.endSec.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          );
        }
        final maxDur = math.max(1.0, clip.sourceDurationSec);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Start: ${clip.startSec.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                Text('Clip: ${clip.trimmedDuration.toStringAsFixed(1)}s', style: const TextStyle(color: _accent, fontSize: 12, fontWeight: FontWeight.w700)),
                Text('End: ${clip.endSec.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
            RangeSlider(
              values: RangeValues(clip.startSec.clamp(0, maxDur - 0.3), clip.endSec.clamp(0.3, maxDur)),
              min: 0,
              max: maxDur,
              activeColor: _accent,
              onChangeStart: (_) => _pushUndo(),
              onChanged: (rv) {
                if (rv.end - rv.start < 0.3) return;
                setState(() { clip.startSec = rv.start; clip.endSec = rv.end; });
                _videoCtrl?.seekTo(Duration(milliseconds: (rv.start * 1000).round()));
              },
            ),
          ],
        );

      case 'speed':
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _speedOptions.map((sp) {
              final sel = (clip.speed - sp).abs() < 0.01;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('${sp}x'),
                  selected: sel,
                  onSelected: (_) {
                    _pushUndo();
                    setState(() => clip.speed = sp);
                    _videoCtrl?.setPlaybackSpeed(sp.clamp(0.25, 4.0));
                  },
                ),
              );
            }).toList(),
          ),
        );

      case 'motion':
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...ClipMotion.values.map((m) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(_motionLabel(m), style: const TextStyle(fontSize: 12)),
                          selected: clip.motion == m,
                          onSelected: (_) {
                            _pushUndo();
                            setState(() => clip.motion = m);
                          },
                        ),
                      )),
                  TextButton(
                    onPressed: () {
                      _pushUndo();
                      setState(() {
                        for (final c in _clips) {
                          if (!c.media.isVideo) c.motion = clip.motion;
                        }
                      });
                      _snack('Applied "${_motionLabel(clip.motion)}" to all photo clips');
                    },
                    child: const Text('All Photos', style: TextStyle(color: _accent, fontSize: 12)),
                  ),
                ],
              ),
            ),
            if (clip.media.isVideo)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Ken Burns motion applies to still photo clips on export.', style: TextStyle(color: Colors.white54, fontSize: 10.5)),
              ),
          ],
        );

      case 'transition':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 62,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: StudioTransition.transitions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final tr = StudioTransition.transitions[i];
                  final sel = clip.transitionId == tr.id;
                  return GestureDetector(
                    onTap: () { _pushUndo(); setState(() => clip.transitionId = tr.id); },
                    child: Container(
                      width: 72,
                      decoration: BoxDecoration(
                        color: sel ? _accent.withValues(alpha: 0.22) : const Color(0xFF20232C),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: sel ? _accent : Colors.transparent),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(tr.icon, color: sel ? _accent : Colors.white, size: 19),
                          const SizedBox(height: 3),
                          Text(tr.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Row(
              children: [
                Text('Dur: ${clip.transitionDurationSec.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                Expanded(
                  child: Slider(
                    value: clip.transitionDurationSec.clamp(0.2, 1.5),
                    min: 0.2,
                    max: 1.5,
                    activeColor: _accent,
                    onChangeStart: (_) => _pushUndo(),
                    onChanged: (v) => setState(() => clip.transitionDurationSec = v),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    _pushUndo();
                    setState(() {
                      for (var i = 1; i < _clips.length; i++) {
                        _clips[i].transitionId = clip.transitionId;
                        _clips[i].transitionDurationSec = clip.transitionDurationSec;
                      }
                    });
                    _snack('Applied transition to all cuts');
                  },
                  child: const Text('Apply to All', style: TextStyle(color: _accent, fontSize: 11.5, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        );

      case 'filters':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: StudioFilterPreset.presets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final f = StudioFilterPreset.presets[i];
                  return ChoiceChip(
                    label: Text(f.name, style: const TextStyle(fontSize: 12)),
                    selected: _filterId == f.id,
                    onSelected: (_) { _pushUndo(); setState(() => _filterId = f.id); },
                  );
                },
              ),
            ),
            if (_filterId != 'none')
              Row(
                children: [
                  const Text('Intensity', style: TextStyle(color: Colors.white70, fontSize: 11.5)),
                  Expanded(
                    child: Slider(
                      value: _filterIntensity,
                      min: 0.0,
                      max: 1.0,
                      activeColor: _accent,
                      onChangeStart: (_) => _pushUndo(),
                      onChanged: (v) => setState(() => _filterIntensity = v),
                    ),
                  ),
                  Text('${(_filterIntensity * 100).round()}%', style: const TextStyle(color: Colors.white, fontSize: 11.5)),
                ],
              ),
          ],
        );

      case 'adjust':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _compactSlider('Brightness', _brightness, -0.4, 0.4, (v) => setState(() => _brightness = v), display: _brightness.toStringAsFixed(2)),
            _compactSlider('Contrast', _contrast, 0.5, 1.8, (v) => setState(() => _contrast = v), display: _contrast.toStringAsFixed(2)),
            Row(
              children: [
                Expanded(
                  child: _compactSlider('Saturation', _saturation, 0.0, 2.0, (v) => setState(() => _saturation = v), display: _saturation.toStringAsFixed(2)),
                ),
                TextButton(
                  onPressed: () {
                    _pushUndo();
                    setState(() { _brightness = 0.0; _contrast = 1.0; _saturation = 1.0; });
                  },
                  child: const Text('Reset', style: TextStyle(color: _accent, fontSize: 11.5)),
                ),
              ],
            ),
          ],
        );

      case 'effects':
        return SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: StudioEffect.effects.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final ef = StudioEffect.effects[i];
              return ChoiceChip(
                avatar: Icon(ef.icon, size: 15),
                label: Text(ef.name, style: const TextStyle(fontSize: 12)),
                selected: _effectId == ef.id,
                onSelected: (_) { _pushUndo(); setState(() => _effectId = ef.id); },
              );
            },
          ),
        );

      case 'audio':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                FilledButton.tonalIcon(
                  onPressed: _pickMusicTrack,
                  icon: const Icon(Icons.library_music_outlined, size: 17),
                  label: Text(_musicPath == null ? 'Add Music' : 'Change Music'),
                ),
                const SizedBox(width: 8),
                if (_musicName != null) ...[
                  Expanded(child: Text(_musicName!, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _accent, fontSize: 12))),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, color: Colors.redAccent, size: 18),
                    onPressed: () {
                      _pushUndo();
                      setState(() { _musicPath = null; _musicName = null; });
                    },
                  ),
                ] else
                  const Expanded(child: Text('Mix MP3/M4A/WAV with clip audio', style: TextStyle(color: Colors.white54, fontSize: 11.5))),
                FilterChip(
                  label: const Text('Fade', style: TextStyle(fontSize: 11)),
                  selected: _fadeAudio,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) { _pushUndo(); setState(() => _fadeAudio = v); },
                ),
              ],
            ),
            if (_musicPath != null)
              _compactSlider('Music Vol', _musicVolume, 0.0, 1.0, (v) => setState(() => _musicVolume = v), display: '${(_musicVolume * 100).round()}%'),
            _compactSlider('Clip Vol', _originalVolume, 0.0, 1.5, (v) {
              setState(() => _originalVolume = v);
              _videoCtrl?.setVolume((clip.muted ? 0.0 : v).clamp(0.0, 1.0));
            }, display: '${(_originalVolume * 100).round()}%'),
          ],
        );

      case 'captions':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _openCaptionDialog(),
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('Add Caption'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _aiBusy ? null : _addAiCaption,
                  icon: _aiBusy
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome, size: 15, color: _accent),
                  label: const Text('AI Caption', style: TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ],
            ),
            if (_captions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _captions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, i) {
                      final cap = _captions[i];
                      return ActionChip(
                        avatar: CircleAvatar(radius: 6, backgroundColor: cap.color),
                        label: Text('${cap.startSec.toStringAsFixed(1)}s: ${cap.text}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _openCaptionDialog(existing: cap),
                      );
                    },
                  ),
                ),
              ),
          ],
        );

      case 'text':
        return Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: _editTitleOverlay,
              icon: const Icon(Icons.text_fields, size: 17),
              label: Text(_titleOverlay == null ? 'Add Title' : 'Edit Title'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _aiBusy ? null : _generateAiTitle,
              icon: _aiBusy
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_awesome, size: 15, color: _accent),
              label: const Text('AI Title', style: TextStyle(color: Colors.white, fontSize: 12)),
            ),
            if (_titleOverlay != null) ...[
              const SizedBox(width: 8),
              Expanded(child: Text('"$_titleOverlay"', overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12))),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, color: Colors.redAccent, size: 18),
                onPressed: () { _pushUndo(); setState(() => _titleOverlay = null); },
              ),
            ],
          ],
        );

      case 'canvas':
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ...StudioAspect.options.map((a) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(a.label),
                      selected: _aspectId == a.id,
                      onSelected: (_) { _pushUndo(); setState(() => _aspectId = a.id); },
                    ),
                  )),
              const SizedBox(width: 4),
              FilterChip(
                label: Text(_blurBackground ? 'Blur BG' : 'Black BG'),
                selected: _blurBackground,
                onSelected: (v) { _pushUndo(); setState(() => _blurBackground = v); },
              ),
            ],
          ),
        );

      case 'templates':
        return SizedBox(
          height: 58,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: StudioTemplate.templates.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final t = StudioTemplate.templates[i];
              return GestureDetector(
                onTap: () => _applyTemplate(t),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [t.colorA, t.colorB]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(t.title, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              );
            },
          ),
        );
    }
    return const SizedBox.shrink();
  }

  Widget _compactSlider(String label, double val, double min, double max, ValueChanged<double> onChanged, {required String display}) {
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11))),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(trackHeight: 2.5, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6)),
              child: Slider(
                value: val.clamp(min, max),
                min: min,
                max: max,
                activeColor: _accent,
                onChangeStart: (_) => _pushUndo(),
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(width: 38, child: Text(display, textAlign: TextAlign.right, style: const TextStyle(color: Colors.white, fontSize: 11))),
        ],
      ),
    );
  }

  Widget _miniAction(IconData icon, String label, VoidCallback onTap, {bool danger = false}) {
    final c = danger ? Colors.redAccent : Colors.white;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFF20232C), borderRadius: BorderRadius.circular(10)),
          child: Row(
            children: [
              Icon(icon, color: c, size: 16),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(color: c, fontSize: 11.5)),
            ],
          ),
        ),
      ),
    );
  }
}
