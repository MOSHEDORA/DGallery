import 'package:material_ui/material_ui.dart';

import '../services/local_llm_service.dart';

class LocalLlmSheet extends StatelessWidget {
  final LocalLlmService llm;

  const LocalLlmSheet({super.key, required this.llm});

  static void show(BuildContext context, LocalLlmService llm) {
    llm.refreshDownloadedModels();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => LocalLlmSheet(llm: llm),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: llm,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          expand: false,
          builder: (_, sc) => ListView(
            controller: sc,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(99)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.memory_rounded, color: scheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Free Offline Local LLMs', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        Text('No API key · Runs directly on your phone via llama.cpp', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Active status bar
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: llm.isLoaded ? Colors.teal.withValues(alpha: 0.12) : scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: llm.isLoaded ? Colors.teal : scheme.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Row(
                  children: [
                    Icon(llm.isLoaded ? Icons.check_circle : Icons.bolt, color: llm.isLoaded ? Colors.teal : scheme.onSurfaceVariant, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        llm.isLoading
                            ? 'Loading model into memory…'
                            : llm.isLoaded
                                ? 'Active: ${llm.activeModelName} (100% offline)'
                                : llm.activeModelPath != null
                                    ? 'Downloaded: ${llm.activeModelName} (tap Load)'
                                    : 'Using fast built-in rules. Download a free HuggingFace model below for full AI chat & creative titles!',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                      ),
                    ),
                    if (llm.isLoaded)
                      TextButton(onPressed: llm.unloadModel, child: const Text('Unload', style: TextStyle(fontSize: 12))),
                  ],
                ),
              ),

              if (llm.lastError != null) ...[
                const SizedBox(height: 8),
                Text(llm.lastError!, style: TextStyle(color: scheme.error, fontSize: 12)),
              ],

              const SizedBox(height: 14),
              Text('HuggingFace Models (Free · Ungated)', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),

              for (final spec in FreeLlmModelSpec.catalog) ...[
                _ModelCard(spec: spec, llm: llm),
                const SizedBox(height: 8),
              ],

              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: llm.isLoading || llm.downloadingModelId != null ? null : llm.pickCustomGguf,
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('Import Custom .gguf Model File'),
              ),
              const SizedBox(height: 8),
              Text(
                'Models download directly from huggingface.co once and stay on your device for offline chat, captions, titles, and editing ideas.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ModelCard extends StatelessWidget {
  final FreeLlmModelSpec spec;
  final LocalLlmService llm;

  const _ModelCard({required this.spec, required this.llm});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final downloaded = llm.isSpecDownloaded(spec);
    final downloading = llm.downloadingModelId == spec.id;
    final isActive = llm.isLoaded && llm.activeModelName == spec.name;

    return Card(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: isActive ? Colors.teal : scheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(spec.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: scheme.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
                  child: Text(spec.badge, style: TextStyle(color: scheme.primary, fontSize: 10.5, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(spec.description, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            if (downloading) ...[
              LinearProgressIndicator(value: llm.downloadProgress, minHeight: 5),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(llm.downloadedBytes / (1024 * 1024)).toStringAsFixed(0)} / ${spec.sizeMb.toStringAsFixed(0)} MB (${(llm.downloadProgress * 100).round()}%)',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  TextButton(onPressed: llm.cancelDownload, child: const Text('Cancel', style: TextStyle(fontSize: 12))),
                ],
              ),
            ] else
              Row(
                children: [
                  Text('${spec.sizeMb.toStringAsFixed(0)} MB · GGUF', style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  if (downloaded) ...[
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Delete model',
                      onPressed: () => llm.deleteSpec(spec),
                      icon: Icon(Icons.delete_outline, size: 18, color: scheme.error),
                    ),
                    const SizedBox(width: 4),
                    FilledButton.tonal(
                      style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: isActive || llm.isLoading
                          ? null
                          : () async {
                              final p = await llm.pathForSpec(spec);
                              await llm.loadModelFromPath(p, displayName: spec.name);
                            },
                      child: Text(isActive ? 'Loaded' : 'Load'),
                    ),
                  ] else
                    FilledButton.icon(
                      style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: llm.downloadingModelId != null || llm.isLoading ? null : () => llm.downloadModel(spec),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Download'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
