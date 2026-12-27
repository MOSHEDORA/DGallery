import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/gallery_models.dart';

enum SmartCategorySection { docsAndIds, codesAndPayments, scenes }

class SmartCategoryMeta {
  final String id;
  final String label;
  final String shortLabel;
  final IconData icon;
  final SmartCategorySection section;
  final int colorHex;

  const SmartCategoryMeta({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.icon,
    required this.section,
    required this.colorHex,
  });

  Color get color => Color(colorHex);
}

/// Complete catalog of offline, auto-detected smart categories tailored for
/// everyday libraries including Indian IDs, QR/UPI payments, bills, and visual scenes.
class SmartCategoryCatalog {
  static const List<SmartCategoryMeta> all = [
    // --- IDs & Documents ---
    SmartCategoryMeta(
      id: 'aadhaar',
      label: 'Aadhaar Cards',
      shortLabel: 'Aadhaar',
      icon: Icons.badge_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFFEA580C,
    ),
    SmartCategoryMeta(
      id: 'pan_card',
      label: 'PAN Cards',
      shortLabel: 'PAN',
      icon: Icons.credit_card_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF0284C7,
    ),
    SmartCategoryMeta(
      id: 'passport',
      label: 'Passports',
      shortLabel: 'Passport',
      icon: Icons.menu_book_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF1D4ED8,
    ),
    SmartCategoryMeta(
      id: 'driving_license',
      label: 'Driving Licences',
      shortLabel: 'Licence',
      icon: Icons.directions_car_filled_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF0F766E,
    ),
    SmartCategoryMeta(
      id: 'voter_id',
      label: 'Voter IDs',
      shortLabel: 'Voter ID',
      icon: Icons.how_to_vote_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF7C3AED,
    ),
    SmartCategoryMeta(
      id: 'id_card',
      label: 'ID Cards',
      shortLabel: 'ID Cards',
      icon: Icons.perm_identity_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF4F46E5,
    ),
    SmartCategoryMeta(
      id: 'bill_receipt',
      label: 'Bills & Receipts',
      shortLabel: 'Bills',
      icon: Icons.receipt_long_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF059669,
    ),
    SmartCategoryMeta(
      id: 'ticket_pass',
      label: 'Tickets & Passes',
      shortLabel: 'Tickets',
      icon: Icons.confirmation_number_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFFD97706,
    ),
    SmartCategoryMeta(
      id: 'certificate',
      label: 'Certificates & Forms',
      shortLabel: 'Certificates',
      icon: Icons.workspace_premium_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFFB45309,
    ),
    SmartCategoryMeta(
      id: 'business_card',
      label: 'Business Cards',
      shortLabel: 'Cards',
      icon: Icons.contact_page_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF0E7490,
    ),
    SmartCategoryMeta(
      id: 'notes_text',
      label: 'Notes & Whiteboards',
      shortLabel: 'Notes',
      icon: Icons.sticky_note_2_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF65A30D,
    ),
    SmartCategoryMeta(
      id: 'document',
      label: 'Documents',
      shortLabel: 'Documents',
      icon: Icons.description_outlined,
      section: SmartCategorySection.docsAndIds,
      colorHex: 0xFF475569,
    ),

    // --- Codes & Payments ---
    SmartCategoryMeta(
      id: 'qr_code',
      label: 'QR Codes',
      shortLabel: 'QR Codes',
      icon: Icons.qr_code_2_rounded,
      section: SmartCategorySection.codesAndPayments,
      colorHex: 0xFF111827,
    ),
    SmartCategoryMeta(
      id: 'upi_payment',
      label: 'UPI & Payments',
      shortLabel: 'Payments',
      icon: Icons.currency_rupee_rounded,
      section: SmartCategorySection.codesAndPayments,
      colorHex: 0xFF16A34A,
    ),
    SmartCategoryMeta(
      id: 'barcode',
      label: 'Barcodes',
      shortLabel: 'Barcodes',
      icon: Icons.qr_code_scanner_rounded,
      section: SmartCategorySection.codesAndPayments,
      colorHex: 0xFF52525B,
    ),

    // --- Visual Scenes ---
    SmartCategoryMeta(
      id: 'food',
      label: 'Food & Drinks',
      shortLabel: 'Food',
      icon: Icons.restaurant_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFFE11D48,
    ),
    SmartCategoryMeta(
      id: 'pets_animals',
      label: 'Pets & Animals',
      shortLabel: 'Pets',
      icon: Icons.pets_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFFD97706,
    ),
    SmartCategoryMeta(
      id: 'nature',
      label: 'Nature & Outdoors',
      shortLabel: 'Nature',
      icon: Icons.park_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFF15803D,
    ),
    SmartCategoryMeta(
      id: 'flowers_plants',
      label: 'Flowers & Plants',
      shortLabel: 'Flowers',
      icon: Icons.local_florist_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFFDB2777,
    ),
    SmartCategoryMeta(
      id: 'vehicles',
      label: 'Vehicles',
      shortLabel: 'Vehicles',
      icon: Icons.directions_car_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFF2563EB,
    ),
    SmartCategoryMeta(
      id: 'celebration',
      label: 'Celebrations',
      shortLabel: 'Events',
      icon: Icons.celebration_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFF9333EA,
    ),
    SmartCategoryMeta(
      id: 'architecture',
      label: 'Buildings & Places',
      shortLabel: 'Buildings',
      icon: Icons.location_city_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFF0369A1,
    ),
    SmartCategoryMeta(
      id: 'fashion',
      label: 'Fashion & Style',
      shortLabel: 'Fashion',
      icon: Icons.checkroom_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFFC026D3,
    ),
    SmartCategoryMeta(
      id: 'sports',
      label: 'Sports & Fitness',
      shortLabel: 'Sports',
      icon: Icons.sports_cricket_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFF0D9488,
    ),
    SmartCategoryMeta(
      id: 'electronics',
      label: 'Tech & Gadgets',
      shortLabel: 'Tech',
      icon: Icons.devices_outlined,
      section: SmartCategorySection.scenes,
      colorHex: 0xFF334155,
    ),
  ];

  static final Map<String, SmartCategoryMeta> _byId = {
    for (final m in all) m.id: m,
  };

  static SmartCategoryMeta? byId(String id) => _byId[id];

  static String labelFor(String id) => _byId[id]?.label ?? id;

  static String shortLabelFor(String id) => _byId[id]?.shortLabel ?? id;

  static String sectionTitle(SmartCategorySection s) => switch (s) {
        SmartCategorySection.docsAndIds => 'IDs & Documents',
        SmartCategorySection.codesAndPayments => 'Codes & Payments',
        SmartCategorySection.scenes => 'Scenes & Objects',
      };
}

class DetectedBarcodeSignal {
  final bool isQr;
  final String? rawValue;

  const DetectedBarcodeSignal({required this.isQr, this.rawValue});
}

class DetectedLabelSignal {
  final String label;
  final double confidence;

  const DetectedLabelSignal({required this.label, required this.confidence});
}

/// Pure, privacy-first, unit-testable classifier.
/// Raw OCR text and QR payloads are inspected strictly in memory and NEVER persisted.
class SmartCategoryClassifier {
  static List<String> classify({
    required String ocrText,
    List<DetectedBarcodeSignal> barcodes = const [],
    List<DetectedLabelSignal> labels = const [],
    String fileName = '',
    String folderName = '',
    int textBlockCount = 0,
    bool isScreenshot = false,
  }) {
    final cats = <String>{};
    final lowerText = ocrText.toLowerCase();
    final upperText = ocrText.toUpperCase();
    final nameHint = '$fileName $folderName'.toLowerCase();
    final wordCount = ocrText.trim().isEmpty
        ? 0
        : ocrText.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

    // --- 1. QR Codes & Barcodes ---
    for (final bc in barcodes) {
      final raw = (bc.rawValue ?? '').toLowerCase();
      if (bc.isQr) {
        cats.add('qr_code');
        if (raw.startsWith('upi://') ||
            raw.contains('pa=') ||
            raw.contains('paytm') ||
            raw.contains('phonepe') ||
            raw.contains('gpay') ||
            raw.contains('bhim')) {
          cats.add('upi_payment');
        }
        // Aadhaar Secure QR XML / UIDAI markers
        if (raw.contains('printletterbarcodedata') || raw.contains('uidai') || raw.contains('aadhaar')) {
          cats.add('aadhaar');
          cats.add('id_card');
          cats.add('document');
        }
      } else {
        cats.add('barcode');
      }
    }

    // --- 2. Filename / Folder Fast Signals ---
    if (RegExp(r'\b(aadha?r|uidai)\b').hasMatch(nameHint)) {
      cats.addAll(const ['aadhaar', 'id_card', 'document']);
    }
    if (RegExp(r'\bpan[_\s-]?card\b').hasMatch(nameHint)) {
      cats.addAll(const ['pan_card', 'id_card', 'document']);
    }
    if (RegExp(r'\bpassport\b').hasMatch(nameHint)) {
      cats.addAll(const ['passport', 'id_card', 'document']);
    }
    if (RegExp(r'\b(qr[_\s-]?code|qrcode)\b').hasMatch(nameHint)) {
      cats.add('qr_code');
    }
    if (RegExp(r'\b(receipt|invoice|bill)\b').hasMatch(nameHint)) {
      cats.addAll(const ['bill_receipt', 'document']);
    }
    if (RegExp(r'\b(ticket|boarding[_\s-]?pass)\b').hasMatch(nameHint)) {
      cats.addAll(const ['ticket_pass', 'document']);
    }
    if (RegExp(r'\b(driving[_\s-]?licen[cs]e|dl[_\s-]?card)\b').hasMatch(nameHint)) {
      cats.addAll(const ['driving_license', 'id_card', 'document']);
    }
    if (RegExp(r'\b(voter[_\s-]?id|epic[_\s-]?card)\b').hasMatch(nameHint)) {
      cats.addAll(const ['voter_id', 'id_card', 'document']);
    }

    // --- 3. Indian IDs & Official Documents (OCR) ---
    final hasAadhaarNum = RegExp(r'\b[2-9]\d{3}[\s-]\d{4}[\s-]\d{4}\b').hasMatch(ocrText) ||
        RegExp(r'\b(x{4}|X{4}|\*{4})[\s-]?(x{4}|X{4}|\*{4})[\s-]?\d{4}\b').hasMatch(ocrText);
    final hasAadhaarWords = RegExp(
      r'\b(aadha?r|uidai|unique\s+identification|mera\s+aadha?r|meri\s+pehchaan|enrolment\s+no|vid\s*:?\s*\d{4})\b',
    ).hasMatch(lowerText);
    final hasGovtIndia = RegExp(r'\b(government\s+of\s+india|govt\.?\s+of\s+india)\b').hasMatch(lowerText);
    if (hasAadhaarWords || (hasAadhaarNum && (hasGovtIndia || lowerText.contains('year of birth') || lowerText.contains('dob') || lowerText.contains('help@uidai')))) {
      cats.addAll(const ['aadhaar', 'id_card', 'document']);
    }

    final hasPanNum = RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b').hasMatch(upperText);
    final hasPanWords = RegExp(
      r'\b(income\s+tax\s+department|permanent\s+account\s+number|pan\s+card|e-pan)\b',
    ).hasMatch(lowerText);
    if (hasPanWords || (hasPanNum && hasGovtIndia)) {
      cats.addAll(const ['pan_card', 'id_card', 'document']);
    }

    final hasPassportMrz = RegExp(r'P<[A-Z]{3}[A-Z<]{5,}').hasMatch(upperText);
    final hasPassportWords = RegExp(
      r'\b(passport|republic\s+of\s+india|passport\s+no|date\s+of\s+expiry|place\s+of\s+issue)\b',
    ).hasMatch(lowerText);
    if (hasPassportMrz || (hasPassportWords && (lowerText.contains('nationality') || lowerText.contains('passport no') || lowerText.contains('republic of india')))) {
      cats.addAll(const ['passport', 'id_card', 'document']);
    }

    final hasDlWords = RegExp(
      r'\b(driving\s+licen[cs]e|union\s+of\s+india|motor\s+vehicles?|transport\s+department|dl\s*no|non-transport|lmv|mcwg)\b',
    ).hasMatch(lowerText);
    if (hasDlWords && (lowerText.contains('licen') || lowerText.contains('valid till') || lowerText.contains('dl no') || lowerText.contains('lmv'))) {
      cats.addAll(const ['driving_license', 'id_card', 'document']);
    }

    final hasVoterWords = RegExp(
      r'\b(election\s+commission\s+of\s+india|elector.?s\s+photo\s+identity|epic\s+no|voter\s+id)\b',
    ).hasMatch(lowerText);
    if (hasVoterWords) {
      cats.addAll(const ['voter_id', 'id_card', 'document']);
    }

    // Generic student / employee / health ID cards
    if (RegExp(r'\b(identity\s+card|id\s+card|student\s+id|employee\s+id|abha|ayushman\s+bharat|health\s+id)\b').hasMatch(lowerText)) {
      cats.addAll(const ['id_card', 'document']);
    }

    // --- 4. UPI & Payment Screenshots ---
    if (RegExp(
      r'\b(upi\s*(?:id|ref|transaction)?|phonepe|google\s*pay|gpay|paytm|bhim|utr\s*no|paid\s+to|payment\s+successful|money\s+sent|debited\s+from|credited\s+to|scan\s+and\s+pay|scan\s+any\s+upi)\b',
    ).hasMatch(lowerText)) {
      cats.add('upi_payment');
      if (lowerText.contains('scan and pay') || lowerText.contains('scan any upi')) {
        cats.add('qr_code');
      }
    }

    // --- 5. Bills, Invoices & Receipts ---
    var billScore = 0;
    if (RegExp(r'\b(tax\s+invoice|invoice|receipt|bill\s+no|cash\s+memo|order\s+summary|order\s+id)\b').hasMatch(lowerText)) {
      billScore += 2;
    }
    if (RegExp(r'\b(gstin|cgst|sgst|igst|vat|subtotal|sub\s*total|grand\s+total|total\s+amount|amount\s+paid|balance\s+due|net\s+payable)\b').hasMatch(lowerText)) {
      billScore += 2;
    }
    if (RegExp(r'(₹|rs\.?\s*\d|inr\s*\d|\$\s*\d+\.\d{2})').hasMatch(lowerText)) {
      billScore += 1;
    }
    if (billScore >= 3) {
      cats.addAll(const ['bill_receipt', 'document']);
    }

    // --- 6. Tickets & Boarding Passes ---
    if (RegExp(
      r'\b(boarding\s+pass|e-ticket|pnr|irctc|indigo|air\s+india|spicejet|vistara|flight\s+no|train\s+no|seat\s+no|coach|berth|gate\s+\w+|departure|arrival|bookmyshow)\b',
    ).hasMatch(lowerText)) {
      final strongTicket = RegExp(r'\b(boarding\s+pass|pnr|irctc|e-ticket|bookmyshow|train\s+no|flight\s+no)\b').hasMatch(lowerText);
      if (strongTicket || lowerText.contains('seat')) {
        cats.addAll(const ['ticket_pass', 'document']);
      }
    }

    // --- 7. Certificates, Marksheets & Forms ---
    if (RegExp(
      r'\b(certificate\s+of|hereby\s+certif|marksheet|statement\s+of\s+marks|university|examination|roll\s+no|degree|diploma|offer\s+letter|application\s+form|acknowledgement)\b',
    ).hasMatch(lowerText)) {
      cats.addAll(const ['certificate', 'document']);
    }

    // --- 8. Business Cards ---
    final hasEmail = RegExp(r'[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}').hasMatch(lowerText);
    final hasPhone = RegExp(r'(\+?\d{1,3}[\s-]?)?[6-9]\d{4}[\s-]?\d{5}|\b\d{3}[\s-]\d{3}[\s-]\d{4}\b').hasMatch(ocrText);
    if (!cats.contains('document') && hasEmail && hasPhone && wordCount >= 4 && wordCount <= 55) {
      cats.add('business_card');
    }

    // --- 9. General Documents & Notes ---
    if (!cats.contains('document') && !cats.contains('upi_payment') && !cats.contains('business_card')) {
      final docSignals = RegExp(
        r'\b(dear\s+sir|terms\s+and\s+conditions|agreement|statement|bank|account\s+no|ifsc|signature|authorized|policy|summary|chapter|report|table\s+of\s+contents)\b',
      ).hasMatch(lowerText);
      if (docSignals && wordCount >= 18) {
        cats.add('document');
      } else if (!isScreenshot && wordCount >= 22 && textBlockCount >= 3) {
        cats.add('notes_text');
      }
    }

    // --- 10. Visual Scene Labels (ML Kit Image Labeling) ---
    for (final item in labels) {
      if (item.confidence < 0.60) continue;
      final l = item.label.toLowerCase();
      if (_matchesAny(l, const ['food', 'meal', 'dish', 'cuisine', 'dessert', 'cake', 'pizza', 'burger', 'drink', 'coffee', 'tea', 'fruit', 'vegetable', 'snack', 'fast food', 'soup', 'rice', 'noodle', 'bread', 'baked goods', 'juice', 'restaurant', 'ice cream', 'chocolate'])) {
        cats.add('food');
      }
      if (_matchesAny(l, const ['dog', 'cat', 'pet', 'puppy', 'kitten', 'bird', 'horse', 'cow', 'wildlife', 'animal', 'rabbit', 'squirrel', 'fish', 'butterfly', 'deer'])) {
        cats.add('pets_animals');
      }
      if (_matchesAny(l, const ['nature', 'landscape', 'mountain', 'forest', 'jungle', 'tree', 'sky', 'cloud', 'sunset', 'sunrise', 'beach', 'ocean', 'sea', 'river', 'lake', 'waterfall', 'field', 'meadow', 'valley', 'hill', 'desert', 'outdoor', 'park'])) {
        cats.add('nature');
      }
      if (_matchesAny(l, const ['flower', 'petal', 'plant', 'rose', 'blossom', 'flora', 'bouquet', 'garden', 'leaf', 'cactus', 'tulip', 'lotus'])) {
        cats.add('flowers_plants');
      }
      if (_matchesAny(l, const ['car', 'vehicle', 'automobile', 'motorcycle', 'scooter', 'bicycle', 'bike', 'bus', 'train', 'airplane', 'aircraft', 'boat', 'ship', 'truck', 'traffic', 'wheel', 'tire', 'van'])) {
        cats.add('vehicles');
      }
      if (_matchesAny(l, const ['wedding', 'bride', 'groom', 'ceremony', 'party', 'festival', 'fireworks', 'balloon', 'birthday', 'concert', 'crowd', 'event', 'celebration', 'sparkler'])) {
        cats.add('celebration');
      }
      if (_matchesAny(l, const ['building', 'architecture', 'temple', 'church', 'mosque', 'palace', 'castle', 'tower', 'skyscraper', 'bridge', 'monument', 'street', 'road', 'city', 'stadium', 'house', 'roof', 'arch', 'statue'])) {
        cats.add('architecture');
      }
      if (_matchesAny(l, const ['dress', 'saree', 'fashion', 'clothing', 'jeans', 'shirt', 'shoe', 'footwear', 'bag', 'handbag', 'jewelry', 'necklace', 'watch', 'sunglasses', 'glasses', 'hat', 'cap', 'cosmetics'])) {
        cats.add('fashion');
      }
      if (_matchesAny(l, const ['sport', 'cricket', 'soccer', 'football', 'basketball', 'tennis', 'badminton', 'gym', 'fitness', 'workout', 'swimming', 'running', 'yoga', 'athlete', 'ball'])) {
        cats.add('sports');
      }
      if (_matchesAny(l, const ['laptop', 'computer', 'keyboard', 'phone', 'smartphone', 'gadget', 'electronics', 'camera', 'television', 'monitor', 'headphones', 'speaker', 'tablet', 'console'])) {
        cats.add('electronics');
      }
      // Visual document / paper fallback from ML Kit image labeler
      if (_matchesAny(l, const ['paper', 'document', 'receipt', 'poster', 'flyer', 'book', 'magazine', 'newspaper']) &&
          wordCount >= 8 &&
          !cats.contains('document') &&
          !cats.contains('notes_text')) {
        cats.add('document');
      }
    }

    // Order by catalog order so chips stay consistent across the app
    return [
      for (final meta in SmartCategoryCatalog.all)
        if (cats.contains(meta.id)) meta.id,
    ];
  }

  static bool _matchesAny(String label, List<String> keywords) {
    for (final k in keywords) {
      if (label == k || label.contains(k)) return true;
    }
    return false;
  }
}

class SmartScanResult {
  final List<String> categories;
  final bool failed;
  final String? errorMessage;

  const SmartScanResult({
    required this.categories,
    this.failed = false,
    this.errorMessage,
  });

  const SmartScanResult.error(String message)
      : categories = const [],
        failed = true,
        errorMessage = message;
}

/// Runs 100% offline ML Kit OCR + QR/Barcode Scanning + Image Labeling on a photo or
/// video frame and discards all raw text/QR payloads immediately after classifying.
class SmartCategoryScanner {
  TextRecognizer? _textRecognizer;
  BarcodeScanner? _barcodeScanner;
  ImageLabeler? _imageLabeler;

  TextRecognizer get _ocr => _textRecognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
  BarcodeScanner get _barcodes => _barcodeScanner ??= BarcodeScanner(formats: const [BarcodeFormat.all]);
  ImageLabeler get _labeler =>
      _imageLabeler ??= ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.60));

  Future<SmartScanResult> analyzeMedia(GalleryMedia media, {int? videoFrameUs}) async {
    File? tempFile;
    try {
      File? targetFile;
      final entity = media.assetEntity;

      if (entity != null) {
        if (media.isVideo) {
          const maxFrameUs = 2000000000;
          final safeFrame = (videoFrameUs ?? (media.durationSeconds >= 3 ? 1000000 : 0)).clamp(0, maxFrameUs);
          final bytes = await entity.thumbnailDataWithOption(
            ThumbnailOption(
              size: const ThumbnailSize(960, 960),
              format: ThumbnailFormat.jpeg,
              quality: 88,
              frame: safeFrame,
            ),
          );
          if (bytes != null && bytes.isNotEmpty) {
            final tmp = await getTemporaryDirectory();
            tempFile = File('${tmp.path}/dgallery_smart_${DateTime.now().microsecondsSinceEpoch}.jpg');
            await tempFile.writeAsBytes(bytes, flush: true);
            targetFile = tempFile;
          }
        } else {
          // Use upright 1080px JPEG thumbnail for fast OCR & QR reading (crisp enough for Aadhaar/PAN/QR)
          final bytes = await entity.thumbnailDataWithOption(
            const ThumbnailOption(
              size: ThumbnailSize(1080, 1080),
              format: ThumbnailFormat.jpeg,
              quality: 90,
            ),
          );
          if (bytes != null && bytes.isNotEmpty) {
            final tmp = await getTemporaryDirectory();
            tempFile = File('${tmp.path}/dgallery_smart_${DateTime.now().microsecondsSinceEpoch}.jpg');
            await tempFile.writeAsBytes(bytes, flush: true);
            targetFile = tempFile;
          } else {
            targetFile = await entity.file ?? await entity.originFile;
          }
        }
      } else if (media.localFilePath != null && !media.isVideo) {
        final candidate = File(media.localFilePath!);
        if (await candidate.exists()) targetFile = candidate;
      }

      if (targetFile == null || !await targetFile.exists()) {
        // Still apply filename/folder heuristics if file bytes aren't readable
        final fallback = SmartCategoryClassifier.classify(
          ocrText: '',
          fileName: media.title,
          folderName: media.deviceAlbum,
          isScreenshot: media.category == 'Screenshot',
        );
        return SmartScanResult(categories: fallback);
      }

      final input = InputImage.fromFilePath(targetFile.path);
      var anySucceeded = false;
      String? lastErr;

      // 1. Offline Barcode / QR Scan
      final bcSignals = <DetectedBarcodeSignal>[];
      try {
        final detected = await _barcodes.processImage(input);
        anySucceeded = true;
        for (final b in detected) {
          bcSignals.add(DetectedBarcodeSignal(
            isQr: b.format == BarcodeFormat.qrCode,
            rawValue: b.rawValue,
          ));
        }
      } catch (e) {
        lastErr = e.toString();
        _resetBarcode();
      }

      // 2. Offline OCR Text Recognition (skip on videos unless needed? still fast!)
      var ocrText = '';
      var blockCount = 0;
      try {
        final rec = await _ocr.processImage(input);
        anySucceeded = true;
        ocrText = rec.text;
        blockCount = rec.blocks.length;
      } catch (e) {
        lastErr ??= e.toString();
        _resetOcr();
      }

      // 3. Offline Image Labeling (400+ everyday scenes & objects)
      final labelSignals = <DetectedLabelSignal>[];
      try {
        final detectedLabels = await _labeler.processImage(input);
        anySucceeded = true;
        for (final l in detectedLabels) {
          labelSignals.add(DetectedLabelSignal(label: l.label, confidence: l.confidence));
        }
      } catch (e) {
        lastErr ??= e.toString();
        _resetLabeler();
      }

      if (!anySucceeded) {
        return SmartScanResult.error(lastErr ?? 'Could not analyze image');
      }

      final cats = SmartCategoryClassifier.classify(
        ocrText: ocrText,
        barcodes: bcSignals,
        labels: labelSignals,
        fileName: media.title,
        folderName: media.deviceAlbum,
        textBlockCount: blockCount,
        isScreenshot: media.category == 'Screenshot',
      );
      return SmartScanResult(categories: cats);
    } catch (e) {
      return SmartScanResult.error(e.toString());
    } finally {
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  void _resetOcr() {
    final old = _textRecognizer;
    _textRecognizer = null;
    try {
      old?.close();
    } catch (_) {}
  }

  void _resetBarcode() {
    final old = _barcodeScanner;
    _barcodeScanner = null;
    try {
      old?.close();
    } catch (_) {}
  }

  void _resetLabeler() {
    final old = _imageLabeler;
    _imageLabeler = null;
    try {
      old?.close();
    } catch (_) {}
  }

  void dispose() {
    _resetOcr();
    _resetBarcode();
    _resetLabeler();
  }
}
