import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../models/studio_models.dart';
import '../services/gallery_store.dart';
import '../services/media_export_service.dart';
import '../widgets/photo_image.dart';

class _PhotoEditSnapshot {
  final String filterId;
  final String effectId;
  final String aspectId;
  final double brightness;
  final double contrast;
  final double saturation;
  final double warmth;
  final double vignette;
  final double blur;
  final int rotateQuarter;
  final bool flipH;
  final bool flipV;
  final List<OverlayTextItem> texts;
  final List<OverlayStickerItem> stickers;
  final List<DrawStroke> strokes;

  _PhotoEditSnapshot({
    required this.filterId,
    required this.effectId,
    required this.aspectId,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.warmth,
    required this.vignette,
    required this.blur,
    required this.rotateQuarter,
    required this.flipH,
    required this.flipV,
    required this.texts,
    required this.stickers,
    required this.strokes,
  });
}

class PhotoEditorScreen extends StatefulWidget {
  final GalleryMedia media;
  final GalleryStore store;

  const PhotoEditorScreen({super.key, required this.media, required this.store});

  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  final _boundaryKey = GlobalKey();

  String _tool = 'filters'; // filters | adjust | effects | crop | text | stickers | draw
  String _filterId = 'none';
  String _effectId = 'none';
  String _aspectId = 'orig';
  double _brightness = 0.0; // -0.5..0.5
  double _contrast = 1.0;   // 0.5..1.8
  double _saturation = 1.0; // 0.0..2.0
  double _warmth = 0.0;     // -0.5..0.5
  double _vignette = 0.0;   // 0..1
  double _blur = 0.0;       // 0..10
  int _rotateQuarter = 0;
  bool _flipH = false;
  bool _flipV = false;

  List<OverlayTextItem> _texts = [];
  List<OverlayStickerItem> _stickers = [];
  List<DrawStroke> _strokes = [];
  DrawStroke? _activeStroke;

  Color _brushColor = Colors.white;
  double _brushWidth = 5;
  int? _selectedTextIdx;
  int? _selectedStickerIdx;

  bool _comparingOriginal = false;
  bool _saving = false;

  final List<_PhotoEditSnapshot> _undoStack = [];
  final List<_PhotoEditSnapshot> _redoStack = [];

  static const _stickersPalette = [
    '🔥', '❤️', '✨', '🎉', '😎', '🌟', '💯', '📸',
    '🎬', '🌈', '☀️', '🌙', '💫', '🥳', '😍', '📍',
    '✈️', '🏖️', '🎶', '👑', '⚡', '🦋', '🍀', '💎',
  ];

  static const _colorsPalette = [
    Colors.white, Colors.black, Color(0xFFFF5C7A), Color(0xFFF59E0B),
    Color(0xFF14B8A6), Color(0xFF3B82F6), Color(0xFFA855F7), Color(0xFF84CC16),
  ];

  _PhotoEditSnapshot _capture() => _PhotoEditSnapshot(
        filterId: _filterId,
        effectId: _effectId,
        aspectId: _aspectId,
        brightness: _brightness,
        contrast: _contrast,
        saturation: _saturation,
        warmth: _warmth,
        vignette: _vignette,
        blur: _blur,
        rotateQuarter: _rotateQuarter,
        flipH: _flipH,
        flipV: _flipV,
        texts: _texts.map((e) => e.copy()).toList(),
        stickers: _stickers.map((e) => e.copy()).toList(),
        strokes: List<DrawStroke>.from(_strokes),
      );

  void _restore(_PhotoEditSnapshot s) {
    setState(() {
      _filterId = s.filterId;
      _effectId = s.effectId;
      _aspectId = s.aspectId;
      _brightness = s.brightness;
      _contrast = s.contrast;
      _saturation = s.saturation;
      _warmth = s.warmth;
      _vignette = s.vignette;
      _blur = s.blur;
      _rotateQuarter = s.rotateQuarter;
      _flipH = s.flipH;
      _flipV = s.flipV;
      _texts = s.texts;
      _stickers = s.stickers;
      _strokes = s.strokes;
    });
  }

  void _pushUndo() {
    _undoStack.add(_capture());
    if (_undoStack.length > 25) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_capture());
    _restore(_undoStack.removeLast());
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_capture());
    _restore(_redoStack.removeLast());
  }

  List<double> _buildCombinedMatrix() {
    // Base identity
    var m = <double>[
      1, 0, 0, 0, 0,
      0, 1, 0, 0, 0,
      0, 0, 1, 0, 0,
      0, 0, 0, 1, 0,
    ];
    final preset = StudioFilterPreset.byId(_filterId);
    if (preset.matrix != null) m = List<double>.from(preset.matrix!);

    // Apply brightness offset
    final bOff = _brightness * 120;
    m[4] += bOff;
    m[9] += bOff;
    m[14] += bOff;

    // Apply warmth shift
    final wOff = _warmth * 35;
    m[4] += wOff;
    m[14] -= wOff;

    // Apply contrast around 128
    final c = _contrast;
    final cOff = 128 * (1 - c);
    for (var i = 0; i < 3; i++) {
      final row = i * 5;
      m[row] *= c;
      m[row + 1] *= c;
      m[row + 2] *= c;
      m[row + 4] = m[row + 4] * c + cOff;
    }

    // Apply saturation
    final s = _saturation;
    if ((s - 1.0).abs() > 0.01) {
      const rW = 0.299, gW = 0.587, bW = 0.114;
      final sat = <double>[
        rW * (1 - s) + s, gW * (1 - s), bW * (1 - s), 0, 0,
        rW * (1 - s), gW * (1 - s) + s, bW * (1 - s), 0, 0,
        rW * (1 - s), gW * (1 - s), bW * (1 - s) + s, 0, 0,
        0, 0, 0, 1, 0,
      ];
      m = _mulMatrix(sat, m);
    }

    // Effect tweak
    if (_effectId == 'neon') {
      m = _mulMatrix([
        1.3, 0, 0, 0, 0,
        0, 1.3, 0, 0, 0,
        0, 0, 1.35, 0, 8,
        0, 0, 0, 1, 0,
      ], m);
    }
    return m;
  }

  List<double> _mulMatrix(List<double> a, List<double> b) {
    final out = List<double>.filled(20, 0);
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        out[r * 5 + c] =
            a[r * 5 + 0] * b[0 + c] +
            a[r * 5 + 1] * b[5 + c] +
            a[r * 5 + 2] * b[10 + c] +
            a[r * 5 + 3] * b[15 + c];
      }
      out[r * 5 + 4] =
          a[r * 5 + 0] * b[4] +
          a[r * 5 + 1] * b[9] +
          a[r * 5 + 2] * b[14] +
          a[r * 5 + 3] * b[19] +
          a[r * 5 + 4];
    }
    return out;
  }

  Future<void> _exportPhoto() async {
    setState(() => _saving = true);
    final savedId = await MediaExportService.savePhotoFromBoundary(_boundaryKey);
    if (!mounted) return;
    setState(() => _saving = false);
    if (savedId != null) {
      widget.store.scanDeviceMedia(requestPermission: false, runAnalysis: false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved edited photo to your gallery!'), behavior: SnackBarBehavior.floating),
      );
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save photo. Check storage permissions.'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  void _addTextDialog() {
    final ctrl = TextEditingController();
    var color = Colors.white;
    var hasBg = true;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Text Overlay'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Type your text…', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: _colorsPalette
                    .map((c) => GestureDetector(
                          onTap: () => setS(() => color = c),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(color: color == c ? Colors.tealAccent : Colors.grey, width: color == c ? 2.5 : 1),
                            ),
                          ),
                        ))
                    .toList(),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Background pill'),
                value: hasBg,
                onChanged: (v) => setS(() => hasBg = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isNotEmpty) {
                  _pushUndo();
                  setState(() {
                    _texts.add(OverlayTextItem(text: ctrl.text.trim(), color: color, hasBackground: hasBg));
                    _selectedTextIdx = _texts.length - 1;
                  });
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aspect = StudioAspect.byId(_aspectId);
    final displayRatio = aspect.ratio ?? widget.media.aspectRatio.clamp(0.55, 1.9);
    final matrix = _comparingOriginal ? null : _buildCombinedMatrix();
    final effVignette = _comparingOriginal ? 0.0 : (_effectId == 'vignette' || _effectId == 'vhs' ? math.max(_vignette, 0.65) : _vignette);
    final effBlur = _comparingOriginal ? 0.0 : (_effectId == 'blur' ? math.max(_blur, 3.0) : (_effectId == 'dream' ? math.max(_blur, 1.2) : _blur));
    final effFlipH = _comparingOriginal ? false : (_effectId == 'mirror' ? !_flipH : _flipH);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0E12),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14161C),
        foregroundColor: Colors.white,
        title: const Text('Photo Studio', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(tooltip: 'Undo', onPressed: _undoStack.isEmpty ? null : _undo, icon: const Icon(Icons.undo)),
          IconButton(tooltip: 'Redo', onPressed: _redoStack.isEmpty ? null : _redo, icon: const Icon(Icons.redo)),
          GestureDetector(
            onTapDown: (_) => setState(() => _comparingOriginal = true),
            onTapUp: (_) => setState(() => _comparingOriginal = false),
            onTapCancel: () => setState(() => _comparingOriginal = false),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.compare, color: Colors.white70),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(
              onPressed: _saving ? null : _exportPhoto,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF14B8A6), foregroundColor: Colors.black, visualDensity: VisualDensity.compact),
              child: _saving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                  : const Text('Save', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Live WYSIWYG Canvas
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: AspectRatio(
                  aspectRatio: displayRatio,
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        Widget imgWidget = DGalleryMediaImage(
                          media: widget.media,
                          isOriginal: true,
                          fit: BoxFit.cover,
                        );
                        if (matrix != null) {
                          imgWidget = ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: imgWidget);
                        }
                        if (effBlur > 0.1) {
                          imgWidget = ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(sigmaX: effBlur, sigmaY: effBlur),
                            child: imgWidget,
                          );
                        }
                        imgWidget = Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..scaleByDouble(effFlipH ? -1.0 : 1.0, (_comparingOriginal ? false : _flipV) ? -1.0 : 1.0, 1.0, 1.0)
                            ..rotateZ((_comparingOriginal ? 0 : _rotateQuarter) * math.pi / 2),
                          child: imgWidget,
                        );

                        return ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: GestureDetector(
                            onPanStart: _tool == 'draw'
                                ? (d) {
                                    _pushUndo();
                                    setState(() {
                                      _activeStroke = DrawStroke(
                                        points: [Offset(d.localPosition.dx / box.maxWidth, d.localPosition.dy / box.maxHeight)],
                                        color: _brushColor,
                                        strokeWidth: _brushWidth,
                                      );
                                      _strokes.add(_activeStroke!);
                                    });
                                  }
                                : null,
                            onPanUpdate: _tool == 'draw'
                                ? (d) {
                                    if (_activeStroke == null) return;
                                    setState(() {
                                      _activeStroke!.points.add(Offset(d.localPosition.dx / box.maxWidth, d.localPosition.dy / box.maxHeight));
                                    });
                                  }
                                : null,
                            onPanEnd: _tool == 'draw' ? (_) => _activeStroke = null : null,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                imgWidget,
                                if (!_comparingOriginal && effVignette > 0.01)
                                  IgnorePointer(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: RadialGradient(
                                          radius: 0.9,
                                          colors: [Colors.transparent, Colors.black.withValues(alpha: effVignette * 0.85)],
                                        ),
                                      ),
                                    ),
                                  ),
                                if (!_comparingOriginal && (_effectId == 'grain' || _effectId == 'vhs'))
                                  IgnorePointer(child: CustomPaint(painter: _GrainPainter())),
                                if (!_comparingOriginal && _strokes.isNotEmpty)
                                  IgnorePointer(child: CustomPaint(painter: _StrokePainter(_strokes))),
                                if (!_comparingOriginal)
                                  for (var i = 0; i < _stickers.length; i++)
                                    Positioned(
                                      left: _stickers[i].nx * box.maxWidth - 26 * _stickers[i].scale,
                                      top: _stickers[i].ny * box.maxHeight - 26 * _stickers[i].scale,
                                      child: GestureDetector(
                                        onTap: () => setState(() => _selectedStickerIdx = i),
                                        onPanUpdate: (d) => setState(() {
                                          _stickers[i].nx = (_stickers[i].nx + d.delta.dx / box.maxWidth).clamp(0.05, 0.95);
                                          _stickers[i].ny = (_stickers[i].ny + d.delta.dy / box.maxHeight).clamp(0.05, 0.95);
                                        }),
                                        child: Text(_stickers[i].emoji, style: TextStyle(fontSize: 42 * _stickers[i].scale)),
                                      ),
                                    ),
                                if (!_comparingOriginal)
                                  for (var i = 0; i < _texts.length; i++)
                                    Positioned(
                                      left: (_texts[i].nx * box.maxWidth - 90).clamp(0.0, math.max(0.0, box.maxWidth - 40)),
                                      top: (_texts[i].ny * box.maxHeight - 20).clamp(0.0, math.max(0.0, box.maxHeight - 30)),
                                      child: GestureDetector(
                                        onTap: () => setState(() => _selectedTextIdx = i),
                                        onPanUpdate: (d) => setState(() {
                                          _texts[i].nx = (_texts[i].nx + d.delta.dx / box.maxWidth).clamp(0.08, 0.92);
                                          _texts[i].ny = (_texts[i].ny + d.delta.dy / box.maxHeight).clamp(0.06, 0.94);
                                        }),
                                        child: Container(
                                          padding: _texts[i].hasBackground ? const EdgeInsets.symmetric(horizontal: 10, vertical: 4) : EdgeInsets.zero,
                                          decoration: _texts[i].hasBackground
                                              ? BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(8))
                                              : null,
                                          child: Text(
                                            _texts[i].text,
                                            style: TextStyle(
                                              color: _texts[i].color,
                                              fontSize: _texts[i].fontSize,
                                              fontWeight: _texts[i].bold ? FontWeight.w800 : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                if (_comparingOriginal)
                                  Positioned(
                                    top: 10,
                                    left: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(99)),
                                      child: const Text('ORIGINAL', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Active Tool Controls Panel
          Container(
            color: const Color(0xFF14161C),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            child: _buildToolPanel(),
          ),

          // Bottom CapCut-style Tool Strip
          SafeArea(
            top: false,
            child: Container(
              height: 62,
              color: const Color(0xFF0E1015),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  _buildToolTab('filters', 'Filters', Icons.filter_vintage_outlined),
                  _buildToolTab('adjust', 'Adjust', Icons.tune),
                  _buildToolTab('effects', 'Effects', Icons.auto_fix_high),
                  _buildToolTab('crop', 'Crop', Icons.crop_rotate),
                  _buildToolTab('text', 'Text', Icons.text_fields),
                  _buildToolTab('stickers', 'Stickers', Icons.emoji_emotions_outlined),
                  _buildToolTab('draw', 'Draw', Icons.brush_outlined),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolTab(String id, String label, IconData icon) {
    final active = _tool == id;
    final color = active ? const Color(0xFF14B8A6) : Colors.white70;
    return InkWell(
      onTap: () => setState(() => _tool = id),
      child: SizedBox(
        width: 68,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildToolPanel() {
    switch (_tool) {
      case 'filters':
        return SizedBox(
          height: 82,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: StudioFilterPreset.presets.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final f = StudioFilterPreset.presets[i];
              final selected = _filterId == f.id;
              return GestureDetector(
                onTap: () {
                  _pushUndo();
                  setState(() => _filterId = f.id);
                },
                child: SizedBox(
                  width: 66,
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: selected ? const Color(0xFF14B8A6) : Colors.transparent, width: 2),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: f.matrix != null
                                ? ColorFiltered(colorFilter: ColorFilter.matrix(f.matrix!), child: DGalleryMediaImage(media: widget.media, thumbSize: 140))
                                : DGalleryMediaImage(media: widget.media, thumbSize: 140),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: selected ? const Color(0xFF14B8A6) : Colors.white70, fontSize: 10.5)),
                    ],
                  ),
                ),
              );
            },
          ),
        );

      case 'adjust':
        return SizedBox(
          height: 112,
          child: ListView(
            children: [
              _buildSliderRow('Brightness', _brightness, -0.45, 0.45, (v) => setState(() => _brightness = v)),
              _buildSliderRow('Contrast', _contrast, 0.6, 1.7, (v) => setState(() => _contrast = v)),
              _buildSliderRow('Saturation', _saturation, 0.0, 2.0, (v) => setState(() => _saturation = v)),
              _buildSliderRow('Warmth', _warmth, -0.5, 0.5, (v) => setState(() => _warmth = v)),
              _buildSliderRow('Vignette', _vignette, 0.0, 1.0, (v) => setState(() => _vignette = v)),
              _buildSliderRow('Blur', _blur, 0.0, 8.0, (v) => setState(() => _blur = v)),
            ],
          ),
        );

      case 'effects':
        return SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: StudioEffect.effects.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final ef = StudioEffect.effects[i];
              final selected = _effectId == ef.id;
              return GestureDetector(
                onTap: () {
                  _pushUndo();
                  setState(() => _effectId = ef.id);
                },
                child: Container(
                  width: 72,
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFF14B8A6).withValues(alpha: 0.22) : const Color(0xFF20232C),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: selected ? const Color(0xFF14B8A6) : Colors.transparent),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(ef.icon, color: selected ? const Color(0xFF14B8A6) : Colors.white, size: 22),
                      const SizedBox(height: 4),
                      Text(ef.name, style: const TextStyle(color: Colors.white, fontSize: 10.5)),
                    ],
                  ),
                ),
              );
            },
          ),
        );

      case 'crop':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: StudioAspect.options
                    .map((a) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(a.label),
                            selected: _aspectId == a.id,
                            onSelected: (_) {
                              _pushUndo();
                              setState(() => _aspectId = a.id);
                            },
                          ),
                        ))
                    .toList(),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton.icon(onPressed: () { _pushUndo(); setState(() => _rotateQuarter = (_rotateQuarter + 3) % 4); }, icon: const Icon(Icons.rotate_left, color: Colors.white), label: const Text('Left', style: TextStyle(color: Colors.white))),
                TextButton.icon(onPressed: () { _pushUndo(); setState(() => _rotateQuarter = (_rotateQuarter + 1) % 4); }, icon: const Icon(Icons.rotate_right, color: Colors.white), label: const Text('Right', style: TextStyle(color: Colors.white))),
                TextButton.icon(onPressed: () { _pushUndo(); setState(() => _flipH = !_flipH); }, icon: const Icon(Icons.flip, color: Colors.white), label: const Text('Flip H', style: TextStyle(color: Colors.white))),
                TextButton.icon(onPressed: () { _pushUndo(); setState(() => _flipV = !_flipV); }, icon: const Icon(Icons.swap_vert, color: Colors.white), label: const Text('Flip V', style: TextStyle(color: Colors.white))),
              ],
            ),
          ],
        );

      case 'text':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                FilledButton.tonalIcon(onPressed: _addTextDialog, icon: const Icon(Icons.add), label: const Text('Add Text')),
                const Spacer(),
                if (_selectedTextIdx != null && _selectedTextIdx! < _texts.length)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    onPressed: () => setState(() {
                      _pushUndo();
                      _texts.removeAt(_selectedTextIdx!);
                      _selectedTextIdx = null;
                    }),
                  ),
              ],
            ),
            if (_selectedTextIdx != null && _selectedTextIdx! < _texts.length)
              _buildSliderRow('Size', _texts[_selectedTextIdx!].fontSize, 14, 48, (v) => setState(() => _texts[_selectedTextIdx!].fontSize = v)),
          ],
        );

      case 'stickers':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _stickersPalette.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () {
                    _pushUndo();
                    setState(() {
                      _stickers.add(OverlayStickerItem(emoji: _stickersPalette[i]));
                      _selectedStickerIdx = _stickers.length - 1;
                    });
                  },
                  child: Text(_stickersPalette[i], style: const TextStyle(fontSize: 30)),
                ),
              ),
            ),
            if (_selectedStickerIdx != null && _selectedStickerIdx! < _stickers.length)
              Row(
                children: [
                  Expanded(child: _buildSliderRow('Scale', _stickers[_selectedStickerIdx!].scale, 0.5, 2.2, (v) => setState(() => _stickers[_selectedStickerIdx!].scale = v))),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    onPressed: () => setState(() {
                      _pushUndo();
                      _stickers.removeAt(_selectedStickerIdx!);
                      _selectedStickerIdx = null;
                    }),
                  ),
                ],
              ),
          ],
        );

      case 'draw':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _colorsPalette
                          .map((c) => GestureDetector(
                                onTap: () => setState(() => _brushColor = c),
                                child: Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: c,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: _brushColor == c ? const Color(0xFF14B8A6) : Colors.white30, width: _brushColor == c ? 2.5 : 1),
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                ),
                TextButton(onPressed: () => setState(() { if (_strokes.isNotEmpty) _strokes.removeLast(); }), child: const Text('Undo', style: TextStyle(color: Colors.white))),
                TextButton(onPressed: () => setState(() => _strokes.clear()), child: const Text('Clear', style: TextStyle(color: Colors.redAccent))),
              ],
            ),
            _buildSliderRow('Width', _brushWidth, 2, 18, (v) => setState(() => _brushWidth = v)),
          ],
        );
    }
    return const SizedBox.shrink();
  }

  Widget _buildSliderRow(String label, double val, double min, double max, ValueChanged<double> onChanged) {
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12))),
          Expanded(
            child: Slider(
              value: val.clamp(min, max),
              min: min,
              max: max,
              activeColor: const Color(0xFF14B8A6),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  final List<DrawStroke> strokes;
  _StrokePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      if (s.points.length < 2) continue;
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path()..moveTo(s.points.first.dx * size.width, s.points.first.dy * size.height);
      for (final p in s.points.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter oldDelegate) => true;
}

class _GrainPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.08);
    for (var i = 0; i < 650; i++) {
      canvas.drawRect(
        Rect.fromLTWH(rng.nextDouble() * size.width, rng.nextDouble() * size.height, 1.4, 1.4),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GrainPainter oldDelegate) => false;
}
