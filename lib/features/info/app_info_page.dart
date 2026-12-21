import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/localization/app_lang.dart';

class AppInfoPage extends StatefulWidget {
  const AppInfoPage({super.key});

  @override
  State<AppInfoPage> createState() => _AppInfoPageState();
}

class _AppInfoPageState extends State<AppInfoPage> {
  static const String _supportEmail = 'afriadi689wira@gmail.com';
  static const Set<String> _productIds = {
    'support_tier_1',
    'support_tier_2',
    'support_tier_3',
  };

  static const int _greenThreshold = 15000;
  static const int _goldThreshold = 150000;
  static const int _platinumThreshold = 1000000;

  final InAppPurchase _iap = InAppPurchase.instance;
  final GlobalKey _cardBoundaryKey = GlobalKey();
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  List<ProductDetails> _products = [];
  bool _storeAvailable = false;

  int _totalAccumulatedRp = 0;
  int _highestCardTier = 0; // 0: Abu-abu, 1: Hijau, 2: Gold, 3: Platinum
  String _holderName = '';

  static const Color _darkGreen = Color(0xFF1E5641);
  static const Color _goldDark = Color(0xFFB8860B);

  @override
  void initState() {
    super.initState();
    _loadSupporterStatus();
    _initStore();
  }

  int _tierFromAmount(int totalRp) {
    if (totalRp >= _platinumThreshold) return 3;
    if (totalRp >= _goldThreshold) return 2;
    if (totalRp >= _greenThreshold) return 1;
    return 0;
  }

  int _nominalFromProductId(String productId) {
    switch (productId) {
      case 'support_tier_1':
        return 15000;
      case 'support_tier_2':
        return 50000;
      case 'support_tier_3':
        return 150000;
      default:
        return 15000;
    }
  }

  Future<void> _loadSupporterStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTotal = prefs.getInt('total_appreciation_rp') ?? 0;
    final legacySupporter = prefs.getBool('is_gold_supporter') ?? false;
    final savedTier = prefs.getInt('highest_card_tier') ?? (legacySupporter ? 1 : 0);
    final effectiveTier = math.max(savedTier, _tierFromAmount(savedTotal));
    final savedName = prefs.getString('card_holder_name') ?? '';

    if (effectiveTier >= 1) {
      AppLang.isAdFree.value = true;
    }
    if (!mounted) return;
    setState(() {
      _totalAccumulatedRp = savedTotal;
      _highestCardTier = effectiveTier;
      _holderName = savedName;
    });
  }
  Future<void> _recordPurchase(String productId) async {
    final prefs = await SharedPreferences.getInstance();
    final addedRp = _nominalFromProductId(productId);
    final newTotal = _totalAccumulatedRp + addedRp;
    final newTier = math.max(_highestCardTier, _tierFromAmount(newTotal));

    await prefs.setInt('total_appreciation_rp', newTotal);
    await prefs.setInt('highest_card_tier', newTier);
    if (newTier >= 1) {
      await prefs.setBool('is_gold_supporter', true);
      AppLang.isAdFree.value = true;
    }
    if (!mounted) return;
    setState(() {
      _totalAccumulatedRp = newTotal;
      _highestCardTier = newTier;
    });
    final code = AppLang.currentCode.value;
    final isId = code == 'id' || code == 'ms';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showAppreciationPrayerDialog(isId);
    });
  }

  Future<void> _initStore() async {
    _purchaseSub = _iap.purchaseStream.listen((purchases) async {
      for (final p in purchases) {
        if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
          await _recordPurchase(p.productID);
        }
        if (p.pendingCompletePurchase) {
          await _iap.completePurchase(p);
        }
      }
    });

    try {
      final available = await _iap.isAvailable();
      if (!available) return;
      final response = await _iap.queryProductDetails(_productIds);
      if (!mounted) return;
      setState(() {
        _storeAvailable = true;
        _products = response.productDetails..sort((a, b) => a.rawPrice.compareTo(b.rawPrice));
      });
    } catch (_) {}
  }

  Future<void> _buySupport(String productId) async {
    if (_storeAvailable && _products.isNotEmpty) {
      final match = _products.where((p) => p.id == productId).toList();
      if (match.isNotEmpty) {
        final param = PurchaseParam(productDetails: match.first);
        await _iap.buyNonConsumable(purchaseParam: param);
        return;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 3),
        content: Text('Google Play Billing Ready'),
      ),
    );
  }

  void _editHolderNameDialog() {
    final ctrl = TextEditingController(text: _holderName);
    final code = AppLang.currentCode.value;
    final title = (code == 'id' || code == 'ms') ? 'Nama Pemilik Kartu' : 'Cardholder Name';
    final hint = (code == 'id' || code == 'ms') ? 'Ketik nama Anda...' : 'Enter your name...';
    final saveText = (code == 'id' || code == 'ms') ? 'Simpan' : 'Save';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5)),
        content: TextField(
          controller: ctrl,
          maxLength: 28,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2E2E2E) : Theme.of(context).primaryColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final cleanName = ctrl.text.trim();
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('card_holder_name', cleanName);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) setState(() => _holderName = cleanName);
            },
            child: Text(saveText),
          ),
        ],
      ),
    );
  }
  Future<void> _sendCorrectionEmail() async {
    final uri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      queryParameters: {
        'subject': 'Correction / Feedback - ${AppLang.t('app_title')}',
      },
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } catch (_) {}
    await Clipboard.setData(const ClipboardData(text: _supportEmail));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(_supportEmail)),
      );
    }
  }

  void _showPrivacyPolicyDialog() {
    final code = AppLang.currentCode.value;
    final isId = code == 'id' || code == 'ms';
    final title = isId ? 'Kebijakan Privasi' : 'Privacy Policy';
    final body = isId
        ? '1. Data Lokasi (GPS): Quran Pintar hanya menggunakan akses lokasi secara lokal di perangkat Anda untuk menghitung jadwal waktu shalat dan arah kiblat yang akurat. Koordinat lokasi tidak pernah dikirim atau disimpan ke server eksternal.\n\n'
          '2. Penyimpanan Lokal: Pengaturan bahasa, penanda bacaan (bookmark), terakhir baca, nama pemilik kartu, dan daftar putar (playlist) disimpan sepenuhnya di memori perangkat Anda.\n\n'
          '3. Transaksi Apresiasi: Pembayaran dukungan aplikasi diproses secara aman melalui sistem Google Play Billing resmi tanpa menyimpan data kartu pembayaran Anda di dalam aplikasi.'
        : '1. Location Data (GPS): Quran Pintar uses location access strictly on your device to calculate accurate prayer times and Qibla direction. Your coordinates are never uploaded to external servers.\n\n'
          '2. Local Storage: Language preferences, bookmarks, last read positions, cardholder name, and custom playlists are stored locally on your device.\n\n'
          '3. Appreciation Purchases: Voluntary support transactions are processed securely via official Google Play Billing without storing any payment card details inside the app.';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        content: SingleChildScrollView(
          child: Text(body, style: const TextStyle(fontSize: 13.5, height: 1.5)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('close'))),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _purchaseSub?.cancel();
    super.dispose();
  }

  String _cardAssetPath() {
    switch (_highestCardTier) {
      case 1:
        return 'assets/cards/card_green.png';
      case 2:
        return 'assets/cards/card_gold.png';
      case 3:
        return 'assets/cards/card_platinum.png';
      default:
        return 'assets/cards/card_gray.png';
    }
  }

  Color _tierAccentColor() {
    switch (_highestCardTier) {
      case 1:
        return _darkGreen;
      case 2:
        return _goldDark;
      case 3:
        return const Color(0xFF455A64);
      default:
        return Colors.grey.shade600;
    }
  }

  String _tierBadgeLabel(bool isId) {
    switch (_highestCardTier) {
      case 1:
        return isId ? 'KARTU HIJAU • PENDUKUNG' : 'GREEN CARD • SUPPORTER';
      case 2:
        return isId ? 'KARTU GOLD • MITRA PENUH' : 'GOLD CARD • FULL PARTNER';
      case 3:
        return isId ? 'KARTU PLATINUM • PATRON UTAMA' : 'PLATINUM CARD • PATRON';
      default:
        return isId ? 'KARTU STANDAR' : 'STANDARD CARD';
    }
  }

  Map<String, dynamic> _progressData(bool isId) {
    if (_highestCardTier >= 3) {
      return {
        'ratio': 1.0,
        'label': isId ? 'Kartu Platinum Aktif Permanen • 100%' : 'Platinum Card Permanently Active • 100%',
      };
    }
    if (_highestCardTier == 2) {
      final pct = ((_totalAccumulatedRp / _platinumThreshold) * 100).clamp(0, 99).round();
      return {
        'ratio': (_totalAccumulatedRp / _platinumThreshold).clamp(0.0, 1.0),
        'label': isId ? 'Progres menuju Kartu Platinum: $pct%' : 'Progress to Platinum Card: $pct%',
      };
    }
    if (_highestCardTier == 1) {
      final pct = ((_totalAccumulatedRp / _goldThreshold) * 100).clamp(0, 99).round();
      return {
        'ratio': (_totalAccumulatedRp / _goldThreshold).clamp(0.0, 1.0),
        'label': isId ? 'Progres menuju Kartu Gold: $pct%' : 'Progress to Gold Card: $pct%',
      };
    }
    final pct = ((_totalAccumulatedRp / _greenThreshold) * 100).clamp(0, 99).round();
    return {
      'ratio': (_totalAccumulatedRp / _greenThreshold).clamp(0.0, 1.0),
      'label': isId ? 'Progres menuju Kartu Hijau: $pct%' : 'Progress to Green Card: $pct%',
    };
  }
  Future<void> _downloadCardImage(bool isId) async {
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final pngBytes = byteData.buffer.asUint8List();

      Directory targetDir;
      if (Platform.isAndroid && Directory('/storage/emulated/0/Download').existsSync()) {
        targetDir = Directory('/storage/emulated/0/Download');
      } else {
        targetDir = await getApplicationDocumentsDirectory();
      }
          final fileName = 'QuranPintar_Card_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File('${targetDir.path}/$fileName');
      await file.writeAsBytes(pngBytes, flush: true);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          content: Text(isId ? 'Kartu berhasil disimpan ke Download: $fileName' : 'Card saved to Downloads: $fileName'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isId ? 'Gagal menyimpan kartu' : 'Failed to save card')),
      );
    }
  }

  void _showAppreciationPrayerDialog(bool isId) {
    final brand = Theme.of(context).primaryColor;
    final accent = _tierAccentColor();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final donorGreet = _holderName.trim().isNotEmpty ? ' ${_holderName.trim()}' : '';

    final thankYouText = isId
        ? 'Terima kasih atas dukungan tulus Anda$donorGreet dalam menjaga keberlangsungan dan pengembangan aplikasi Quran Pintar agar tetap ringan serta nyaman digunakan umat.'
        : 'Thank you for your sincere support$donorGreet in sustaining and developing Quran Pintar so it remains lightweight and comfortable for everyone.';

    final prayerMeaning = isId
        ? '“Semoga Allah memberkahi keluarga dan harta Anda, melapangkan rezeki Anda, serta menjadikannya amal jariyah yang terus mengalir pahalanya. Aamiin.”'
        : '“May Allah bless your family and wealth, grant you abundant sustenance, and accept this as a continuous charity (Sadaqah Jariyah). Ameen.”';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.586,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        _cardAssetPath(),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withOpacity(0.06) : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: accent.withOpacity(0.5), width: 1.5),
                          ),
                        ),
                      ),
                      if (_holderName.trim().isNotEmpty)
                        Positioned(
                          left: 15,
                          right: 15,
                          bottom: 12,
                          child: Text(
                            _holderName.trim().toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFF8F9FA),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.3,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Jazakumullahu Khairan Katsiran',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? Colors.white : brand),
              ),
              const SizedBox(height: 8),
              Text(
                thankYouText,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, height: 1.45, color: isDark ? Colors.white70 : Colors.black87),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: brand.withOpacity(isDark ? 0.22 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: brand.withOpacity(0.25)),
                ),
                child: Column(
                  children: [
                    Text(
                      'بَارَكَ اللَّهُ لَكَ فِي أَهْلِكَ وَمَالِكَ، وَجَعَلَهُ فِي مِيزَانِ حَسَنَاتِكَ',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontFamily: 'LPMQ',
                        fontSize: 16.5,
                        height: 1.7,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : brand,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      prayerMeaning,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.8,
                        fontStyle: FontStyle.italic,
                        height: 1.45,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLang.t('close')),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: isDark ? const Color(0xFF2E2E2E) : brand,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _downloadCardImage(isId);
            },
            icon: const Icon(Icons.download_rounded, size: 17),
            label: Text(isId ? 'Unduh Kartu' : 'Download Card'),
          ),
        ],
      ),
    );
  }

  void _onCardTapped(bool isId) => _showAppreciationPrayerDialog(isId);

  Widget _buildSupporterCardSection() {
    final code = AppLang.currentCode.value;
    final isId = code == 'id' || code == 'ms';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = _tierAccentColor();
    final prog = _progressData(isId);
    final ratio = prog['ratio'] as double;
    final progLabel = prog['label'] as String;

    final cardTitle = AppLang.adsEnabled ? AppLang.t('sup_adfree_title') : AppLang.t('sup_title');
    final cardDesc = _highestCardTier >= 1
        ? AppLang.t('sup_gold_msg')
        : (AppLang.adsEnabled ? AppLang.t('sup_adfree_desc') : AppLang.t('sup_desc'));
    final actionBtnLabel = _highestCardTier >= 1
        ? AppLang.t('sup_again')
        : (isId ? 'Kirim Apresiasi & Dukungan' : 'Send Support & Appreciation');

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                InkWell(
                  onTap: _highestCardTier >= 1
                      ? _editHolderNameDialog
                      : () {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              title: Text(
                                isId ? 'Edit Nama Belum Aktif' : 'Edit Name Locked',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              content: Text(
                                isId
                                    ? 'Fitur Edit Nama akan otomatis aktif setelah Anda membuka Kartu Apresiasi terlebih dahulu.'
                                    : 'Edit Name will automatically unlock after you activate your Appreciation Card first.',
                                style: const TextStyle(fontSize: 13.5, height: 1.45),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('OK', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          );
                        },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.edit_outlined,
                          size: 14,
                          color: _highestCardTier >= 1 ? accent : Colors.grey.shade400,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _holderName.isEmpty
                              ? (isId ? 'Isi Nama' : 'Add Name')
                              : (isId ? 'Ubah Nama' : 'Edit Name'),
                          style: TextStyle(
                            color: _highestCardTier >= 1 ? accent : Colors.grey.shade400,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () async {
                    await _iap.restorePurchases();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        duration: const Duration(seconds: 3),
                        content: Text(isId ? 'Memeriksa riwayat kartu dari akun Google Play...' : 'Restoring card status from store account...'),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Text(
                      isId ? 'Pulihkan' : 'Restore',
                      style: TextStyle(color: accent, fontSize: 11.5, decoration: TextDecoration.underline),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GestureDetector(
              onTap: _highestCardTier >= 1 ? () => _onCardTapped(isId) : null,
              child: RepaintBoundary(
                key: _cardBoundaryKey,
                child: AspectRatio(
                  aspectRatio: 1.586,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          _cardAssetPath(),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withOpacity(0.05) : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: accent.withOpacity(0.45), width: 1.5),
                            ),
                          ),
                        ),
                        if (_highestCardTier >= 1 && _holderName.isNotEmpty)
                          Positioned(
                            left: 18,
                            right: 18,
                            bottom: 15,
                            child: Text(
                              _holderName.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFF8F9FA),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _tierBadgeLabel(isId),
                  style: TextStyle(color: accent, fontSize: 10.5, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              cardTitle,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              cardDesc,
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black87, fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 7,
                backgroundColor: accent.withOpacity(0.14),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              progLabel,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: accent),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? const Color(0xFF2C2C2C) : Theme.of(context).primaryColor,
                foregroundColor: Colors.white,
                side: isDark ? const BorderSide(color: Colors.white24, width: 1) : null,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => _showSupportOptionsSheet(isId),
              icon: const Icon(Icons.workspace_premium_rounded, size: 19),
              label: Text(actionBtnLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
            ),
          ],
        ),
      ),
    );
  }
  void _showSupportOptionsSheet(bool isId) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final brand = Theme.of(context).primaryColor;
    final tiers = [
      {
        'id': 'support_tier_1',
        'title': AppLang.t('sup_t1'),
        'desc': isId ? 'Membuka tingkat Kartu Hijau Pendukung' : 'Unlock Green Supporter Card tier',
        'price': 'Rp 15.000',
      },
      {
        'id': 'support_tier_2',
        'title': AppLang.t('sup_t2'),
        'desc': isId ? 'Percepat progres menuju Kartu Gold' : 'Boost progress toward Gold Card',
        'price': 'Rp 50.000',
      },
      {
        'id': 'support_tier_3',
        'title': AppLang.t('sup_t3'),
        'desc': isId ? 'Langsung membuka tingkat Kartu Gold' : 'Directly unlock Gold Card tier',
        'price': 'Rp 150.000',
      },
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppLang.t('sup_title'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ...tiers.map((tier) {
                final pid = tier['id']!;
                final prod = _products.where((p) => p.id == pid).toList();
                final displayPrice = prod.isNotEmpty ? prod.first.price : tier['price']!;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: brand.withOpacity(0.24)),
                  ),
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.workspace_premium_rounded, color: brand),
                    title: Text(tier['title']!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                    subtitle: Text(tier['desc']!, style: const TextStyle(fontSize: 11.5)),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white : brand,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        displayPrice,
                        style: TextStyle(color: isDark ? const Color(0xFF111111) : Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _buySupport(pid);
                    },
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final code = AppLang.currentCode.value;
    final isId = code == 'id' || code == 'ms';

    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('info_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSupporterCardSection(),
          _InfoCard(
            title: AppLang.t('info_2_t'),
            primary: primary,
            body: AppLang.t('info_2_b'),
          ),
          _InfoCard(
            title: AppLang.t('info_3_t'),
            primary: primary,
            body: AppLang.t('info_3_b'),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(AppLang.t('corr_title'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primary)),
                  const Divider(height: 18),
                  Text(
                    AppLang.t('corr_desc'),
                    style: const TextStyle(fontSize: 13.5, height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _sendCorrectionEmail,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: primary.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: primary.withOpacity(0.25)),
                      ),
                      child: Row(children: [
                        Icon(Icons.email_outlined, color: primary, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _supportEmail,
                            style: TextStyle(color: primary, fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                        ),
                        Icon(Icons.open_in_new_rounded, color: primary, size: 17),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              leading: Icon(Icons.privacy_tip_outlined, color: primary),
              title: Text(isId ? 'Kebijakan Privasi' : 'Privacy Policy', style: TextStyle(fontWeight: FontWeight.bold, color: primary)),
              subtitle: Text(isId ? 'Perlindungan data lokasi & privasi pengguna' : 'Location data & user privacy protection', style: const TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _showPrivacyPolicyDialog,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final String body;
  final Color primary;
  const _InfoCard({required this.title, required this.body, required this.primary});

  @override
  Widget build(BuildContext context) {
    final lines = body.split('\n').where((l) => l.trim().isNotEmpty).toList();
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primary)),
            const Divider(height: 18),
            ...lines.map((line) {
              final clean = line.replaceFirst(RegExp(r'^[•\-\s]+'), '');
              final match = RegExp(r'^(\d+\.)\s*(.*)$').firstMatch(clean);
              if (match != null) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        child: Text(match.group(1)!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: primary, height: 1.45)),
                      ),
                      Expanded(
                        child: Text(match.group(2)!, style: const TextStyle(fontSize: 13, height: 1.45)),
                      ),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(clean, style: const TextStyle(fontSize: 13, height: 1.45)),
              );
            }),
          ],
        ),
      ),
    );
  }
}
