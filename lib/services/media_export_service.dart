import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/studio_models.dart';

class MediaExportService {
  /// Captures a live RepaintBoundary at high resolution, encodes JPEG, and saves straight to phone gallery.
  static Future<String?> savePhotoFromBoundary(
    GlobalKey boundaryKey, {
    String prefix = 'DGallery_Edit',
    double pixelRatio = 2.5,
  }) async {
    try {
      final ctx = boundaryKey.currentContext;
      if (ctx == null) return null;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;

      final ui.Image uiImage = await boundary.toImage(pixelRatio: pixelRatio);
      final ByteData? byteData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      final pngBytes = byteData.buffer.asUint8List();
      final decoded = img.decodePng(pngBytes);
      final Uint8List jpgBytes = decoded != null
          ? Uint8List.fromList(img.encodeJpg(decoded, quality: 93))
          : pngBytes;

      final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final saved = await PhotoManager.editor.saveImage(
        jpgBytes,
        filename: fileName,
        title: fileName,
      );
      return saved.id;
    } catch (_) {
      return null;
    }
  }

  /// Renders a crisp transparent PNG text banner (works on 100% of Android OEMs — zero missing fonts!).
  static Future<String> _renderTextOverlayPng({
    required String text,
    required int width,
    required int height,
    required String outPath,
    Color textColor = Colors.white,
    double yFrac = 0.84,
    double fontScale = 0.052,
    bool hasPill = true,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
    final fontSize = (width < height ? width : height) * fontScale;

    final paragraphStyle = ui.ParagraphStyle(
      textAlign: TextAlign.center,
      maxLines: 3,
    );
    final builder = ui.ParagraphBuilder(paragraphStyle)
      ..pushStyle(ui.TextStyle(
        color: textColor,
        fontSize: fontSize,
        fontWeight: FontWeight.w800,
        shadows: const [Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 2))],
      ))
      ..addText(text);

    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: width * 0.84));

    final topY = (height * yFrac - paragraph.height / 2).clamp(24.0, height - paragraph.height - 24.0);
    final leftX = (width - paragraph.width) / 2;

    if (hasPill) {
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          leftX - 22,
          topY - 12,
          paragraph.width + 44,
          paragraph.height + 24,
        ),
        const Radius.circular(18),
      );
      canvas.drawRRect(
        pillRect,
        Paint()..color = const Color(0x9A000000),
      );
    }

    canvas.drawParagraph(paragraph, Offset(leftX, topY));
    final picture = recorder.endRecording();
    final uiImage = await picture.toImage(width, height);
    final byteData = await uiImage.toByteData(format: ui.ImageByteFormat.png);
    await File(outPath).writeAsBytes(byteData!.buffer.asUint8List(), flush: true);
    return outPath;
  }

  /// Pro FFmpeg Video Renderer:
  /// - Blur background fill OR solid black fill
  /// - Real Ken Burns zoom/pan on still photos
  /// - Exact trim, split, speed, reverse, rotate, flip, crop/aspect, Export Quality (480p/720p/1080p)
  /// - 18 filters + 12 effects + 12 FFmpeg xfade transitions
  /// - Title overlay & timed captions burned directly via transparent PNG + FFmpeg overlay (OEM-safe!)
  /// - Background music track mixing with independent Music / Original volumes & Fade In/Out!
  static Future<({bool ok, String? assetId, String? error})> exportVideoProject({
    required List<TimelineClip> clips,
    required StudioAspect aspect,
    required ExportQuality quality,
    required bool blurBackground,
    required StudioFilterPreset filter,
    required StudioEffect effect,
    required double brightness,
    required double contrast,
    required double saturation,
    required String? titleOverlay,
    required List<TimedCaption> captions,
    required String? musicPath,
    required double musicVolume,
    required double originalVolume,
    required bool fadeAudio,
    required void Function(double progress, String stage) onProgress,
  }) async {
    if (clips.isEmpty) {
      return (ok: false, assetId: null, error: 'Add at least one clip to export.');
    }

    final tmpDir = await getTemporaryDirectory();
    final workDir = Directory('${tmpDir.path}/dgallery_export_${DateTime.now().millisecondsSinceEpoch}');
    await workDir.create(recursive: true);

    try {
      final (outW, outH) = aspect.dimensionsFor(quality);
      final normalizedPaths = <String>[];
      final durations = <double>[];

      // Build shared adjustment filter string
      final adjParts = <String>[];
      if (brightness.abs() > 0.01 || (contrast - 1.0).abs() > 0.01 || (saturation - 1.0).abs() > 0.01) {
        adjParts.add('eq=brightness=${brightness.toStringAsFixed(2)}:contrast=${contrast.toStringAsFixed(2)}:saturation=${saturation.toStringAsFixed(2)}');
      }
      if (filter.ffmpegFilter.isNotEmpty) adjParts.add(filter.ffmpegFilter);
      if (effect.ffmpegFilter.isNotEmpty) adjParts.add(effect.ffmpegFilter);
      final styleVf = adjParts.join(',');

      // Step 1: Normalize each clip to uniform fps=30 H.264/AAC
      for (var i = 0; i < clips.length; i++) {
        final clip = clips[i];
        onProgress((i / (clips.length + 1)) * 0.58, 'Rendering clip ${i + 1} of ${clips.length}…');

        final File? srcFile = clip.media.assetEntity != null
            ? await clip.media.assetEntity!.file
            : (clip.media.localFilePath != null ? File(clip.media.localFilePath!) : null);
        if (srcFile == null || !await srcFile.exists()) {
          return (ok: false, assetId: null, error: 'Could not read source file for clip ${i + 1}.');
        }

        final outClip = '${workDir.path}/clip_$i.mp4';
        final clipDur = clip.outputDuration;
        final preRot = <String>[];
        if (clip.rotateQuarter == 1) preRot.add('transpose=1');
        if (clip.rotateQuarter == 2) preRot.add('transpose=2,transpose=2');
        if (clip.rotateQuarter == 3) preRot.add('transpose=2');
        if (clip.flipH) preRot.add('hflip');

        // Build blurred-background vs solid-black framing graph
        final preStr = preRot.isNotEmpty ? '${preRot.join(',')},' : '';
        final postStyle = styleVf.isNotEmpty ? ',$styleVf' : '';
        final speedPart = (clip.media.isVideo && clip.speed != 1.0)
            ? ',setpts=${(1.0 / clip.speed).toStringAsFixed(4)}*PTS'
            : '';
        final revPart = (clip.media.isVideo && clip.reversed) ? ',reverse' : '';

        String videoGraph;
        if (blurBackground) {
          videoGraph = '[0:v]${preStr}split=2[bg][fg];'
              '[bg]scale=$outW:$outH:force_original_aspect_ratio=increase,crop=$outW:$outH,boxblur=18:2[bgb];'
              '[fg]scale=$outW:$outH:force_original_aspect_ratio=decrease[fgb];'
              '[bgb][fgb]overlay=(W-w)/2:(H-h)/2,setsar=1$postStyle$speedPart$revPart,fps=30,format=yuv420p[vout]';
        } else {
          videoGraph = '[0:v]${preStr}scale=$outW:$outH:force_original_aspect_ratio=decrease,'
              'pad=$outW:$outH:(ow-iw)/2:(oh-ih)/2:black,setsar=1$postStyle$speedPart$revPart,fps=30,format=yuv420p[vout]';
        }

        String cmd;
        if (clip.media.isVideo) {
          final start = clip.startSec.toStringAsFixed(2);
          final trimDur = clip.trimmedDuration.toStringAsFixed(2);
          final af = _buildAudioFilter(
            speed: clip.speed,
            reversed: clip.reversed,
            muted: clip.muted,
            volume: originalVolume,
          );
          if (clip.muted || originalVolume <= 0.01) {
            cmd = '-y -ss $start -t $trimDur -i "${srcFile.path}" -f lavfi -t ${clipDur.toStringAsFixed(2)} -i anullsrc=channel_layout=stereo:sample_rate=44100 -filter_complex "$videoGraph" -map "[vout]" -map 1:a:0 -c:v libx264 -preset ultrafast -crf 24 -c:a aac -ar 44100 -ac 2 -shortest "$outClip"';
          } else {
            cmd = '-y -ss $start -t $trimDur -i "${srcFile.path}" -f lavfi -t ${clipDur.toStringAsFixed(2)} -i anullsrc=channel_layout=stereo:sample_rate=44100 -filter_complex "$videoGraph;[0:a:0?]$af[aout]" -map "[vout]" -map "[aout]" -c:v libx264 -preset ultrafast -crf 24 -c:a aac -ar 44100 -ac 2 -shortest "$outClip"';
          }
        } else {
          // Convert still photo to video with optional smooth Ken Burns motion!
          final frames = (clipDur * 30).round().clamp(15, 600);
          String photoGraph = videoGraph;
          if (clip.motion != ClipMotion.none) {
            final zp = switch (clip.motion) {
              ClipMotion.zoomIn => "zoompan=z='min(zoom+0.0025,1.22)':d=$frames:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=${outW}x$outH:fps=30",
              ClipMotion.zoomOut => "zoompan=z='if(eq(on,1),1.22,max(zoom-0.0025,1.0))':d=$frames:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=${outW}x$outH:fps=30",
              ClipMotion.panLeft => "zoompan=z='1.12':d=$frames:x='(iw-iw/zoom)*(on/$frames)':y='ih/2-(ih/zoom/2)':s=${outW}x$outH:fps=30",
              ClipMotion.panRight => "zoompan=z='1.12':d=$frames:x='(iw-iw/zoom)*(1-on/$frames)':y='ih/2-(ih/zoom/2)':s=${outW}x$outH:fps=30",
              ClipMotion.none => '',
            };
            photoGraph = '[0:v]${preStr}scale=$outW:$outH:force_original_aspect_ratio=increase,crop=$outW:$outH,$zp,setsar=1$postStyle,format=yuv420p[vout]';
          }
          final dur = clipDur.toStringAsFixed(2);
          cmd = '-y -loop 1 -t $dur -i "${srcFile.path}" -f lavfi -t $dur -i anullsrc=channel_layout=stereo:sample_rate=44100 -filter_complex "$photoGraph" -map "[vout]" -map 1:a:0 -c:v libx264 -preset ultrafast -crf 24 -c:a aac -ar 44100 -ac 2 -shortest "$outClip"';
        }

        var session = await FFmpegKit.execute(cmd);
        var rc = await session.getReturnCode();

        // Safe fallback if video lacks audio track or complex graph rejected input
        if (!ReturnCode.isSuccess(rc)) {
          final dur = clipDur.toStringAsFixed(2);
          final fb = clip.media.isVideo
              ? '-y -ss ${clip.startSec.toStringAsFixed(2)} -t ${clip.trimmedDuration.toStringAsFixed(2)} -i "${srcFile.path}" -f lavfi -t $dur -i anullsrc=channel_layout=stereo:sample_rate=44100 -vf "scale=$outW:$outH:force_original_aspect_ratio=decrease,pad=$outW:$outH:(ow-iw)/2:(oh-ih)/2:black,setsar=1,fps=30,format=yuv420p" -map 0:v:0 -map 1:a:0 -c:v libx264 -preset ultrafast -crf 24 -c:a aac -ar 44100 -ac 2 -shortest "$outClip"'
              : '-y -loop 1 -t $dur -i "${srcFile.path}" -f lavfi -t $dur -i anullsrc=channel_layout=stereo:sample_rate=44100 -vf "scale=$outW:$outH:force_original_aspect_ratio=decrease,pad=$outW:$outH:(ow-iw)/2:(oh-ih)/2:black,setsar=1,fps=30,format=yuv420p" -map 0:v:0 -map 1:a:0 -c:v libx264 -preset ultrafast -crf 24 -c:a aac -ar 44100 -ac 2 -shortest "$outClip"';
          session = await FFmpegKit.execute(fb);
          rc = await session.getReturnCode();
          if (!ReturnCode.isSuccess(rc)) {
            return (ok: false, assetId: null, error: 'Failed processing clip ${i + 1}.');
          }
        }

        normalizedPaths.add(outClip);
        durations.add(clipDur);
      }

      // Step 2: Merge clips with real FFmpeg xfade transitions!
      onProgress(0.68, 'Merging clips & transitions…');
      var currentPath = '${workDir.path}/merged.mp4';
      var totalDur = durations.fold<double>(0, (a, b) => a + b);

      if (normalizedPaths.length == 1) {
        await File(normalizedPaths.first).copy(currentPath);
      } else {
        final hasTransitions = clips.skip(1).any((c) => c.transitionId != 'cut');
        if (!hasTransitions) {
          final listFile = File('${workDir.path}/concat.txt');
          await listFile.writeAsString(normalizedPaths.map((p) => "file '$p'").join('\n'));
          final session = await FFmpegKit.execute('-y -f concat -safe 0 -i "${listFile.path}" -c copy -movflags +faststart "$currentPath"');
          if (!ReturnCode.isSuccess(await session.getReturnCode())) {
            return (ok: false, assetId: null, error: 'Could not merge clips.');
          }
        } else {
          final inputs = normalizedPaths.map((p) => '-i "$p"').join(' ');
          final vfChains = <String>[];
          final afChains = <String>[];
          var prevV = '[0:v]';
          var prevA = '[0:a]';
          var offset = durations[0];

          for (var i = 1; i < normalizedPaths.length; i++) {
            final tr = StudioTransition.byId(clips[i].transitionId);
            final maxDur = (durations[i - 1] * 0.4).clamp(0.15, 1.0);
            final td = clips[i].transitionId == 'cut'
                ? 0.05
                : clips[i].transitionDurationSec.clamp(0.15, maxDur);
            final xfadeName = tr.xfadeName.isEmpty ? 'fade' : tr.xfadeName;
            final outV = i == normalizedPaths.length - 1 ? '[vout]' : '[v$i]';
            final outA = i == normalizedPaths.length - 1 ? '[aout]' : '[a$i]';
            final startAt = (offset - td).clamp(0.05, 9999.0);

            vfChains.add('$prevV[$i:v]xfade=transition=$xfadeName:duration=${td.toStringAsFixed(2)}:offset=${startAt.toStringAsFixed(2)}$outV');
            afChains.add('$prevA[$i:a]acrossfade=d=${td.toStringAsFixed(2)}$outA');
            prevV = outV;
            prevA = outA;
            offset = startAt + durations[i];
          }
          totalDur = offset;

          final filterComplex = '${vfChains.join(';')};${afChains.join(';')}';
          final session = await FFmpegKit.execute(
            '-y $inputs -filter_complex "$filterComplex" -map "[vout]" -map "[aout]" -c:v libx264 -preset ultrafast -crf 23 -pix_fmt yuv420p -c:a aac -movflags +faststart "$currentPath"',
          );
          if (!ReturnCode.isSuccess(await session.getReturnCode())) {
            final listFile = File('${workDir.path}/concat.txt');
            await listFile.writeAsString(normalizedPaths.map((p) => "file '$p'").join('\n'));
            final fb = await FFmpegKit.execute('-y -f concat -safe 0 -i "${listFile.path}" -c copy -movflags +faststart "$currentPath"');
            if (!ReturnCode.isSuccess(await fb.getReturnCode())) {
              return (ok: false, assetId: null, error: 'Transition render failed.');
            }
          }
        }
      }

      // Step 3: Burn in Title Overlay + Timed Captions (100% OEM-safe transparent PNG overlays!)
      final overlayTasks = <({String png, double? start, double? end})>[];
      if (titleOverlay != null && titleOverlay.trim().isNotEmpty) {
        final png = await _renderTextOverlayPng(
          text: titleOverlay.trim(),
          width: outW,
          height: outH,
          outPath: '${workDir.path}/title.png',
          yFrac: 0.14,
          fontScale: 0.06,
        );
        overlayTasks.add((png: png, start: null, end: null));
      }
      for (var i = 0; i < captions.length; i++) {
        final cap = captions[i];
        if (cap.text.trim().isEmpty) continue;
        final png = await _renderTextOverlayPng(
          text: cap.text.trim(),
          width: outW,
          height: outH,
          outPath: '${workDir.path}/cap_$i.png',
          textColor: cap.color,
          yFrac: 0.84,
          fontScale: 0.048,
        );
        overlayTasks.add((png: png, start: cap.startSec, end: cap.endSec));
      }

      if (overlayTasks.isNotEmpty) {
        onProgress(0.80, 'Burning titles & captions…');
        final ovOut = '${workDir.path}/with_text.mp4';
        final inputs = StringBuffer('-i "$currentPath"');
        for (final t in overlayTasks) {
          inputs.write(' -i "${t.png}"');
        }
        final chains = <String>[];
        var prev = '[0:v]';
        for (var i = 0; i < overlayTasks.length; i++) {
          final t = overlayTasks[i];
          final out = i == overlayTasks.length - 1 ? '[vout]' : '[ov$i]';
          final enable = (t.start != null && t.end != null)
              ? ":enable='between(t,${t.start!.toStringAsFixed(2)},${t.end!.toStringAsFixed(2)})'"
              : '';
          chains.add('$prev[${i + 1}:v]overlay=0:0$enable$out');
          prev = out;
        }
        final session = await FFmpegKit.execute(
          '-y $inputs -filter_complex "${chains.join(';')}" -map "[vout]" -map 0:a -c:v libx264 -preset ultrafast -crf 22 -pix_fmt yuv420p -c:a copy -movflags +faststart "$ovOut"',
        );
        if (ReturnCode.isSuccess(await session.getReturnCode())) {
          currentPath = ovOut;
        }
      }

      // Step 4: Mix Background Music Track + Fade In/Out!
      final hasMusic = musicPath != null && await File(musicPath).exists();
      if (hasMusic || fadeAudio) {
        onProgress(0.88, 'Mixing audio track…');
        final audioOut = '${workDir.path}/with_audio.mp4';
        final fadeOutStart = (totalDur - 1.2).clamp(0.1, 9999.0).toStringAsFixed(2);
        final fadeFilter = fadeAudio ? ',afade=t=in:st=0:d=0.6,afade=t=out:st=$fadeOutStart:d=1.2' : '';

        final cmd = hasMusic
            ? '-y -i "$currentPath" -stream_loop -1 -i "$musicPath" -filter_complex "[0:a]volume=1.0[a0];[1:a]volume=${musicVolume.toStringAsFixed(2)}$fadeFilter[a1];[a0][a1]amix=inputs=2:duration=first:dropout_transition=2[aout]" -map 0:v -map "[aout]" -c:v copy -c:a aac -shortest -movflags +faststart "$audioOut"'
            : '-y -i "$currentPath" -af "volume=1.0$fadeFilter" -c:v copy -c:a aac -movflags +faststart "$audioOut"';
        final session = await FFmpegKit.execute(cmd);
        if (ReturnCode.isSuccess(await session.getReturnCode())) {
          currentPath = audioOut;
        }
      }

      // Step 5: Save to device gallery!
      onProgress(0.95, 'Saving MP4 to gallery…');
      final saved = await PhotoManager.editor.saveVideo(
        File(currentPath),
        title: 'DGallery_${DateTime.now().millisecondsSinceEpoch}.mp4',
      );
      onProgress(1.0, 'Saved!');
      return (ok: true, assetId: saved.id, error: null);
    } catch (e) {
      return (ok: false, assetId: null, error: e.toString());
    } finally {
      try {
        if (await workDir.exists()) await workDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  static String _buildAudioFilter({
    required double speed,
    required bool reversed,
    required bool muted,
    required double volume,
  }) {
    if (muted || volume <= 0.01) return 'volume=0';
    final parts = <String>[];
    var rem = speed;
    while (rem > 2.0) {
      parts.add('atempo=2.0');
      rem /= 2.0;
    }
    while (rem < 0.5) {
      parts.add('atempo=0.5');
      rem /= 0.5;
    }
    if ((rem - 1.0).abs() > 0.01) parts.add('atempo=${rem.toStringAsFixed(3)}');
    if (reversed) parts.add('areverse');
    if ((volume - 1.0).abs() > 0.05) parts.add('volume=${volume.toStringAsFixed(2)}');
    return parts.isEmpty ? 'anull' : parts.join(',');
  }
}
