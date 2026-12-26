import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../models/gallery_models.dart';
import '../models/studio_models.dart';
import 'local_llm_service.dart';

/// Real editing DNA extracted from a reference video (or synthesized from a text prompt).
class ReferenceStyleProfile {
  final String sourceLabel;
  final double durationSec;
  final int width;
  final int height;
  final String aspectId;
  final List<double> cutTimestamps;
  final List<double> segmentDurations;
  final double avgClipDurationSec;
  final String pacingLabel;
  final double brightness; // -0.3 .. 0.3
  final double contrast; // 0.75 .. 1.45
  final double saturation; // 0.0 .. 1.65
  final double warmth; // -1.0 .. 1.0 (R - B)
  final double vignetteStrength; // 0.0 .. 1.0
  final bool hasLetterbox;
  final bool isMonochrome;
  final String filterId;
  final double filterIntensity;
  final String effectId;
  final String transitionId;
  final double transitionDurationSec;
  final ClipMotion motion;
  final bool blurBackground;
  final double speedHint;
  final bool hasAudioTrack;
  final String? extractedAudioPath;
  final String? suggestedTitle;
  final String summary;

  const ReferenceStyleProfile({
    required this.sourceLabel,
    required this.durationSec,
    required this.width,
    required this.height,
    required this.aspectId,
    required this.cutTimestamps,
    required this.segmentDurations,
    required this.avgClipDurationSec,
    required this.pacingLabel,
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.warmth,
    required this.vignetteStrength,
    required this.hasLetterbox,
    required this.isMonochrome,
    required this.filterId,
    required this.filterIntensity,
    required this.effectId,
    required this.transitionId,
    required this.transitionDurationSec,
    required this.motion,
    required this.blurBackground,
    required this.speedHint,
    required this.hasAudioTrack,
    this.extractedAudioPath,
    this.suggestedTitle,
    required this.summary,
  });

  String get aspectLabel => StudioAspect.byId(aspectId).label;
  String get filterName => StudioFilterPreset.byId(filterId).name;
  String get effectName => StudioEffect.byId(effectId).name;
  String get transitionName => StudioTransition.byId(transitionId).name;
}

class AiEditedProject {
  final List<TimelineClip> clips;
  final ReferenceStyleProfile style;
  final String titleOverlay;
  final List<TimedCaption> captions;
  final String? musicPath;
  final String? musicName;

  const AiEditedProject({
    required this.clips,
    required this.style,
    required this.titleOverlay,
    required this.captions,
    this.musicPath,
    this.musicName,
  });
}

class VisualFrameMetrics {
  final double brightness; // -0.35 .. +0.35
  final double contrast; // 0.7 .. 1.5
  final double saturation; // 0.0 .. 1.7
  final double warmth; // -1.0 .. +1.0
  final double vignetteStrength; // 0.0 .. 1.0
  final bool hasLetterbox;
  final bool isMonochrome;

  const VisualFrameMetrics({
    required this.brightness,
    required this.contrast,
    required this.saturation,
    required this.warmth,
    required this.vignetteStrength,
    required this.hasLetterbox,
    required this.isMonochrome,
  });
}

/// On-device AI Style Clone & Prompt Auto-Edit engine powered by FFmpeg,
/// FFprobe, pixel-level color/lighting analysis, and optional local GGUF LLM.
class AiStyleCloneService {
  /// Parses real `pts_time:` cut timestamps from FFmpeg `showinfo` log output.
  static List<double> parseSceneCutTimestamps(String log, {double minGapSec = 0.45}) {
    final re = RegExp(r'pts_time:\s*([0-9]+(?:\.[0-9]+)?)');
    final raw = <double>[];
    for (final m in re.allMatches(log)) {
      final t = double.tryParse(m.group(1) ?? '');
      if (t != null && t > 0.25) raw.add(t);
    }
    raw.sort();
    final filtered = <double>[];
    for (final t in raw) {
      if (filtered.isEmpty || (t - filtered.last) >= minGapSec) {
        filtered.add(t);
      }
    }
    return filtered;
  }

  /// Computes closest matching filter, effect, transition, and pacing from measured frame stats.
  static ({
    String filterId,
    double filterIntensity,
    String effectId,
    String transitionId,
    double transitionDurationSec,
    ClipMotion motion,
    String pacingLabel,
    double avgClipDur,
  }) classifyStyleFromMetrics({
    required VisualFrameMetrics metrics,
    required List<double> segmentDurations,
  }) {
    final avgDur = segmentDurations.isEmpty
        ? 2.2
        : (segmentDurations.reduce((a, b) => a + b) / segmentDurations.length)
            .clamp(0.7, 5.0);

    final pacingLabel = avgDur <= 1.35
        ? 'Fast Beat Cut'
        : avgDur <= 2.15
            ? 'Dynamic Reel'
            : avgDur <= 3.0
                ? 'Balanced Story'
                : 'Slow Cinematic';

    // Match filter preset from real measured color DNA
    String filterId = 'none';
    double filterIntensity = 0.85;
    if (metrics.isMonochrome) {
      filterId = metrics.contrast > 1.18 ? 'noir' : 'bw';
      filterIntensity = 1.0;
    } else if (metrics.saturation > 1.28 && metrics.warmth < -0.05) {
      filterId = 'cyber';
      filterIntensity = 0.9;
    } else if (metrics.brightness < -0.08 && metrics.contrast > 1.1) {
      filterId = 'moody';
      filterIntensity = 0.92;
    } else if (metrics.warmth > 0.14 && metrics.brightness >= 0.0) {
      filterId = metrics.saturation > 1.1 ? 'golden' : 'sunset';
      filterIntensity = 0.9;
    } else if (metrics.warmth > 0.06 && metrics.contrast < 0.98) {
      filterId = 'vintage';
      filterIntensity = 0.88;
    } else if (metrics.warmth < -0.08 && metrics.contrast >= 1.02) {
      filterId = metrics.saturation > 1.05 ? 'teal_orange' : 'cool';
      filterIntensity = 0.9;
    } else if (metrics.saturation > 1.18) {
      filterId = 'vivid';
      filterIntensity = 0.82;
    } else if (metrics.saturation < 0.82 && metrics.brightness >= 0.02) {
      filterId = 'matte';
      filterIntensity = 0.85;
    } else if (metrics.contrast > 1.12) {
      filterId = 'cinematic';
      filterIntensity = 0.85;
    } else if (metrics.warmth < -0.02) {
      filterId = 'emerald';
      filterIntensity = 0.72;
    }

    // Match visual effect
    String effectId = 'none';
    if (metrics.hasLetterbox) {
      effectId = 'cinema_bars';
    } else if (metrics.isMonochrome && metrics.vignetteStrength > 0.22) {
      effectId = 'vignette';
    } else if (filterId == 'cyber') {
      effectId = 'glitch';
    } else if (metrics.vignetteStrength > 0.26) {
      effectId = 'vignette';
    } else if (filterId == 'vintage') {
      effectId = 'vhs';
    } else if (filterId == 'golden' || filterId == 'dreamy') {
      effectId = 'dream';
    } else if (metrics.saturation > 1.32 && metrics.contrast > 1.2) {
      effectId = 'neon';
    } else if (metrics.contrast > 1.15 && avgDur <= 1.8) {
      effectId = 'sharpen';
    }

    // Match transition style & duration from pacing + brightness
    String transitionId;
    double transitionDuration;
    ClipMotion motion;
    if (avgDur <= 1.25) {
      transitionId = filterId == 'cyber' ? 'pixelize' : 'zoomin';
      transitionDuration = 0.28;
      motion = ClipMotion.zoomIn;
    } else if (avgDur <= 1.95) {
      transitionId = filterId == 'teal_orange' ? 'slideleft' : 'wipeleft';
      transitionDuration = 0.38;
      motion = ClipMotion.panLeft;
    } else if (metrics.isMonochrome || metrics.brightness < -0.06) {
      transitionId = 'fadeblack';
      transitionDuration = 0.65;
      motion = ClipMotion.zoomOut;
    } else if (filterId == 'golden' || filterId == 'sunset') {
      transitionId = 'fadewhite';
      transitionDuration = 0.55;
      motion = ClipMotion.zoomIn;
    } else {
      transitionId = 'fade';
      transitionDuration = 0.55;
      motion = ClipMotion.panRight;
    }

    return (
      filterId: filterId,
      filterIntensity: filterIntensity,
      effectId: effectId,
      transitionId: transitionId,
      transitionDurationSec: transitionDuration,
      motion: motion,
      pacingLabel: pacingLabel,
      avgClipDur: avgDur,
    );
  }

  /// Picks nearest supported `StudioAspect` id for a video's width/height.
  static String closestAspectId(int width, int height) {
    if (width <= 0 || height <= 0) return '9_16';
    final ratio = width / height;
    String best = '9_16';
    double bestDiff = double.infinity;
    for (final opt in StudioAspect.options) {
      if (opt.ratio == null) continue;
      final diff = (opt.ratio! - ratio).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = opt.id;
      }
    }
    return best;
  }

  /// Analyzes a real reference video on-device using FFprobe + FFmpeg scene detection
  /// + pixel color/lighting DNA analysis + optional audio extraction.
  static Future<ReferenceStyleProfile> analyzeReferenceVideo(
    String videoPath, {
    String? displayName,
    bool extractAudio = true,
    void Function(double progress, String stage)? onProgress,
  }) async {
    final file = File(videoPath);
    if (!await file.exists()) {
      throw Exception('Reference video file could not be read.');
    }

    onProgress?.call(0.08, 'Reading video specs…');
    double durationSec = 10.0;
    int width = 1080;
    int height = 1920;
    bool hasAudio = false;

    try {
      final infoSession = await FFprobeKit.getMediaInformation(videoPath);
      final info = infoSession.getMediaInformation();
      final d = double.tryParse(info?.getDuration() ?? '');
      if (d != null && d > 0.4) durationSec = d;
      for (final s in info?.getStreams() ?? const []) {
        final type = s.getType();
        if (type == 'video') {
          width = s.getWidth() ?? width;
          height = s.getHeight() ?? height;
        } else if (type == 'audio') {
          hasAudio = true;
        }
      }
    } catch (_) {}

    final aspectId = closestAspectId(width, height);

    // Step 2: Detect real scene cuts using FFmpeg scene score threshold
    onProgress?.call(0.28, 'Detecting cuts & beat pacing…');
    var cutTimestamps = <double>[];
    try {
      final cutSession = await FFmpegKit.execute(
        '-hide_banner -i "$videoPath" -vf "select=\'gt(scene,0.28)\',showinfo" -an -f null -',
      );
      final logs = await cutSession.getAllLogsAsString() ?? '';
      cutTimestamps = parseSceneCutTimestamps(logs);
      if (cutTimestamps.isEmpty) {
        // Retry with softer threshold for smooth dissolves / gentle transitions
        final softSession = await FFmpegKit.execute(
          '-hide_banner -i "$videoPath" -vf "select=\'gt(scene,0.16)\',showinfo" -an -f null -',
        );
        final softLogs = await softSession.getAllLogsAsString() ?? '';
        cutTimestamps = parseSceneCutTimestamps(softLogs, minGapSec: 0.7);
      }
    } catch (_) {}

    // Convert cut timestamps into real segment durations
    final segmentDurations = <double>[];
    var prev = 0.0;
    for (final c in cutTimestamps) {
      if (c >= durationSec - 0.15) continue;
      final seg = (c - prev).clamp(0.5, 6.0);
      segmentDurations.add(seg);
      prev = c;
    }
    if (durationSec - prev >= 0.4) {
      segmentDurations.add((durationSec - prev).clamp(0.5, 6.0));
    }
    if (segmentDurations.isEmpty) {
      segmentDurations.add(durationSec.clamp(1.2, 3.2));
    }

    // Step 3: Sample 5 frames & measure real brightness, contrast, saturation, warmth, vignette & letterbox
    onProgress?.call(0.56, 'Extracting color, lighting & FX DNA…');
    final tmpDir = await getTemporaryDirectory();
    final workDir = Directory('${tmpDir.path}/dgallery_ref_${DateTime.now().millisecondsSinceEpoch}');
    await workDir.create(recursive: true);

    VisualFrameMetrics metrics = const VisualFrameMetrics(
      brightness: 0.0,
      contrast: 1.05,
      saturation: 1.1,
      warmth: 0.0,
      vignetteStrength: 0.0,
      hasLetterbox: false,
      isMonochrome: false,
    );

    try {
      final sampledImages = <img.Image>[];
      const count = 5;
      for (var i = 0; i < count; i++) {
        final t = ((i + 0.5) / count * durationSec).clamp(0.05, math.max(0.1, durationSec - 0.1));
        final outPng = '${workDir.path}/f_$i.jpg';
        final s = await FFmpegKit.execute(
          '-y -ss ${t.toStringAsFixed(2)} -i "$videoPath" -frames:v 1 -vf "scale=160:-1" -q:v 4 "$outPng"',
        );
        if (ReturnCode.isSuccess(await s.getReturnCode()) && await File(outPng).exists()) {
          final bytes = await File(outPng).readAsBytes();
          final decoded = img.decodeImage(bytes);
          if (decoded != null) sampledImages.add(decoded);
        }
      }
      if (sampledImages.isNotEmpty) {
        metrics = _analyzeSampledFrames(sampledImages);
      }
    } catch (_) {}

    // Step 4: Optionally extract reference video's audio track so the edit matches the exact music/beat!
    String? audioPath;
    if (extractAudio && hasAudio) {
      onProgress?.call(0.82, 'Extracting reference soundtrack…');
      try {
        final outAudio = '${tmpDir.path}/dgallery_ref_audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
        final s = await FFmpegKit.execute(
          '-y -i "$videoPath" -vn -c:a aac -b:a 128k "$outAudio"',
        );
        if (ReturnCode.isSuccess(await s.getReturnCode()) && await File(outAudio).exists()) {
          audioPath = outAudio;
        }
      } catch (_) {}
    }

    try {
      if (await workDir.exists()) await workDir.delete(recursive: true);
    } catch (_) {}

    final style = classifyStyleFromMetrics(
      metrics: metrics,
      segmentDurations: segmentDurations,
    );

    final fineBrightness = (metrics.brightness * 0.45).clamp(-0.22, 0.22);
    final fineContrast = (0.95 + (metrics.contrast - 1.0) * 0.35).clamp(0.85, 1.32);
    final fineSat = (1.0 + (metrics.saturation - 1.0) * 0.25).clamp(0.75, 1.35);
    final speedHint = style.avgClipDur <= 1.2 ? 1.25 : 1.0;

    final label = displayName ?? file.uri.pathSegments.last;
    final summary =
        'Cloned "$label": ${StudioAspect.byId(aspectId).label} · ${style.pacingLabel} '
        '(${segmentDurations.length} shots, ~${style.avgClipDur.toStringAsFixed(1)}s avg) · '
        '${StudioFilterPreset.byId(style.filterId).name} filter · '
        '${StudioEffect.byId(style.effectId).name} FX · '
        '${StudioTransition.byId(style.transitionId).name} cuts'
        '${audioPath != null ? ' · Ref audio linked' : ''}.';

    onProgress?.call(1.0, 'Style DNA ready!');

    return ReferenceStyleProfile(
      sourceLabel: label,
      durationSec: durationSec,
      width: width,
      height: height,
      aspectId: aspectId,
      cutTimestamps: cutTimestamps,
      segmentDurations: segmentDurations,
      avgClipDurationSec: style.avgClipDur,
      pacingLabel: style.pacingLabel,
      brightness: fineBrightness,
      contrast: fineContrast,
      saturation: fineSat,
      warmth: metrics.warmth,
      vignetteStrength: metrics.vignetteStrength,
      hasLetterbox: metrics.hasLetterbox,
      isMonochrome: metrics.isMonochrome,
      filterId: style.filterId,
      filterIntensity: style.filterIntensity,
      effectId: style.effectId,
      transitionId: style.transitionId,
      transitionDurationSec: style.transitionDurationSec,
      motion: style.motion,
      blurBackground: aspectId == '9_16' || aspectId == '4_5',
      speedHint: speedHint,
      hasAudioTrack: audioPath != null,
      extractedAudioPath: audioPath,
      summary: summary,
    );
  }

  static VisualFrameMetrics _analyzeSampledFrames(List<img.Image> frames) {
    double sumLum = 0;
    double sumLumSq = 0;
    double sumSat = 0;
    double sumWarmth = 0;
    double centerLumSum = 0;
    double cornerLumSum = 0;
    int centerCount = 0;
    int cornerCount = 0;
    int totalPx = 0;
    int darkBarHits = 0;

    for (final frame in frames) {
      final w = frame.width;
      final h = frame.height;
      double topBottomLum = 0;
      int topBottomCount = 0;

      for (var y = 0; y < h; y += 2) {
        final inBar = y < h * 0.08 || y > h * 0.92;
        for (var x = 0; x < w; x += 2) {
          final p = frame.getPixel(x, y);
          final r = p.r / 255.0;
          final g = p.g / 255.0;
          final b = p.b / 255.0;
          final maxC = math.max(r, math.max(g, b));
          final minC = math.min(r, math.min(g, b));
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          final sat = maxC <= 0.001 ? 0.0 : (maxC - minC) / maxC;

          sumLum += lum;
          sumLumSq += lum * lum;
          sumSat += sat;
          sumWarmth += (r - b);
          totalPx++;

          if (inBar) {
            topBottomLum += lum;
            topBottomCount++;
          }

          final nx = x / w;
          final ny = y / h;
          final isCenter = nx > 0.3 && nx < 0.7 && ny > 0.3 && ny < 0.7;
          final isCorner = (nx < 0.16 || nx > 0.84) && (ny < 0.16 || ny > 0.84);
          if (isCenter) {
            centerLumSum += lum;
            centerCount++;
          } else if (isCorner) {
            cornerLumSum += lum;
            cornerCount++;
          }
        }
      }

      if (topBottomCount > 0 && (topBottomLum / topBottomCount) < 0.045) {
        darkBarHits++;
      }
    }

    if (totalPx == 0) {
      return const VisualFrameMetrics(
        brightness: 0,
        contrast: 1,
        saturation: 1,
        warmth: 0,
        vignetteStrength: 0,
        hasLetterbox: false,
        isMonochrome: false,
      );
    }

    final meanLum = sumLum / totalPx;
    final variance = math.max(0.0, (sumLumSq / totalPx) - (meanLum * meanLum));
    final stdLum = math.sqrt(variance);
    final meanSat = sumSat / totalPx;
    final meanWarmth = (sumWarmth / totalPx).clamp(-1.0, 1.0);

    final cLum = centerCount > 0 ? centerLumSum / centerCount : meanLum;
    final eLum = cornerCount > 0 ? cornerLumSum / cornerCount : meanLum;
    final vig = cLum > 0.05 ? ((cLum - eLum) / cLum).clamp(0.0, 1.0) : 0.0;

    return VisualFrameMetrics(
      brightness: (meanLum - 0.46).clamp(-0.32, 0.32),
      contrast: (0.75 + stdLum * 2.0).clamp(0.78, 1.45),
      saturation: (meanSat * 2.4).clamp(0.0, 1.65),
      warmth: meanWarmth,
      vignetteStrength: vig,
      hasLetterbox: darkBarHits >= (frames.length * 0.6).ceil(),
      isMonochrome: meanSat < 0.075,
    );
  }

  /// Rule-based prompt-to-style planner (instant, zero network, works even without downloaded LLM).
  static ReferenceStyleProfile planPromptStyleRuleBased(String rawPrompt) {
    final q = rawPrompt.toLowerCase();
    String aspectId = '9_16';
    String filterId = 'vivid';
    String effectId = 'none';
    String transitionId = 'fade';
    double clipDur = 2.0;
    double transDur = 0.45;
    ClipMotion motion = ClipMotion.zoomIn;
    bool blurBg = true;
    String pacing = 'Dynamic Reel';
    double brightness = 0.0;
    double contrast = 1.08;
    double saturation = 1.12;
    String title = 'AI REEL';

    if (RegExp(r'\b(landscape|youtube|wide|16:9|film|movie)\b').hasMatch(q)) {
      aspectId = '16_9';
      blurBg = false;
    } else if (RegExp(r'\b(square|1:1|instagram post)\b').hasMatch(q)) {
      aspectId = '1_1';
    } else if (RegExp(r'\b(4:5|portrait post)\b').hasMatch(q)) {
      aspectId = '4_5';
    }

    if (RegExp(r'\b(cyber|neon|night|club|party|phonk|glitch)\b').hasMatch(q)) {
      filterId = 'cyber';
      effectId = 'glitch';
      transitionId = 'pixelize';
      clipDur = 1.25;
      transDur = 0.25;
      pacing = 'Fast Beat Cut';
      contrast = 1.18;
      saturation = 1.28;
      title = 'NIGHT VIBES';
    } else if (RegExp(r'\b(noir|b&w|black and white|monochrome|sad|dramatic)\b').hasMatch(q)) {
      filterId = 'noir';
      effectId = 'cinema_bars';
      transitionId = 'fadeblack';
      clipDur = 3.0;
      transDur = 0.7;
      pacing = 'Slow Cinematic';
      motion = ClipMotion.zoomOut;
      blurBg = false;
      title = 'A SHORT FILM';
    } else if (RegExp(r'\b(vintage|retro|90s|vhs|old|nostalg|film grain|throwback)\b').hasMatch(q)) {
      filterId = 'vintage';
      effectId = 'vhs';
      transitionId = 'fadeblack';
      clipDur = 2.2;
      transDur = 0.5;
      motion = ClipMotion.panLeft;
      title = 'REC ● MEMORIES';
    } else if (RegExp(r'\b(golden|sunset|romantic|couple|love|wedding|warm|dream)\b').hasMatch(q)) {
      filterId = 'golden';
      effectId = 'dream';
      transitionId = 'fadewhite';
      clipDur = 2.6;
      transDur = 0.6;
      pacing = 'Balanced Story';
      motion = ClipMotion.zoomOut;
      title = 'GOLDEN MOMENTS';
    } else if (RegExp(r'\b(travel|trip|vacation|beach|mountain|adventure|road)\b').hasMatch(q)) {
      filterId = 'teal_orange';
      effectId = 'vignette';
      transitionId = 'slideleft';
      clipDur = 1.9;
      transDur = 0.4;
      title = 'TRAVEL DIARIES';
    } else if (RegExp(r'\b(moody|dark|cinematic|aesthetic|epic)\b').hasMatch(q)) {
      filterId = 'moody';
      effectId = 'cinema_bars';
      transitionId = 'fade';
      clipDur = 2.8;
      transDur = 0.65;
      pacing = 'Slow Cinematic';
      brightness = -0.05;
      contrast = 1.16;
      title = 'CINEMA CUT';
    } else if (RegExp(r'\b(birthday|bday|happy|celebrat|festive|wedding)\b').hasMatch(q)) {
      filterId = 'vivid';
      effectId = 'none';
      transitionId = 'circleopen';
      clipDur = 1.8;
      title = 'BEST CELEBRATION';
    } else if (RegExp(r'\b(vlog|daily|day|morning|cafe|coffee)\b').hasMatch(q)) {
      filterId = 'matte';
      effectId = 'grain';
      transitionId = 'slideright';
      clipDur = 2.1;
      title = 'DAILY VLOG';
    }

    if (RegExp(r'\b(fast|hype|beat|quick|energetic|speed)\b').hasMatch(q)) {
      clipDur = math.min(clipDur, 1.15);
      transDur = 0.25;
      transitionId = 'zoomin';
      pacing = 'Fast Beat Cut';
    } else if (RegExp(r'\b(slow|calm|chill|smooth|relax)\b').hasMatch(q)) {
      clipDur = math.max(clipDur, 2.8);
      transDur = 0.65;
      pacing = 'Slow Cinematic';
    }

    return ReferenceStyleProfile(
      sourceLabel: rawPrompt.trim().isEmpty ? 'AI Style' : rawPrompt.trim(),
      durationSec: clipDur * 4,
      width: aspectId == '16_9' ? 1280 : 720,
      height: aspectId == '16_9' ? 720 : 1280,
      aspectId: aspectId,
      cutTimestamps: const [],
      segmentDurations: [clipDur, clipDur, clipDur, clipDur],
      avgClipDurationSec: clipDur,
      pacingLabel: pacing,
      brightness: brightness,
      contrast: contrast,
      saturation: saturation,
      warmth: 0,
      vignetteStrength: 0,
      hasLetterbox: effectId == 'cinema_bars',
      isMonochrome: filterId == 'noir' || filterId == 'bw',
      filterId: filterId,
      filterIntensity: 0.9,
      effectId: effectId,
      transitionId: transitionId,
      transitionDurationSec: transDur,
      motion: motion,
      blurBackground: blurBg,
      speedHint: clipDur <= 1.2 ? 1.2 : 1.0,
      hasAudioTrack: false,
      suggestedTitle: title,
      summary:
          'AI Prompt Plan: ${StudioAspect.byId(aspectId).label} · $pacing (~${clipDur.toStringAsFixed(1)}s cuts) · '
          '${StudioFilterPreset.byId(filterId).name} · ${StudioEffect.byId(effectId).name} FX · '
          '${StudioTransition.byId(transitionId).name}',
    );
  }

  /// Plans a style profile from natural-language prompt, enhancing with local GGUF LLM when loaded.
  static Future<ReferenceStyleProfile> planStyleFromPrompt(
    String rawPrompt, {
    LocalLlmService? llm,
  }) async {
    final base = planPromptStyleRuleBased(rawPrompt);
    if (llm == null || !llm.isLoaded) return base;

    try {
      final validFilters = StudioFilterPreset.presets.map((p) => p.id).join(', ');
      final validEffects = StudioEffect.effects.map((e) => e.id).join(', ');
      final validTrans = StudioTransition.transitions.map((t) => t.id).join(', ');
      final reply = await llm.generateReply(
        'Return ONLY a compact JSON object with keys: filterId (one of: $validFilters), '
        'effectId (one of: $validEffects), transitionId (one of: $validTrans), '
        'clipDurationSec (number 0.8 to 4.0), title (max 4 words uppercase). '
        'Style request: "$rawPrompt"',
      );
      if (reply == null) return base;
      final match = RegExp(r'\{[\s\S]*\}').firstMatch(reply);
      if (match == null) return base;
      final map = jsonDecode(match.group(0)!) as Map<String, dynamic>;

      final fId = map['filterId']?.toString();
      final eId = map['effectId']?.toString();
      final tId = map['transitionId']?.toString();
      final dur = (map['clipDurationSec'] as num?)?.toDouble().clamp(0.8, 4.0) ?? base.avgClipDurationSec;
      final title = map['title']?.toString().trim();

      final safeFilter = StudioFilterPreset.presets.any((p) => p.id == fId) ? fId! : base.filterId;
      final safeEffect = StudioEffect.effects.any((e) => e.id == eId) ? eId! : base.effectId;
      final safeTrans = StudioTransition.transitions.any((t) => t.id == tId) ? tId! : base.transitionId;

      return ReferenceStyleProfile(
        sourceLabel: base.sourceLabel,
        durationSec: base.durationSec,
        width: base.width,
        height: base.height,
        aspectId: base.aspectId,
        cutTimestamps: base.cutTimestamps,
        segmentDurations: [dur, dur, dur, dur],
        avgClipDurationSec: dur,
        pacingLabel: base.pacingLabel,
        brightness: base.brightness,
        contrast: base.contrast,
        saturation: base.saturation,
        warmth: base.warmth,
        vignetteStrength: base.vignetteStrength,
        hasLetterbox: safeEffect == 'cinema_bars',
        isMonochrome: safeFilter == 'noir' || safeFilter == 'bw',
        filterId: safeFilter,
        filterIntensity: 0.92,
        effectId: safeEffect,
        transitionId: safeTrans,
        transitionDurationSec: base.transitionDurationSec,
        motion: base.motion,
        blurBackground: base.blurBackground,
        speedHint: base.speedHint,
        hasAudioTrack: false,
        suggestedTitle: (title != null && title.isNotEmpty) ? title.toUpperCase() : base.suggestedTitle,
        summary:
            'AI LLM Plan (${llm.activeModelName ?? 'Local'}): ${StudioAspect.byId(base.aspectId).label} · '
            '~${dur.toStringAsFixed(1)}s cuts · ${StudioFilterPreset.byId(safeFilter).name} · '
            '${StudioEffect.byId(safeEffect).name} FX · ${StudioTransition.byId(safeTrans).name}',
      );
    } catch (_) {
      return base;
    }
  }

  /// Smartly orders raw clips for hook impact (smiling hero first, alternates photo/video rhythm).
  static List<GalleryMedia> smartOrderClips(List<GalleryMedia> raw) {
    if (raw.length <= 1) return List<GalleryMedia>.from(raw);
    final scored = List<GalleryMedia>.from(raw)
      ..sort((a, b) {
        int score(GalleryMedia m) {
          var s = 0;
          if (m.favorite) s += 5;
          if (m.hasSmilingFace) s += 4;
          if ((m.faceCount ?? 0) >= 1) s += 2;
          if (m.isVideo) s += 1;
          return s;
        }
        return score(b).compareTo(score(a));
      });
    final hero = scored.removeAt(0);
    final photos = scored.where((m) => !m.isVideo).toList();
    final videos = scored.where((m) => m.isVideo).toList();
    final out = <GalleryMedia>[hero];
    var pi = 0;
    var vi = 0;
    var wantVideo = !hero.isVideo;
    while (pi < photos.length || vi < videos.length) {
      if (wantVideo && vi < videos.length) {
        out.add(videos[vi++]);
      } else if (pi < photos.length) {
        out.add(photos[pi++]);
      } else if (vi < videos.length) {
        out.add(videos[vi++]);
      }
      wantVideo = !wantVideo;
    }
    return out;
  }

  /// Automatically builds a complete, ready-to-export edited timeline matching [style].
  static Future<AiEditedProject> buildEditedProject({
    required List<GalleryMedia> rawMedia,
    required ReferenceStyleProfile style,
    bool useRefAudio = true,
    bool smartOrder = true,
    bool autoCaptions = true,
    LocalLlmService? llm,
  }) async {
    final ordered = smartOrder ? smartOrderClips(rawMedia) : List<GalleryMedia>.from(rawMedia);
    final segs = style.segmentDurations.isNotEmpty ? style.segmentDurations : [style.avgClipDurationSec];
    const motions = [ClipMotion.zoomIn, ClipMotion.panLeft, ClipMotion.zoomOut, ClipMotion.panRight];

    final clips = <TimelineClip>[];
    final captions = <TimedCaption>[];
    double cursor = 0.0;

    for (var i = 0; i < ordered.length; i++) {
      final m = ordered[i];
      final targetDur = segs[i % segs.length].clamp(0.8, 5.0);
      final sourceDur = m.isVideo ? math.max(1.0, m.durationSeconds.toDouble()) : targetDur;

      double startSec = 0.0;
      double endSec = targetDur;
      if (m.isVideo) {
        if (sourceDur > targetDur + 0.6) {
          // Pick energetic middle highlight segment instead of boring dead start
          startSec = ((sourceDur - targetDur) * 0.35).clamp(0.0, sourceDur - targetDur);
          endSec = startSec + targetDur;
        } else {
          startSec = 0.0;
          endSec = sourceDur;
        }
      }

      final clip = TimelineClip(
        id: 'ai_${DateTime.now().microsecondsSinceEpoch}_$i',
        media: m,
        startSec: startSec,
        endSec: endSec,
        sourceDurationSec: sourceDur,
        speed: m.isVideo ? style.speedHint : 1.0,
        transitionId: i == 0 ? 'cut' : style.transitionId,
        transitionDurationSec: style.transitionDurationSec,
        motion: m.isVideo ? ClipMotion.none : (style.motion == ClipMotion.none ? motions[i % motions.length] : motions[i % motions.length]),
      );
      clips.add(clip);

      if (autoCaptions && i < 4 && (i == 0 || m.place.city != null || m.hasSmilingFace)) {
        final capText = _smartCaptionFor(m, i);
        if (capText != null) {
          captions.add(TimedCaption(
            id: 'aicap_${DateTime.now().microsecondsSinceEpoch}_$i',
            text: capText,
            startSec: cursor + 0.1,
            endSec: cursor + math.max(0.8, clip.outputDuration - 0.15),
            color: i == 0 ? const Color(0xFFFDE047) : Colors.white,
          ));
        }
      }
      cursor += clip.outputDuration;
    }

    // Generate catchy Title Overlay using Local LLM if loaded, otherwise smart metadata title
    String title = style.suggestedTitle ?? _smartTitleFor(ordered);
    if (llm != null && llm.isLoaded) {
      final cities = ordered.map((m) => m.place.city).whereType<String>().toSet().take(2).join(' & ');
      final hint = cities.isNotEmpty
          ? '$cities ${style.pacingLabel} reel'
          : '${ordered.first.category} ${style.pacingLabel} highlights';
      final aiTitle = await llm.suggestCreativeTitle(hint: hint, isVideo: true);
      if (aiTitle.trim().isNotEmpty) title = aiTitle.toUpperCase();
    }

    final musicPath = (useRefAudio && style.extractedAudioPath != null) ? style.extractedAudioPath : null;
    final musicName = musicPath != null ? 'Ref Audio (${style.sourceLabel})' : null;

    return AiEditedProject(
      clips: clips,
      style: style,
      titleOverlay: title,
      captions: captions,
      musicPath: musicPath,
      musicName: musicName,
    );
  }

  static String _smartTitleFor(List<GalleryMedia> media) {
    final city = media.map((m) => m.place.city).whereType<String>().firstOrNull;
    if (city != null && city.isNotEmpty) return '${city.toUpperCase()} MEMORIES';
    final hasGroup = media.any((m) => (m.faceCount ?? 0) >= 3);
    if (hasGroup) return 'BEST TIMES TOGETHER';
    final hasDuo = media.any((m) => m.faceCount == 2);
    if (hasDuo) return 'MOMENTS FOR TWO';
    return 'CAPTURED MOMENTS';
  }

  static String? _smartCaptionFor(GalleryMedia m, int index) {
    if (m.place.city != null && m.place.city!.isNotEmpty) {
      return index == 0 ? '📍 ${m.place.city}' : '${m.place.city} · ${m.timeOfDay}';
    }
    if (m.hasSmilingFace && index > 0) return 'Good vibes ✨';
    if (index == 0) return '${m.timeOfDay} highlights';
    return null;
  }
}
