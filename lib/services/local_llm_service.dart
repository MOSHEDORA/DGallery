import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FreeLlmModelSpec {
  final String id;
  final String name;
  final String repo;
  final String filename;
  final double sizeMb;
  final String badge;
  final String description;

  const FreeLlmModelSpec({
    required this.id,
    required this.name,
    required this.repo,
    required this.filename,
    required this.sizeMb,
    required this.badge,
    required this.description,
  });

  String get downloadUrl => 'https://huggingface.co/$repo/resolve/main/$filename';

  static const List<FreeLlmModelSpec> catalog = [
    FreeLlmModelSpec(
      id: 'smollm2_360m',
      name: 'SmolLM2 360M Instruct',
      repo: 'unsloth/SmolLM2-360M-Instruct-GGUF',
      filename: 'SmolLM2-360M-Instruct-Q4_K_M.gguf',
      sizeMb: 258.1,
      badge: 'Fastest',
      description: 'Ultra-light HuggingFace model (Apache 2.0). Runs smoothly on 3–4 GB RAM phones.',
    ),
    FreeLlmModelSpec(
      id: 'qwen25_05b',
      name: 'Qwen2.5 0.5B Instruct',
      repo: 'Qwen/Qwen2.5-0.5B-Instruct-GGUF',
      filename: 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
      sizeMb: 468.6,
      badge: 'Recommended',
      description: 'Best balance of speed & smartness (Apache 2.0). Zero API key, great for captions & chat.',
    ),
    FreeLlmModelSpec(
      id: 'llama32_1b',
      name: 'Llama 3.2 1B Instruct',
      repo: 'bartowski/Llama-3.2-1B-Instruct-GGUF',
      filename: 'Llama-3.2-1B-Instruct-Q4_K_M.gguf',
      sizeMb: 770.3,
      badge: 'High Quality',
      description: 'Strong reasoning & creative writing for 6 GB+ RAM Android phones.',
    ),
    FreeLlmModelSpec(
      id: 'qwen25_15b',
      name: 'Qwen2.5 1.5B Instruct',
      repo: 'Qwen/Qwen2.5-1.5B-Instruct-GGUF',
      filename: 'qwen2.5-1.5b-instruct-q4_k_m.gguf',
      sizeMb: 1065.6,
      badge: 'Smartest',
      description: 'Flagship small offline model (Apache 2.0). Best for 8 GB+ RAM devices.',
    ),
  ];
}

class LocalLlmService extends ChangeNotifier {
  static const _activePathKey = 'dgallery_local_llm_path';
  static const _activeNameKey = 'dgallery_local_llm_name';

  LlamaEngine? _engine;
  ChatSession? _session;

  String? activeModelPath;
  String? activeModelName;
  bool isLoaded = false;
  bool isLoading = false;
  bool isGenerating = false;

  String? downloadingModelId;
  double downloadProgress = 0.0;
  int downloadedBytes = 0;
  int totalBytes = 0;
  String? lastError;

  bool _cancelDownload = false;
  http.Client? _httpClient;
  final Set<String> downloadedFiles = {};

  Future<Directory> get _modelsDir async {
    final doc = await getApplicationDocumentsDirectory();
    final dir = Directory('${doc.path}/dgallery_models');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      activeModelPath = prefs.getString(_activePathKey);
      activeModelName = prefs.getString(_activeNameKey);
      await refreshDownloadedModels();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> refreshDownloadedModels() async {
    try {
      final dir = await _modelsDir;
      downloadedFiles.clear();
      if (await dir.exists()) {
        await for (final entity in dir.list()) {
          if (entity is File && entity.path.endsWith('.gguf')) {
            downloadedFiles.add(entity.uri.pathSegments.last);
          }
        }
      }
      if (activeModelPath != null && !await File(activeModelPath!).exists()) {
        activeModelPath = null;
        activeModelName = null;
        isLoaded = false;
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<String> pathForSpec(FreeLlmModelSpec spec) async {
    final dir = await _modelsDir;
    return '${dir.path}/${spec.filename}';
  }

  bool isSpecDownloaded(FreeLlmModelSpec spec) => downloadedFiles.contains(spec.filename);

  Future<bool> downloadModel(FreeLlmModelSpec spec) async {
    if (downloadingModelId != null) return false;
    downloadingModelId = spec.id;
    downloadProgress = 0;
    downloadedBytes = 0;
    totalBytes = (spec.sizeMb * 1024 * 1024).round();
    lastError = null;
    _cancelDownload = false;
    notifyListeners();

    final targetPath = await pathForSpec(spec);
    final partPath = '$targetPath.part';
    final partFile = File(partPath);
    IOSink? sink;

    try {
      _httpClient = http.Client();
      final req = http.Request('GET', Uri.parse(spec.downloadUrl));
      final res = await _httpClient!.send(req);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        lastError = 'Download failed (HTTP ${res.statusCode}). Check internet connection.';
        return false;
      }
      totalBytes = res.contentLength ?? totalBytes;
      sink = partFile.openWrite();
      await for (final chunk in res.stream) {
        if (_cancelDownload) {
          await sink.close();
          if (await partFile.exists()) await partFile.delete();
          lastError = 'Download canceled.';
          return false;
        }
        sink.add(chunk);
        downloadedBytes += chunk.length;
        if (totalBytes > 0) {
          downloadProgress = (downloadedBytes / totalBytes).clamp(0.0, 1.0);
        }
        notifyListeners();
      }
      await sink.flush();
      await sink.close();
      sink = null;

      await partFile.rename(targetPath);
      downloadedFiles.add(spec.filename);
      await loadModelFromPath(targetPath, displayName: spec.name);
      return true;
    } catch (e) {
      try {
        await sink?.close();
        if (await partFile.exists()) await partFile.delete();
      } catch (_) {}
      lastError = 'Download error: $e';
      return false;
    } finally {
      _httpClient?.close();
      _httpClient = null;
      downloadingModelId = null;
      notifyListeners();
    }
  }

  void cancelDownload() {
    _cancelDownload = true;
    _httpClient?.close();
  }

  Future<bool> pickCustomGguf() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.any,
        dialogTitle: 'Select a .gguf LLM model file',
      );
      if (picked.isEmpty || picked.first.path == null) return false;
      final path = picked.first.path!;
      if (!path.toLowerCase().endsWith('.gguf')) {
        lastError = 'Please select a valid .gguf model file.';
        notifyListeners();
        return false;
      }
      final name = picked.first.name.replaceAll(RegExp(r'\.gguf$', caseSensitive: false), '');
      return await loadModelFromPath(path, displayName: name);
    } catch (e) {
      lastError = 'Could not pick file: $e';
      notifyListeners();
      return false;
    }
  }

  Future<bool> loadModelFromPath(String path, {required String displayName}) async {
    isLoading = true;
    lastError = null;
    notifyListeners();
    try {
      await unloadModel();
      final engine = await LlamaEngine.load(
        LlamaModel(ModelSource.path(path)),
        params: const ModelParams(contextSize: 2048),
      );
      _engine = engine;
      _session = ChatSession(
        engine,
        systemPrompt:
            'You are DGallery Agent, a concise, helpful, offline photo & video editing assistant running locally inside the DGallery mobile app. Give short, practical answers, creative captions, reel ideas, titles, and editing tips.',
      );
      activeModelPath = path;
      activeModelName = displayName;
      isLoaded = true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_activePathKey, path);
      await prefs.setString(_activeNameKey, displayName);
      return true;
    } catch (e) {
      lastError = 'Could not load model: $e';
      isLoaded = false;
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> unloadModel() async {
    final old = _engine;
    _engine = null;
    _session = null;
    isLoaded = false;
    notifyListeners();
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  Future<void> deleteSpec(FreeLlmModelSpec spec) async {
    final p = await pathForSpec(spec);
    if (activeModelPath == p) {
      await unloadModel();
      activeModelPath = null;
      activeModelName = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_activePathKey);
      await prefs.remove(_activeNameKey);
    }
    final f = File(p);
    if (await f.exists()) await f.delete();
    downloadedFiles.remove(spec.filename);
    notifyListeners();
  }

  /// Ensures the selected model is loaded in RAM before generating.
  Future<bool> ensureLoaded() async {
    if (isLoaded && _session != null) return true;
    if (activeModelPath != null && await File(activeModelPath!).exists()) {
      return await loadModelFromPath(activeModelPath!, displayName: activeModelName ?? 'Local LLM');
    }
    return false;
  }

  /// Generates a concise reply on-device with zero API key or internet required.
  Future<String?> generateReply(
    String userPrompt, {
    String? galleryContext,
    void Function(String partial)? onToken,
  }) async {
    if (!await ensureLoaded() || _session == null) return null;
    isGenerating = true;
    notifyListeners();
    try {
      final prompt = galleryContext != null && galleryContext.isNotEmpty
          ? 'Context about the user\'s gallery:\n$galleryContext\n\nUser request: $userPrompt'
          : userPrompt;

      if (onToken != null) {
        final buf = StringBuffer();
        await for (final chunk in _session!.create(
          [LlamaTextContent(prompt)],
          enableThinking: false,
        )) {
          final piece = chunk.text;
          if (piece.isNotEmpty) {
            buf.write(piece);
            onToken(buf.toString());
          }
        }
        return buf.toString().trim();
      } else {
        final res = await _session!.send(prompt, enableThinking: false);
        return res.text.trim();
      }
    } catch (e) {
      lastError = 'Generation error: $e';
      return null;
    } finally {
      isGenerating = false;
      notifyListeners();
    }
  }

  /// Generates a catchy short title/caption using local LLM if ready, or smart built-in fallback.
  Future<String> suggestCreativeTitle({
    required String hint,
    bool isVideo = false,
  }) async {
    if (isLoaded || (activeModelPath != null && await File(activeModelPath!).exists())) {
      final reply = await generateReply(
        'Write ONE short catchy ${isVideo ? 'video reel title' : 'photo caption'} (max 5 words, no quotes, no hashtags) for: $hint',
      );
      if (reply != null && reply.trim().isNotEmpty) {
        return reply.split('\n').first.replaceAll('"', '').trim();
      }
    }
    return isVideo ? 'MOMENTS IN MOTION' : 'Captured Memories';
  }

  @override
  void dispose() {
    cancelDownload();
    _engine?.dispose();
    super.dispose();
  }
}
