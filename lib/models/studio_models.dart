import 'package:material_ui/material_ui.dart';

import 'gallery_models.dart';

/// Shared visual filter preset with both live Flutter ColorFilter matrix and FFmpeg filter string.
class StudioFilterPreset {
  final String id;
  final String name;
  final List<double>? matrix; // 4x5 ColorFilter matrix (null = Original)
  final String ffmpegFilter; // FFmpeg -vf segment (empty = none)
  final double brightness; // adjustment hint for pure-Dart preview/export
  final double contrast;
  final double saturation;
  final double warmth;

  const StudioFilterPreset({
    required this.id,
    required this.name,
    this.matrix,
    this.ffmpegFilter = '',
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.warmth = 0,
  });

  static const List<StudioFilterPreset> presets = [
    StudioFilterPreset(id: 'none', name: 'Original'),
    StudioFilterPreset(
      id: 'vivid',
      name: 'Vivid',
      ffmpegFilter: 'eq=saturation=1.45:contrast=1.12:brightness=0.03',
      saturation: 1.45,
      contrast: 1.12,
      brightness: 0.03,
      matrix: [
        1.25, -0.10, -0.05, 0, 6,
        -0.08, 1.22, -0.06, 0, 6,
        -0.05, -0.10, 1.25, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'sunset',
      name: 'Warm Sunset',
      ffmpegFilter: 'colorbalance=rs=0.14:gs=0.04:bs=-0.12,eq=saturation=1.22:contrast=1.08',
      warmth: 0.45,
      saturation: 1.22,
      contrast: 1.08,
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
      warmth: 0.35,
      brightness: 0.04,
      saturation: 1.18,
      matrix: [
        1.15, 0.06, 0, 0, 10,
        0.02, 1.08, 0, 0, 8,
        0, 0, 0.82, 0, -6,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'cinematic',
      name: 'Cinematic Teal',
      ffmpegFilter: 'colorbalance=rs=-0.08:gs=0.03:bs=0.12:rh=0.10:gh=0.02:bh=-0.06,eq=contrast=1.15:saturation=0.92',
      contrast: 1.15,
      saturation: 0.92,
      matrix: [
        0.96, 0.02, 0.08, 0, -4,
        0.02, 1.05, 0.06, 0, 2,
        0.06, 0.12, 1.10, 0, 6,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'vintage',
      name: 'Vintage Film',
      ffmpegFilter: 'colorchannelmixer=.9:.1:.1:0:.1:.85:.05:0:.1:.1:.7:0,eq=contrast=0.92:brightness=0.05:saturation=0.78',
      contrast: 0.92,
      brightness: 0.05,
      saturation: 0.78,
      matrix: [
        0.95, 0.12, 0.08, 0, 12,
        0.08, 0.90, 0.06, 0, 10,
        0.04, 0.08, 0.78, 0, 14,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'moody',
      name: 'Moody Dark',
      ffmpegFilter: 'eq=brightness=-0.08:contrast=1.24:saturation=0.72',
      brightness: -0.08,
      contrast: 1.24,
      saturation: 0.72,
      matrix: [
        1.05, 0.04, 0.02, 0, -18,
        0.03, 1.04, 0.02, 0, -16,
        0.02, 0.04, 1.06, 0, -12,
        0, 0, 0, 1, 0,
      ],
    ),
    StudioFilterPreset(
      id: 'pastel',
      name: 'Soft Pastel',
      ffmpegFilter: 'eq=brightness=0.08:contrast=0.88:saturation=0.86',
      brightness: 0.08,
      contrast: 0.88,
      saturation: 0.86,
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
      saturation: 0.0,
      contrast: 1.08,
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
      saturation: 0.0,
      contrast: 1.38,
      brightness: -0.06,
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
      warmth: -0.35,
      contrast: 1.08,
      saturation: 1.12,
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
      brightness: 0.06,
      contrast: 0.84,
      saturation: 0.80,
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
      saturation: 1.25,
      contrast: 1.08,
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
      saturation: 0.25,
      warmth: 0.65,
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
    StudioEffect(id: 'blur', name: 'Soft Glow', icon: Icons.blur_on, ffmpegFilter: 'boxblur=3:1'),
    StudioEffect(id: 'sharpen', name: 'Sharpen', icon: Icons.deblur, ffmpegFilter: 'unsharp=5:5:1.2:5:5:0.0'),
    StudioEffect(id: 'grain', name: 'Film Grain', icon: Icons.grain, ffmpegFilter: 'noise=alls=14:allf=t+u'),
    StudioEffect(id: 'vhs', name: 'VHS Retro', icon: Icons.tv, ffmpegFilter: 'eq=contrast=1.12:saturation=0.82,noise=alls=18:allf=t,vignette=PI/5'),
    StudioEffect(id: 'dream', name: 'Warm Dream', icon: Icons.wb_twilight, ffmpegFilter: 'colorbalance=rs=0.10:gs=0.04:bs=-0.06,boxblur=1:1'),
    StudioEffect(id: 'neon', name: 'Neon Edge', icon: Icons.bolt, ffmpegFilter: 'eq=contrast=1.35:saturation=1.6'),
    StudioEffect(id: 'mirror', name: 'Mirror', icon: Icons.flip, ffmpegFilter: 'hflip'),
  ];

  static StudioEffect byId(String id) =>
      effects.firstWhere((e) => e.id == id, orElse: () => effects.first);
}

class StudioTransition {
  final String id;
  final String name;
  final String xfadeName; // real FFmpeg xfade transition name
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
    StudioTransition(id: 'wipeleft', name: 'Wipe', xfadeName: 'wipeleft', icon: Icons.view_carousel_outlined),
    StudioTransition(id: 'circleopen', name: 'Iris Open', xfadeName: 'circleopen', icon: Icons.circle_outlined),
    StudioTransition(id: 'zoomin', name: 'Zoom In', xfadeName: 'zoomin', icon: Icons.zoom_in),
    StudioTransition(id: 'radial', name: 'Radial', xfadeName: 'radial', icon: Icons.radar),
  ];

  static StudioTransition byId(String id) =>
      transitions.firstWhere((t) => t.id == id, orElse: () => transitions.first);
}

class StudioAspect {
  final String id;
  final String label;
  final double? ratio; // null = Original
  final int outW;
  final int outH;

  const StudioAspect({
    required this.id,
    required this.label,
    required this.ratio,
    required this.outW,
    required this.outH,
  });

  static const List<StudioAspect> options = [
    StudioAspect(id: 'orig', label: 'Original', ratio: null, outW: 1080, outH: 1080),
    StudioAspect(id: '9_16', label: '9:16', ratio: 9 / 16, outW: 720, outH: 1280),
    StudioAspect(id: '16_9', label: '16:9', ratio: 16 / 9, outW: 1280, outH: 720),
    StudioAspect(id: '1_1', label: '1:1', ratio: 1.0, outW: 1080, outH: 1080),
    StudioAspect(id: '4_5', label: '4:5', ratio: 4 / 5, outW: 864, outH: 1080),
    StudioAspect(id: '3_4', label: '3:4', ratio: 3 / 4, outW: 810, outH: 1080),
  ];

  static StudioAspect byId(String id) =>
      options.firstWhere((a) => a.id == id, orElse: () => options[1]);
}

class OverlayTextItem {
  String text;
  double nx; // 0..1 normalized center X
  double ny; // 0..1 normalized center Y
  Color color;
  double fontSize;
  bool hasBackground;
  bool bold;

  OverlayTextItem({
    required this.text,
    this.nx = 0.5,
    this.ny = 0.8,
    this.color = Colors.white,
    this.fontSize = 24,
    this.hasBackground = true,
    this.bold = true,
  });

  OverlayTextItem copy() => OverlayTextItem(
        text: text,
        nx: nx,
        ny: ny,
        color: color,
        fontSize: fontSize,
        hasBackground: hasBackground,
        bold: bold,
      );
}

class OverlayStickerItem {
  String emoji;
  double nx;
  double ny;
  double scale;

  OverlayStickerItem({
    required this.emoji,
    this.nx = 0.5,
    this.ny = 0.5,
    this.scale = 1.0,
  });

  OverlayStickerItem copy() => OverlayStickerItem(emoji: emoji, nx: nx, ny: ny, scale: scale);
}

class DrawStroke {
  final List<Offset> points; // normalized 0..1
  final Color color;
  final double strokeWidth;

  DrawStroke({required this.points, required this.color, required this.strokeWidth});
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
  int rotateQuarter; // 0,1,2,3
  bool flipH;
  String transitionId; // transition leading INTO this clip (index > 0)
  double transitionDurationSec;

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
      );
}

class StudioTemplate {
  final String id;
  final String title;
  final String category; // Reels | Travel | Memories | Fast Cuts | Aesthetic
  final String subtitle;
  final String aspectId;
  final String filterId;
  final String effectId;
  final String transitionId;
  final double clipDurationSec;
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
      subtitle: 'Cinematic Teal · Slide Left · 2.5s pacing',
      aspectId: '9_16',
      filterId: 'cinematic',
      effectId: 'vignette',
      transitionId: 'slideleft',
      clipDurationSec: 2.5,
      minClips: 2,
      defaultText: 'TRAVEL DIARIES',
      colorA: Color(0xFF0F4C5C),
      colorB: Color(0xFF2C7A7B),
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
      minClips: 3,
      defaultText: 'BEST MOMENTS',
      colorA: Color(0xFF9A3412),
      colorB: Color(0xFFEA580C),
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
      minClips: 2,
      defaultText: 'Golden Days',
      colorA: Color(0xFF92400E),
      colorB: Color(0xFFD97706),
    ),
    StudioTemplate(
      id: 'cinema_montage',
      title: 'Cinema Montage',
      category: 'Reels',
      subtitle: 'Moody Dark · Dissolve · 16:9 widescreen',
      aspectId: '16_9',
      filterId: 'moody',
      effectId: 'vignette',
      transitionId: 'fade',
      clipDurationSec: 3.0,
      minClips: 2,
      defaultText: 'A SHORT FILM',
      colorA: Color(0xFF1F2937),
      colorB: Color(0xFF374151),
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
      colorA: Color(0xFF4C1D95),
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
      subtitle: 'Retro Fade · Wipe · Square 1:1',
      aspectId: '1_1',
      filterId: 'retro',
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
      subtitle: 'Soft Pastel · Dissolve · Calm 9:16',
      aspectId: '9_16',
      filterId: 'pastel',
      effectId: 'dream',
      transitionId: 'fade',
      clipDurationSec: 2.8,
      minClips: 2,
      defaultText: 'JUST VIBES',
      colorA: Color(0xFF475569),
      colorB: Color(0xFF94A3B8),
    ),
    StudioTemplate(
      id: 'noir_story',
      title: 'Noir Story',
      category: 'Aesthetic',
      subtitle: 'B&W Noir · Fade Black · Dramatic',
      aspectId: '16_9',
      filterId: 'noir',
      effectId: 'vignette',
      transitionId: 'fadeblack',
      clipDurationSec: 3.2,
      minClips: 2,
      defaultText: 'CHAPTER ONE',
      colorA: Color(0xFF111827),
      colorB: Color(0xFF4B5563),
    ),
    StudioTemplate(
      id: 'daily_vlog',
      title: 'Daily Vlog',
      category: 'Reels',
      subtitle: 'Crisp Cool · Slide Right · 2.0s cuts',
      aspectId: '9_16',
      filterId: 'cool',
      effectId: 'sharpen',
      transitionId: 'slideright',
      clipDurationSec: 2.0,
      minClips: 2,
      defaultText: 'A DAY IN MY LIFE',
      colorA: Color(0xFF1D4ED8),
      colorB: Color(0xFF0284C7),
    ),
  ];
}
