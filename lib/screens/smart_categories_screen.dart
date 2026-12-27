import 'package:material_ui/material_ui.dart';

import '../models/gallery_models.dart';
import '../services/gallery_store.dart';
import '../services/smart_category_service.dart';
import '../widgets/photo_image.dart';

/// Dedicated Smart Categories hub showing auto-detected collections based on
/// available device images & videos (Aadhaar, PAN, Passports, QR Codes, UPI Payments,
/// Bills & Receipts, Tickets, Certificates, Notes, Food, Pets, Nature, Vehicles, etc.).
class SmartCategoriesScreen extends StatelessWidget {
  final GalleryStore store;

  const SmartCategoriesScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final active = store.activeItems;
        final scannedCount = active.where((m) => m.smartScanned).length;
        final totalCount = active.length;
        final summaries = store.smartCategorySummaries;

        final bySection = <SmartCategorySection, List<SmartCategorySummary>>{};
        for (final s in summaries) {
          bySection.putIfAbsent(s.meta.section, () => []).add(s);
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Smart Categories', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 36),
            children: [
              // Offline scan status & trigger card
              Card(
                elevation: 0,
                color: scheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_awesome_mosaic_outlined, color: scheme.primary, size: 19),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              store.isScanningCategories
                                  ? 'Categorizing… ${store.smartDone} / ${store.smartTotal}'
                                  : 'Auto-Categorize ($scannedCount / $totalCount scanned)',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                          ),
                          if (store.isScanningCategories)
                            TextButton(
                              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                              onPressed: store.stopSmartCategoryScan,
                              child: const Text('Stop', style: TextStyle(fontSize: 12)),
                            )
                          else
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                              onPressed: totalCount == 0
                                  ? null
                                  : () => store.analyzeSmartCategories(
                                        force: scannedCount >= totalCount && totalCount > 0,
                                      ),
                              child: Text(
                                scannedCount < totalCount ? 'Scan All' : 'Rescan',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '100% offline ML Kit OCR, QR/Barcode scanning & scene labeling detects Aadhaar, PAN, Passports, Driving Licences, QR & UPI payments, Bills, Tickets, Notes, Food, Pets, Nature, and more.\nPrivacy: raw text & QR payloads are never stored.',
                        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant, height: 1.35),
                      ),
                      if (store.smartFailedCount > 0) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Smart Category Scan Details'),
                              content: SelectableText(
                                store.lastSmartError ?? 'Unknown error',
                                style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                              ),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                              ],
                            ),
                          ),
                          child: Text(
                            'Skipped ${store.smartFailedCount} item(s) (tap for details)',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.error,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                      if (store.isScanningCategories && store.smartTotal > 0) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: store.smartDone / store.smartTotal,
                            minHeight: 5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              if (summaries.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
                  child: Column(
                    children: [
                      Icon(Icons.category_outlined, size: 42, color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
                      const SizedBox(height: 10),
                      Text(
                        scannedCount == 0
                            ? 'Tap "Scan All" to automatically organize your photos into QR codes, Aadhaar, PAN, documents, bills, food, pets, and more.'
                            : 'No matching smart categories found yet in scanned items.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                      ),
                    ],
                  ),
                )
              else
                for (final section in SmartCategorySection.values)
                  if ((bySection[section] ?? const []).isNotEmpty) ...[
                    Text(
                      SmartCategoryCatalog.sectionTitle(section),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: bySection[section]!.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: 1.15,
                      ),
                      itemBuilder: (_, i) {
                        final s = bySection[section]![i];
                        return GestureDetector(
                          onTap: () {
                            store.applyFilter(ActiveFilter(smartCategory: s.meta.id));
                            Navigator.pop(context);
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                DGalleryMediaImage(media: s.cover, thumbSize: 320),
                                Container(
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [Color(0xDE000000), Color(0x20000000)],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 10,
                                  left: 10,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: s.meta.color.withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(s.meta.icon, color: Colors.white, size: 17),
                                  ),
                                ),
                                Positioned(
                                  left: 10,
                                  right: 10,
                                  bottom: 10,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.meta.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        '${s.count} ${s.count == 1 ? 'item' : 'items'}',
                                        style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                  ],
            ],
          ),
        );
      },
    );
  }
}
