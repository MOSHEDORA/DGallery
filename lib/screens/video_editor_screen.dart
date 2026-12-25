import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/studio_models.dart';
import '../services/gallery_store.dart';
import '../services/media_export_service.dart';
import '../widgets/photo_image.dart';

class VideoEditorScreen extends StatefulWidget {
  final GalleryStore store;
  final List<TimelineClip> initialClips;
  final String aspectId;
  final String filterId;
  final String effectId;
  final String? initialTitle;

  const VideoEditorScreen({
    super.key,
    required this.store,
    required this.initialClips,
    this.aspectId = '9_16',
    this.filterId = 'none',
    this.effectId = 'none',
    this.initialTitle,
  });

  @override
  State<VideoEditorScreen> createState() => _VideoEditorScreenState();
}

class _VideoEditorScreenState extends State<VideoEditorScreen> {
  late List<TimelineClip> _clips;
  late String _aspectId;
  late String _filterId;
  late String _effectId;
  String? _titleOverlay;

  int _activeIndex = 0;
  String _tool = 'edit'; // edit | trim | speed | transition | filters | effects | text | canvas | templates
  bool _isPlaying = false;
  double _currentPlaySec = 0.0;
  Timer? _photoTimer;
  VideoPlayerController? _videoCtrl;
  String? _loadedClipId;

  bool _exporting = false;
  double _exportProgress = 0.0;
  String _exportStage = '';

  static const _speedOptions = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0, 4.0];

  @override
  void initState() {
    super.initState();
    _clips = List<TimelineClip>.from(widget.initialClips);
    _aspectId = widget.aspectId;
    _filterId = widget.filterId;
    _effectId = widget.effectId;
    _titleOverlay = widget.initialTitle;
    if (_clips.isNotEmpty) _loadActiveClip(autoPlay: false);
  }

  @override
  void dispose() {
    _photoTimer?.cancel();
    _videoCtrl?.dispose();
    super.dispose();
  }

  TimelineClip? get _activeClip =>
      _clips.isEmpty ? null : _clips[_activeIndex.clamp(0, _clips.length - 1)];

  double get _totalDuration => _clips.fold<double>(0.0, (a, c) => a + c.outputDuration);

  Future<void> _loadActiveClip({required bool autoPlay}) async {
    _photoTimer?.cancel();
    final clip = _activeClip;
    if (clip == null) return;

    if (_loadedClipId == clip.id && _videoCtrl != null && clip.media.isVideo) {
      await _videoCtrl!.setPlaybackSpeed(clip.speed.clamp(0.25, 4.0));
      await _videoCtrl!.setVolume(clip.muted ? 0 : 1);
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
        await ctrl.setVolume(clip.muted ? 0 : 1);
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
    _photoTimer = Timer.periodic(const Duration(milliseconds: 80), (t) {
      final clip = _activeClip;
      if (!_isPlaying || clip == null || !mounted) {
        t.cancel();
        return;
      }
      setState(() => _currentPlaySec += 0.08);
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
    setState(() {
      _clips.insert(_activeIndex + 1, clip.clone());
      _activeIndex++;
    });
    _loadActiveClip(autoPlay: false);
  }

  void _deleteActiveClip() {
    if (_clips.length <= 1) {
      _snack('Keep at least 1 clip in the timeline.');
      return;
    }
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
        initialChildSize: 0.7,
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
                      final dur = m.isVideo ? math.max(1.0, m.durationSeconds.toDouble()) : 2.5;
                      setState(() {
                        _clips.add(TimelineClip(
                          id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
                          media: m,
                          startSec: 0,
                          endSec: dur,
                          sourceDurationSec: dur,
                          transitionId: 'fade',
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

  void _applyTemplate(StudioTemplate tpl) {
    setState(() {
      _aspectId = tpl.aspectId;
      _filterId = tpl.filterId;
      _effectId = tpl.effectId;
      if (tpl.defaultText != null) _titleOverlay = tpl.defaultText;
      for (var i = 0; i < _clips.length; i++) {
        final c = _clips[i];
        c.transitionId = i == 0 ? 'cut' : tpl.transitionId;
        if (!c.media.isVideo) {
          c.startSec = 0;
          c.endSec = tpl.clipDurationSec;
          c.sourceDurationSec = tpl.clipDurationSec;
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
          TextButton(onPressed: () { setState(() => _titleOverlay = null); Navigator.pop(ctx); }, child: const Text('Remove')),
          FilledButton(onPressed: () { setState(() => _titleOverlay = ctrl.text.trim().isEmpty ? null : ctrl.text.trim()); Navigator.pop(ctx); }, child: const Text('Save')),
        ],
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
      filter: StudioFilterPreset.byId(_filterId),
      effect: StudioEffect.byId(_effectId),
      titleOverlay: _titleOverlay,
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

  @override
  Widget build(BuildContext context) {
    final clip = _activeClip;
    final aspect = StudioAspect.byId(_aspectId);
    final filter = StudioFilterPreset.byId(_filterId);
    final effect = StudioEffect.byId(_effectId);
    final ratio = aspect.ratio ?? (clip?.media.aspectRatio ?? 9 / 16);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0E12),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14161C),
        foregroundColor: Colors.white,
        title: Text('${aspect.label} · ${_fmtSec(_totalDuration)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.icon(
              onPressed: _exporting ? null : _exportVideo,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF14B8A6), foregroundColor: Colors.black, visualDensity: VisualDensity.compact),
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
              // Preview Stage
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                                      AnimatedSwitcher(
                                        duration: Duration(milliseconds: clip.transitionId == 'cut' ? 60 : 420),
                                        child: Transform(
                                          key: ValueKey(clip.id),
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
                                      if (_titleOverlay != null && _titleOverlay!.isNotEmpty)
                                        Positioned(
                                          left: 16,
                                          right: 16,
                                          bottom: 24,
                                          child: Center(
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(8)),
                                              child: Text(_titleOverlay!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                                            ),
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
                padding: const EdgeInsets.symmetric(horizontal: 14),
                color: const Color(0xFF14161C),
                child: Row(
                  children: [
                    Text('${_fmtSec(_currentPlaySec)} / ${_fmtSec(clip?.outputDuration ?? 0)}', style: const TextStyle(color: Colors.white70, fontSize: 12, fontFamily: 'monospace')),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _activeIndex > 0 ? () { setState(() => _activeIndex--); _loadActiveClip(autoPlay: _isPlaying); } : null,
                      icon: const Icon(Icons.skip_previous, color: Colors.white),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _togglePlay,
                      icon: Icon(_isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled, color: const Color(0xFF14B8A6), size: 30),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _activeIndex < _clips.length - 1 ? () { setState(() => _activeIndex++); _loadActiveClip(autoPlay: _isPlaying); } : null,
                      icon: const Icon(Icons.skip_next, color: Colors.white),
                    ),
                    const Spacer(),
                    if (clip != null)
                      Text('${clip.speed}x', style: const TextStyle(color: Color(0xFF14B8A6), fontSize: 12, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),

              // Multi-Clip Filmstrip Timeline with tappable Transition Icons
              Container(
                height: 76,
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
                            width: 28,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: _clips[i].transitionId != 'cut' ? const Color(0xFF14B8A6).withValues(alpha: 0.25) : const Color(0xFF232630),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: _clips[i].transitionId != 'cut' ? const Color(0xFF14B8A6) : Colors.white24),
                            ),
                            child: Icon(
                              StudioTransition.byId(_clips[i].transitionId).icon,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: () {
                          setState(() => _activeIndex = i);
                          _loadActiveClip(autoPlay: false);
                        },
                        child: Container(
                          width: (_clips[i].outputDuration * 26).clamp(56.0, 160.0),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: _activeIndex == i ? const Color(0xFF14B8A6) : Colors.white24, width: _activeIndex == i ? 2.5 : 1),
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
                                    child: Text('${_clips[i].outputDuration.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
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
                      _dockBtn('edit', 'Edit', Icons.content_cut),
                      _dockBtn('trim', 'Trim', Icons.tune),
                      _dockBtn('speed', 'Speed', Icons.speed),
                      _dockBtn('transition', 'Transition', Icons.compare_arrows),
                      _dockBtn('filters', 'Filters', Icons.filter_vintage_outlined),
                      _dockBtn('effects', 'Effects', Icons.auto_fix_high),
                      _dockBtn('text', 'Text', Icons.text_fields),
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
                    const CircularProgressIndicator(color: Color(0xFF14B8A6)),
                    const SizedBox(height: 16),
                    Text('${(_exportProgress * 100).round()}%', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(_exportStage, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(value: _exportProgress, color: const Color(0xFF14B8A6), backgroundColor: Colors.white12, minHeight: 6),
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
    if (filter.matrix != null) child = ColorFiltered(colorFilter: ColorFilter.matrix(filter.matrix!), child: child);
    if (effect.id == 'blur') child = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 2.8, sigmaY: 2.8), child: child);
    if (effect.id == 'dream') child = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0), child: child);
    return child;
  }

  Widget _dockBtn(String id, String label, IconData icon) {
    final active = _tool == id;
    final c = active ? const Color(0xFF14B8A6) : Colors.white70;
    return InkWell(
      onTap: () => setState(() => _tool = id),
      child: SizedBox(
        width: 66,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: c, size: 21),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: c, fontSize: 10.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildToolPanel(TimelineClip? clip) {
    if (clip == null) return const SizedBox.shrink();
    switch (_tool) {
      case 'edit':
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _miniAction(Icons.content_cut, 'Split', _splitActiveClip),
              _miniAction(Icons.copy_all, 'Duplicate', _duplicateActiveClip),
              _miniAction(Icons.rotate_right, 'Rotate', () => setState(() => clip.rotateQuarter = (clip.rotateQuarter + 1) % 4)),
              _miniAction(Icons.flip, 'Flip', () => setState(() => clip.flipH = !clip.flipH)),
              _miniAction(clip.muted ? Icons.volume_off : Icons.volume_up, clip.muted ? 'Unmute' : 'Mute', () {
                setState(() => clip.muted = !clip.muted);
                _videoCtrl?.setVolume(clip.muted ? 0 : 1);
              }),
              _miniAction(Icons.replay, clip.reversed ? 'Normal' : 'Reverse', () => setState(() => clip.reversed = !clip.reversed)),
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
                  activeColor: const Color(0xFF14B8A6),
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
                Text('Clip: ${clip.trimmedDuration.toStringAsFixed(1)}s', style: const TextStyle(color: Color(0xFF14B8A6), fontSize: 12, fontWeight: FontWeight.w700)),
                Text('End: ${clip.endSec.toStringAsFixed(1)}s', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
            RangeSlider(
              values: RangeValues(clip.startSec.clamp(0, maxDur - 0.3), clip.endSec.clamp(0.3, maxDur)),
              min: 0,
              max: maxDur,
              activeColor: const Color(0xFF14B8A6),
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
                    setState(() => clip.speed = sp);
                    _videoCtrl?.setPlaybackSpeed(sp.clamp(0.25, 4.0));
                  },
                ),
              );
            }).toList(),
          ),
        );

      case 'transition':
        return SizedBox(
          height: 68,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: StudioTransition.transitions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final tr = StudioTransition.transitions[i];
              final sel = clip.transitionId == tr.id;
              return GestureDetector(
                onTap: () => setState(() => clip.transitionId = tr.id),
                child: Container(
                  width: 72,
                  decoration: BoxDecoration(
                    color: sel ? const Color(0xFF14B8A6).withValues(alpha: 0.22) : const Color(0xFF20232C),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: sel ? const Color(0xFF14B8A6) : Colors.transparent),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(tr.icon, color: sel ? const Color(0xFF14B8A6) : Colors.white, size: 20),
                      const SizedBox(height: 3),
                      Text(tr.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 10.5)),
                    ],
                  ),
                ),
              );
            },
          ),
        );

      case 'filters':
        return SizedBox(
          height: 62,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: StudioFilterPreset.presets.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final f = StudioFilterPreset.presets[i];
              final sel = _filterId == f.id;
              return ChoiceChip(label: Text(f.name), selected: sel, onSelected: (_) => setState(() => _filterId = f.id));
            },
          ),
        );

      case 'effects':
        return SizedBox(
          height: 62,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: StudioEffect.effects.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final ef = StudioEffect.effects[i];
              final sel = _effectId == ef.id;
              return ChoiceChip(avatar: Icon(ef.icon, size: 16), label: Text(ef.name), selected: sel, onSelected: (_) => setState(() => _effectId = ef.id));
            },
          ),
        );

      case 'text':
        return Row(
          children: [
            FilledButton.tonalIcon(onPressed: _editTitleOverlay, icon: const Icon(Icons.text_fields), label: Text(_titleOverlay == null ? 'Add Title' : 'Edit Title')),
            if (_titleOverlay != null) ...[
              const SizedBox(width: 10),
              Expanded(child: Text('"$_titleOverlay"', overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70))),
              IconButton(icon: const Icon(Icons.close, color: Colors.redAccent), onPressed: () => setState(() => _titleOverlay = null)),
            ],
          ],
        );

      case 'canvas':
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: StudioAspect.options.map((a) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(label: Text(a.label), selected: _aspectId == a.id, onSelected: (_) => setState(() => _aspectId = a.id)),
            )).toList(),
          ),
        );

      case 'templates':
        return SizedBox(
          height: 62,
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

  Widget _miniAction(IconData icon, String label, VoidCallback onTap, {bool danger = false}) {
    final c = danger ? Colors.redAccent : Colors.white;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFF20232C), borderRadius: BorderRadius.circular(10)),
          child: Row(
            children: [
              Icon(icon, color: c, size: 17),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(color: c, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
