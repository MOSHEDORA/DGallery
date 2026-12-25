import 'package:material_ui/material_ui.dart';

import 'gallery_models.dart';

enum TextFontStyle { modern, serif, mono, italic, outline }

enum ClipMotion { none, zoomIn, zoomOut, panLeft, panRight }

enum ExportQuality {
  sd480('480p Fast', 480),
  hd720('720p HD', 720),
  fhd1080('1080p Full HD', 1080);

  final String label;
  final int shortEdge;
  const ExportQuality(this.label, this.shortEdge);
}

enum BrushStyle { solid, glow, highlighter }

class StudioFilterPreset {
  final String id;
  final String name;
  final List<double>? matrix;
  final String ffmpegFilter;

  const StudioFilterPreset({
    required this.id,
    required this.name,
    this.matrix,
    this.ffmpegFilter = '',
  });

  static const List<StudioFilterPreset> presets = [
    StudioFilterPreset(id: 'none', name: 'Original'),
    StudioFilterPreset(
      id: 'vivid',
      name: 'Vivid',
      ffmpegFilter: 'eq=saturation=1.45:contrast=1.12:brightness=0.03',
      matrix: [
        1.25, -0.10, -0.05, 0, 6,
        -0.08, 1.22, -0.06, 0, 6,
        -0.05, -0.10, 1.25, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'teal_orange',
      name: 'Teal & Orange',
      ffmpegFilter: 'colorbalance=rs=-0.12:gs=0.02:bs=0.16:rh=0.18:gh=0.06:bh=-0.12,eq=contrast=1.18:saturation=1.22',
      matrix: [
        1.14, 0.04, -0.04, 0, 8,
        0.02, 1.04, 0.04, 0, 2,
        -0.06, 0.12, 1.18, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'sunset',
      name: 'Warm Sunset',
      ffmpegFilter: 'colorbalance=rs=0.14:gs=0.04:bs=-0.12,eq=saturation=1.22:contrast=1.08',
      matrix: [
        1.18, 0.05, 0, 0, 12,
        0, 1.04, 0, 0, 4,
        0, 0, 0.85, 0, -8,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'golden',
      name: 'Golden Hour',
      ffmpegFilter: 'colorbalance=rs=0.12:gs=0.08:bs=-0.10,eq=brightness=0.04:saturation=1.18',
      matrix: [
        1.15, 0.06, 0, 0, 10,
        0.02, 1.08, 0, 0, 8,
        0, 0, 0.82, 0, -6,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'cinematic',
      name: 'Cinematic',
      ffmpegFilter: 'colorbalance=rs=-0.08:gs=0.03:bs=0.12:rh=0.10:gh=0.02:bh=-0.06,eq=contrast=1.15:saturation=0.92',
      matrix: [
        0.96, 0.02, 0.08, 0, -4,
        0.02, 1.05, 0.06, 0, 2,
        0.06, 0.12, 1.10, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'cyber',
      name: 'Cyberpunk',
      ffmpegFilter: 'colorbalance=rs=0.16:gs=-0.08:bs=0.22,eq=contrast=1.25:saturation=1.5',
      matrix: [
        1.22, 0.0, 0.12, 0, 8,
        -0.06, 0.92, 0.10, 0, -4,
        0.10, 0.04, 1.32, 0, 14,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'vintage',
      name: 'Vintage Film',
      ffmpegFilter: 'colorchannelmixer=.9:.1:.1:0:.1:.85:.05:0:.1:.1:.7:0,eq=contrast=0.92:brightness=0.05:saturation=0.78',
      matrix: [
        0.95, 0.12, 0.08, 0, 12,
        0.08, 0.90, 0.06, 0, 10,
        0.04, 0.08, 0.78, 0, 14,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'matte',
      name: 'Warm Matte',
      ffmpegFilter: 'eq=contrast=0.88:brightness=0.06:saturation=0.85,colorbalance=rs=0.08:gs=0.04:bs=-0.04',
      matrix: [
        0.94, 0.06, 0.02, 0, 18,
        0.04, 0.92, 0.02, 0, 15,
        0.02, 0.04, 0.86, 0, 16,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'moody',
      name: 'Moody Dark',
      ffmpegFilter: 'eq=brightness=-0.08:contrast=1.24:saturation=0.72',
      matrix: [
        1.05, 0.04, 0.02, 0, -18,
        0.03, 1.04, 0.02, 0, -16,
        0.02, 0.04, 1.06, 0, -12,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'dreamy',
      name: 'Dreamy Pink',
      ffmpegFilter: 'colorbalance=rs=0.14:gs=-0.02:bs=0.08,eq=brightness=0.06:saturation=0.95',
      matrix: [
        1.10, 0.04, 0.06, 0, 16,
        0.02, 0.95, 0.04, 0, 8,
        0.06, 0.04, 1.08, 0, 14,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'pastel',
      name: 'Soft Pastel',
      ffmpegFilter: 'eq=brightness=0.08:contrast=0.88:saturation=0.86',
      matrix: [
        0.94, 0.08, 0.04, 0, 18,
        0.04, 0.94, 0.06, 0, 18,
        0.06, 0.04, 0.98, 0, 22,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'bw',
      name: 'B&W Classic',
      ffmpegFilter: 'hue=s=0,eq=contrast=1.08',
      matrix: [
        0.299, 0.587, 0.114, 0, 0,
        0.299, 0.587, 0.114, 0, 0,
        0.299, 0.587, 0.114, 0, 0,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'noir',
      name: 'Noir',
      ffmpegFilter: 'hue=s=0,eq=contrast=1.38:brightness=-0.06',
      matrix: [
        0.40, 0.72, 0.16, 0, -28,
        0.40, 0.72, 0.16, 0, -28,
        0.40, 0.72, 0.16, 0, -28,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'cool',
      name: 'Crisp Cool',
      ffmpegFilter: 'colorbalance=rs=-0.08:gs=0.02:bs=0.14,eq=contrast=1.08:saturation=1.12',
      matrix: [
        0.92, 0, 0.04, 0, -4,
        0, 1.02, 0.04, 0, 2,
        0.04, 0.06, 1.18, 0, 10,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'retro',
      name: 'Retro Fade',
      ffmpegFilter: 'eq=brightness=0.06:contrast=0.84:saturation=0.80,colorbalance=rs=0.06:bs=0.06',
      matrix: [
        0.90, 0.08, 0.05, 0, 22,
        0.04, 0.88, 0.05, 0, 18,
        0.06, 0.06, 0.88, 0, 24,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'emerald',
      name: 'Emerald Pop',
      ffmpegFilter: 'colorbalance=rs=-0.04:gs=0.10:bs=0.02,eq=saturation=1.25:contrast=1.08',
      matrix: [
        0.95, 0.04, 0, 0, -2,
        0.04, 1.18, 0.02, 0, 6,
        0, 0.08, 1.04, 0, 2,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'sepia',
      name: 'Sepia',
      ffmpegFilter: 'colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131:0',
      matrix: [
        0.393, 0.769, 0.189, 0, 0,
        0.349, 0.686, 0.168, 0, 0,
        0.272, 0.534, 0.131, 0, 0,
        0, 0, 0, 1, 0,
      ],
    ),
  ];

  static StudioFilterPreset byId(String id) =>
      presets.firstWhere((p) => p.id == id, orElse: () => presets.first);

  /// Blends this preset's matrix smoothly with identity by [intensity] (0..1).
  List<double> blendedMatrix(double intensity) {
    final t = intensity.clamp(0.0, 1.0);
    if (matrix == null || t <= 0.001) {
      return const [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
    }
    const id = [1.0, 0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 0, 1.0, 0];
    return [for (var i = 0; i < 20; i++) id[i] + (matrix![i] - id[i]) * t];
  }
}

class StudioEffect {
  final String id;
  final String name;
  final IconData icon;
  final String ffmpegFilter;

  const StudioEffect({
    required this.id,
    required this.name,
    required this.icon,
    this.ffmpegFilter = '',
  });

  static const List<StudioEffect> effects = [
    StudioEffect(id: 'none', name: 'None', icon: Icons.block),
    StudioEffect(id: 'vignette', name: 'Vignette', icon: Icons.vignette, ffmpegFilter: 'vignette=PI/4'),
    StudioEffect(id: 'cinema_bars', name: 'Cinema Bars', icon: Icons.width_full_outlined, ffmpegFilter: 'drawbox=y=0:w=iw:h=ih*0.10:color=black@1:t=fill,drawbox=y=ih*0.90:w=iw:h=ih*0.10:color=black@1:t=fill'),
    StudioEffect(id: 'blur', name: 'Soft Glow', icon: Icons.blur_on, ffmpegFilter: 'boxblur=3:1'),
    StudioEffect(id: 'sharpen', name: 'Sharpen', icon: Icons.deblur, ffmpegFilter: 'unsharp=5:5:1.2:5:5:0.0'),
    StudioEffect(id: 'grain', name: 'Film Grain', icon: Icons.grain, ffmpegFilter: 'noise=alls=14:allf=t+u'),
    StudioEffect(id: 'vhs', name: 'VHS Retro', icon: Icons.tv, ffmpegFilter: 'eq=contrast=1.12:saturation=0.82,noise=alls=18:allf=t,vignette=PI/5'),
    StudioEffect(id: 'glitch', name: 'RGB Glitch', icon: Icons.electric_bolt, ffmpegFilter: 'rgbashift=rh=-4:bh=4'),
    StudioEffect(id: 'dream', name: 'Warm Dream', icon: Icons.wb_twilight, ffmpegFilter: 'colorbalance=rs=0.10:gs=0.04:bs=-0.06,boxblur=1:1'),
    StudioEffect(id: 'neon', name: 'Neon Pop', icon: Icons.bolt, ffmpegFilter: 'eq=contrast=1.35:saturation=1.65'),
    StudioEffect(id: 'duotone', name: 'Duotone', icon: Icons.contrast, ffmpegFilter: 'hue=s=0,colorbalance=rs=-0.15:gs=0.06:bs=0.22'),
    StudioEffect(id: 'mirror', name: 'Mirror', icon: Icons.flip, ffmpegFilter: 'hflip'),
  ];

  static StudioEffect byId(String id) =>
      effects.firstWhere((e) => e.id == id, orElse: () => effects.first);
}

class StudioTransition {
  final String id;
  final String name;
  final String xfadeName;
  final IconData icon;

  const StudioTransition({
    required this.id,
    required this.name,
    required this.xfadeName,
    required this.icon,
  });

  static const List<StudioTransition> transitions = [
    StudioTransition(id: 'cut', name: 'Cut', xfadeName: '', icon: Icons.content_cut),
    StudioTransition(id: 'fade', name: 'Dissolve', xfadeName: 'fade', icon: Icons.gradient),
    StudioTransition(id: 'fadeblack', name: 'Fade Black', xfadeName: 'fadeblack', icon: Icons.brightness_2_outlined),
    StudioTransition(id: 'fadewhite', name: 'Flash White', xfadeName: 'fadewhite', icon: Icons.flash_on),
    StudioTransition(id: 'slideleft', name: 'Slide Left', xfadeName: 'slideleft', icon: Icons.arrow_back),
    StudioTransition(id: 'slideright', name: 'Slide Right', xfadeName: 'slideright', icon: Icons.arrow_forward),
    StudioTransition(id: 'wipeleft', name: 'Wipe Left', xfadeName: 'wipeleft', icon: Icons.view_carousel_outlined),
    StudioTransition(id: 'circleopen', name: 'Iris Open', xfadeName: 'circleopen', icon: Icons.circle_outlined),
    StudioTransition(id: 'circleclose', name: 'Iris Close', xfadeName: 'circleclose', icon: Icons.adjust),
    StudioTransition(id: 'zoomin', name: 'Zoom In', xfadeName: 'zoomin', icon: Icons.zoom_in),
    StudioTransition(id: 'pixelize', name: 'Pixelize', xfadeName: 'pixelize', icon: Icons.grid_on),
    StudioTransition(id: 'radial', name: 'Radial', xfadeName: 'radial', icon: Icons.radar),
  ];

  static StudioTransition byId(String id) =>
      transitions.firstWhere((t) => t.id == id, orElse: () => transitions.first);
}

class StudioAspect {
  final String id;
  final String label;
  final double? ratio;

  const StudioAspect({required this.id, required this.label, required this.ratio});

  (int, int) dimensionsFor(ExportQuality q) {
    final s = q.shortEdge;
    switch (id) {
      case '9_16':
        return (s, ((s * 16) ~/ 9) & ~1);
      case '16_9':
        return (((s * 16) ~/ 9) & ~1, s);
      case '4_5':
        return (s, ((s * 5) ~/ 4) & ~1);
      case '3_4':
        return (s, ((s * 4) ~/ 3) & ~1);
      case '2_3':
        return (s, ((s * 3) ~/ 2) & ~1);
      default:
        return (s, s);
    }
  }

  static const List<StudioAspect> options = [
    StudioAspect(id: 'orig', label: 'Original', ratio: null),
    StudioAspect(id: '9_16', label: '9:16', ratio: 9 / 16),
    StudioAspect(id: '16_9', label: '16:9', ratio: 16 / 9),
    StudioAspect(id: '1_1', label: '1:1', ratio: 1.0),
    StudioAspect(id: '4_5', label: '4:5', ratio: 4 / 5),
    StudioAspect(id: '3_4', label: '3:4', ratio: 3 / 4),
    StudioAspect(id: '2_3', label: '2:3', ratio: 2 / 3),
  ];

  static StudioAspect byId(String id) =>
      options.firstWhere((a) => a.id == id, orElse: () => options[1]);
}

class OverlayTextItem {
  String text;
  double nx;
  double ny;
  Color color;
  Color bgColor;
  double fontSize;
  double rotation; // radians
  bool hasBackground;
  TextFontStyle fontStyle;

  OverlayTextItem({
    required this.text,
    this.nx = 0.5,
    this.ny = 0.8,
    this.color = Colors.white,
    this.bgColor = Colors.black,
    this.fontSize = 24,
    this.rotation = 0.0,
    this.hasBackground = true,
    this.fontStyle = TextFontStyle.modern,
  });

  TextStyle toTextStyle() {
    switch (fontStyle) {
      case TextFontStyle.serif:
        return TextStyle(fontFamily: 'serif', color: color, fontSize: fontSize, fontWeight: FontWeight.w700);
      case TextFontStyle.mono:
        return TextStyle(fontFamily: 'monospace', color: color, fontSize: fontSize, fontWeight: FontWeight.w700, letterSpacing: 1.2);
      case TextFontStyle.italic:
        return TextStyle(fontStyle: FontStyle.italic, color: color, fontSize: fontSize, fontWeight: FontWeight.w600);
      case TextFontStyle.outline:
        return TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          shadows: [
            Shadow(color: color.withValues(alpha: 0.85), blurRadius: 12),
            const Shadow(color: Colors.black, offset: Offset(1.5, 1.5), blurRadius: 3),
          ],
        );
      case TextFontStyle.modern:
        return TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
        );
    }
  }

  OverlayTextItem copy() => OverlayTextItem(
        text: text,
        nx: nx,
        ny: ny,
        color: color,
        bgColor: bgColor,
        fontSize: fontSize,
        rotation: rotation,
        hasBackground: hasBackground,
        fontStyle: fontStyle,
      );
}

class OverlayStickerItem {
  String label; // emoji or graphic stamp text
  bool isStamp;
  double nx;
  double ny;
  double scale;

  OverlayStickerItem({
    required this.label,
    this.isStamp = false,
    this.nx = 0.5,
    this.ny = 0.5,
    this.scale = 1.0,
  });

  OverlayStickerItem copy() => OverlayStickerItem(
        label: label,
        isStamp: isStamp,
        nx: nx,
        ny: ny,
        scale: scale,
      );
}

class DrawStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;
  final BrushStyle style;

  DrawStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
    this.style = BrushStyle.solid,
  });
}

class TimedCaption {
  final String id;
  String text;
  double startSec;
  double endSec;
  Color color;

  TimedCaption({
    required this.id,
    required this.text,
    required this.startSec,
    required this.endSec,
    this.color = Colors.white,
  });
}

class TimelineClip {
  final String id;
  final GalleryMedia media;
  double startSec;
  double endSec;
  double sourceDurationSec;
  double speed;
  bool muted;
  bool reversed;
  int rotateQuarter;
  bool flipH;
  String transitionId;
  double transitionDurationSec;
  ClipMotion motion;

  TimelineClip({
    required this.id,
    required this.media,
    required this.startSec,
    required this.endSec,
    required this.sourceDurationSec,
    this.speed = 1.0,
    this.muted = false,
    this.reversed = false,
    this.rotateQuarter = 0,
    this.flipH = false,
    this.transitionId = 'cut',
    this.transitionDurationSec = 0.5,
    this.motion = ClipMotion.none,
  });

  double get trimmedDuration => (endSec - startSec).clamp(0.3, 600.0);
  double get outputDuration => (trimmedDuration / speed).clamp(0.25, 600.0);

  TimelineClip clone() => TimelineClip(
        id: 'clip_${DateTime.now().microsecondsSinceEpoch}_${id.hashCode}',
        media: media,
        startSec: startSec,
        endSec: endSec,
        sourceDurationSec: sourceDurationSec,
        speed: speed,
        muted: muted,
        reversed: reversed,
        rotateQuarter: rotateQuarter,
        flipH: flipH,
        transitionId: transitionId,
        transitionDurationSec: transitionDurationSec,
        motion: motion,
      );
}

class StudioTemplate {
  final String id;
  final String title;
  final String category;
  final String subtitle;
  final String aspectId;
  final String filterId;
  final String effectId;
  final String transitionId;
  final double clipDurationSec;
  final ClipMotion motion;
  final bool blurBackground;
  final int minClips;
  final String? defaultText;
  final Color colorA;
  final Color colorB;

  const StudioTemplate({
    required this.id,
    required this.title,
    required this.category,
    required this.subtitle,
    required this.aspectId,
    required this.filterId,
    required this.effectId,
    required this.transitionId,
    required this.clipDurationSec,
    this.motion = ClipMotion.zoomIn,
    this.blurBackground = true,
    required this.minClips,
    this.defaultText,
    required this.colorA,
    required this.colorB,
  });

  static const List<StudioTemplate> templates = [
    StudioTemplate(
      id: 'travel_reel',
      title: 'Travel Reel',
      category: 'Travel',
      subtitle: 'Teal & Orange · Slide Left · Blur BG · Zoom',
      aspectId: '9_16',
      filterId: 'teal_orange',
      effectId: 'vignette',
      transitionId: 'slideleft',
      clipDurationSec: 2.5,
      motion: ClipMotion.zoomIn,
      minClips: 2,
      defaultText: 'TRAVEL DIARIES',
      colorA: Color(0xFF0F4C5C),
      colorB: Color(0xFFEA580C),
    ),
    StudioTemplate(
      id: 'fast_beat',
      title: 'Fast Beat Cut',
      category: 'Fast Cuts',
      subtitle: 'Vivid · Zoom In · 1.2s energetic cuts',
      aspectId: '9_16',
      filterId: 'vivid',
      effectId: 'sharpen',
      transitionId: 'zoomin',
      clipDurationSec: 1.2,
      motion: ClipMotion.zoomIn,
      minClips: 3,
      defaultText: 'BEST MOMENTS',
      colorA: Color(0xFF9A3412),
      colorB: Color(0xFFF59E0B),
    ),
    StudioTemplate(
      id: 'neon_night',
      title: 'Neon Nightlife',
      category: 'Reels',
      subtitle: 'Cyberpunk · RGB Glitch · Pixelize',
      aspectId: '9_16',
      filterId: 'cyber',
      effectId: 'glitch',
      transitionId: 'pixelize',
      clipDurationSec: 1.6,
      motion: ClipMotion.panLeft,
      minClips: 2,
      defaultText: 'NIGHT VIBES',
      colorA: Color(0xFF4C1D95),
      colorB: Color(0xFF0284C7),
    ),
    StudioTemplate(
      id: 'golden_memories',
      title: 'Golden Memories',
      category: 'Memories',
      subtitle: 'Golden Hour · Flash White · Warm Dream',
      aspectId: '4_5',
      filterId: 'golden',
      effectId: 'dream',
      transitionId: 'fadewhite',
      clipDurationSec: 2.5,
      motion: ClipMotion.zoomOut,
      minClips: 2,
      defaultText: 'Golden Days',
      colorA: Color(0xFF92400E),
      colorB: Color(0xFFD97706),
    ),
    StudioTemplate(
      id: 'cinema_montage',
      title: 'Cinema Montage',
      category: 'Reels',
      subtitle: 'Moody · 2.39:1 Cinema Bars · Dissolve',
      aspectId: '16_9',
      filterId: 'moody',
      effectId: 'cinema_bars',
      transitionId: 'fade',
      clipDurationSec: 3.0,
      motion: ClipMotion.panRight,
      blurBackground: false,
      minClips: 2,
      defaultText: 'A SHORT FILM',
      colorA: Color(0xFF1F2937),
      colorB: Color(0xFF4B5563),
    ),
    StudioTemplate(
      id: 'retro_vhs',
      title: 'Retro VHS Diary',
      category: 'Aesthetic',
      subtitle: 'Vintage Film · VHS Grain · Fade Black',
      aspectId: '9_16',
      filterId: 'vintage',
      effectId: 'vhs',
      transitionId: 'fadeblack',
      clipDurationSec: 2.2,
      minClips: 2,
      defaultText: 'REC ● 1998',
      colorA: Color(0xFF3B0764),
      colorB: Color(0xFF6D28D9),
    ),
    StudioTemplate(
      id: 'birthday_bash',
      title: 'Birthday Highlight',
      category: 'Memories',
      subtitle: 'Vivid · Iris Open · Festive reel',
      aspectId: '9_16',
      filterId: 'vivid',
      effectId: 'none',
      transitionId: 'circleopen',
      clipDurationSec: 2.0,
      minClips: 2,
      defaultText: 'Happy Birthday 🎉',
      colorA: Color(0xFF9D174D),
      colorB: Color(0xFFDB2777),
    ),
    StudioTemplate(
      id: 'friends_throwback',
      title: 'Friends Throwback',
      category: 'Memories',
      subtitle: 'Warm Matte · Wipe Left · Square 1:1',
      aspectId: '1_1',
      filterId: 'matte',
      effectId: 'grain',
      transitionId: 'wipeleft',
      clipDurationSec: 2.0,
      minClips: 2,
      defaultText: 'GOOD TIMES',
      colorA: Color(0xFF115E59),
      colorB: Color(0xFF0D9488),
    ),
    StudioTemplate(
      id: 'solo_aesthetic',
      title: 'Solo Aesthetic',
      category: 'Aesthetic',
      subtitle: 'Dreamy Pink · Dissolve · Calm 9:16',
      aspectId: '9_16',
      filterId: 'dreamy',
      effectId: 'dream',
      transitionId: 'fade',
      clipDurationSec: 2.8,
      motion: ClipMotion.zoomOut,
      minClips: 2,
      defaultText: 'JUST VIBES',
      colorA: Color(0xFF831843),
      colorB: Color(0xFFF472B6),
    ),
    StudioTemplate(
      id: 'noir_story',
      title: 'Noir Story',
      category: 'Aesthetic',
      subtitle: 'B&W Noir · Cinema Bars · Fade Black',
      aspectId: '16_9',
      filterId: 'noir',
      effectId: 'cinema_bars',
      transitionId: 'fadeblack',
      clipDurationSec: 3.2,
      blurBackground: false,
      minClips: 2,
      defaultText: 'CHAPTER ONE',
      colorA: Color(0xFF111827),
      colorB: Color(0xFF374151),
    ),
    StudioTemplate(
      id: 'slowmo_cinema',
      title: 'Slow-Mo Vibe',
      category: 'Travel',
      subtitle: 'Crisp Cool · Iris Close · 2.6s smooth',
      aspectId: '9_16',
      filterId: 'cool',
      effectId: 'vignette',
      transitionId: 'circleclose',
      clipDurationSec: 2.6,
      minClips: 2,
      defaultText: 'SLOW DOWN',
      colorA: Color(0xFF1E3A8A),
      colorB: Color(0xFF0EA5E9),
    ),
    StudioTemplate(
      id: 'daily_vlog',
      title: 'Daily Vlog',
      category: 'Reels',
      subtitle: 'Emerald Pop · Slide Right · 2.0s cuts',
      aspectId: '9_16',
      filterId: 'emerald',
      effectId: 'sharpen',
      transitionId: 'slideright',
      clipDurationSec: 2.0,
      minClips: 2,
      defaultText: 'A DAY IN MY LIFE',
      colorA: Color(0xFF065F46),
      colorB: Color(0xFF10B981),
    ),
  ];
}
