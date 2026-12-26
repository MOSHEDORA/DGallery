import 'package:material_ui/material_ui.dart';

import '../services/background_scan_service.dart';

class BackgroundScanSheet extends StatelessWidget {
  final BackgroundScanService service;

  const BackgroundScanSheet({super.key, required this.service});

  static void show(BuildContext context, BackgroundScanService service) {
    service.reloadStatus();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BackgroundScanSheet(service: service),
    );
  }

  String _formatAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.battery_saver_rounded, color: scheme.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Low-Battery Background Scan',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Android WorkManager · Runs even when app is closed',
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Always-on safeguards info box
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.55)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.verified_user_outlined, size: 18, color: Color(0xFF14B8A6)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Battery safeguards always active: skips when battery or storage is low, processes small batches with 50ms CPU cooling pauses, works 100% offline with zero network wakeups, and saves every 5 items.',
                          style: TextStyle(fontSize: 11.8, color: scheme.onSurfaceVariant, height: 1.38),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Background Auto-Scan', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Auto-detect faces & GPS on photos and videos when closed', style: TextStyle(fontSize: 12)),
                  value: service.enabled,
                  onChanged: (v) => service.updateSettings(enabled: v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Only while charging', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Zero unplugged battery usage (recommended for 2,000+ libraries)', style: TextStyle(fontSize: 12)),
                  value: service.onlyWhileCharging,
                  onChanged: service.enabled ? (v) => service.updateSettings(onlyWhileCharging: v) : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Only when phone is idle', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: const Text('Waits until screen is off / device is resting', style: TextStyle(fontSize: 12)),
                  value: service.onlyWhenIdle,
                  onChanged: service.enabled ? (v) => service.updateSettings(onlyWhenIdle: v) : null,
                ),
                const SizedBox(height: 8),

                Text('Scan Interval', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: BackgroundScanService.intervalChoicesHours
                      .map((h) => ChoiceChip(
                            label: Text('Every ${h}h', style: const TextStyle(fontSize: 12)),
                            selected: service.intervalHours == h,
                            visualDensity: VisualDensity.compact,
                            onSelected: service.enabled ? (_) => service.updateSettings(intervalHours: h) : null,
                          ))
                      .toList(),
                ),
                const SizedBox(height: 12),

                Text('Max Items per Background Run', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: BackgroundScanService.batchChoices
                      .map((b) => ChoiceChip(
                            label: Text('$b items', style: const TextStyle(fontSize: 12)),
                            selected: service.batchSize == b,
                            visualDensity: VisualDensity.compact,
                            onSelected: service.enabled ? (_) => service.updateSettings(batchSize: b) : null,
                          ))
                      .toList(),
                ),
                const SizedBox(height: 16),

                if (service.lastRunAt != null || service.lastSummary != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Last background run${service.lastRunAt != null ? ' · ${_formatAgo(service.lastRunAt!)}' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                        if (service.lastSummary != null) ...[
                          const SizedBox(height: 2),
                          Text(service.lastSummary!, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final ok = await service.queueOneOffRunNow();
                      if (!context.mounted) return;
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            ok
                                ? 'Queued background scan (${service.batchSize} items). You can safely close the app!'
                                : 'Background scheduling is only available on Android devices.',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Queue Background Run Now'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
