import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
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
  static const Set<String> _productIds = {'support_tier_1', 'support_tier_2', 'support_tier_3'};

  final InAppPurchase _iap = InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  List<ProductDetails> _products = [];
  bool _storeAvailable = false;
  bool _isSupporter = false;
  String _supporterTier = '';

  static const Color _darkGreen = Color(0xFF1E5641);
  static const Color _goldDark = Color(0xFFB8860B);
  static const Color _goldLight = Color(0xFFE6C25A);

  @override
  void initState() {
    super.initState();
    _loadSupporterStatus();
    _initStore();
  }

  Future<void> _loadSupporterStatus() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isSupporter = prefs.getBool('is_gold_supporter') ?? false;
      _supporterTier = prefs.getString('gold_supporter_tier') ?? '';
    });
  }

  Future<void> _activateGoldCard(String tierLabel) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_gold_supporter', true);
    await prefs.setString('gold_supporter_tier', tierLabel);
    AppLang.isAdFree.value = true;
    if (!mounted) return;
    setState(() {
      _isSupporter = true;
      _supporterTier = tierLabel;
    });
  }

  Future<void> _initStore() async {
    _purchaseSub = _iap.purchaseStream.listen((purchases) async {
      for (final p in purchases) {
        if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
          await _activateGoldCard(p.productID);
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
        await _iap.buyConsumable(purchaseParam: param, autoConsume: true);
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

  void _showRepeatSupportSheet() {
    final tiers = [
      {'id': 'support_tier_1', 'title': AppLang.t('sup_t1'), 'price': 'Rp 15.000'},
      {'id': 'support_tier_2', 'title': AppLang.t('sup_t2'), 'price': 'Rp 50.000'},
      {'id': 'support_tier_3', 'title': AppLang.t('sup_t3'), 'price': 'Rp 150.000'},
    ];
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(AppLang.t('sup_again'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...tiers.map((tier) {
              final pid = tier['id']!;
              final prod = _products.where((p) => p.id == pid).toList();
              final displayPrice = prod.isNotEmpty ? prod.first.price : tier['price']!;
              return ListTile(
                leading: const Icon(Icons.workspace_premium_rounded, color: _goldDark),
                title: Text(tier['title']!, style: const TextStyle(fontWeight: FontWeight.w600)),
                trailing: Text(displayPrice, style: const TextStyle(fontWeight: FontWeight.bold, color: _darkGreen)),
                onTap: () {
                  Navigator.pop(ctx);
                  _buySupport(pid);
                },
              );
            }),
          ]),
        ),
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

  @override
  void dispose() {
    _purchaseSub?.cancel();
    super.dispose();
  }
  Widget _buildSupportOrGoldCard() {
    if (_isSupporter) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_goldDark, _goldLight, Color(0xFFC59B27)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: _goldDark.withOpacity(0.32), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _GoldCardPatternPainter())),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: Colors.white.withOpacity(0.25), shape: BoxShape.circle),
                        child: const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppLang.t('app_title'),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            Text(
                              _supporterTier.isEmpty ? 'GOLD CARD • AD-FREE' : 'GOLD CARD • $_supporterTier',
                              style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.8),
                            ),
                          ],
                        ),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Text(
                      AppLang.t('sup_gold_msg'),
                      style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.45, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white70),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        ),
                        onPressed: _showRepeatSupportSheet,
                        icon: const Icon(Icons.favorite_border_rounded, size: 15),
                        label: Text(AppLang.t('sup_again'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tiers = [
      {'id': 'support_tier_1', 'title': AppLang.t('sup_t1'), 'price': 'Rp 15.000'},
      {'id': 'support_tier_2', 'title': AppLang.t('sup_t2'), 'price': 'Rp 50.000'},
      {'id': 'support_tier_3', 'title': AppLang.t('sup_t3'), 'price': 'Rp 150.000'},
    ];

    final cardTitle = AppLang.adsEnabled ? AppLang.t('sup_adfree_title') : AppLang.t('sup_title');
    final cardDesc = AppLang.adsEnabled ? AppLang.t('sup_adfree_desc') : AppLang.t('sup_desc');
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_darkGreen, Color(0xFF2E7D5B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _GoldCardPatternPainter())),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Icon(Icons.workspace_premium_rounded, color: Color(0xFFFFD54F), size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        cardTitle,
                        style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                    InkWell(
                      onTap: () => _iap.restorePurchases(),
                      child: const Text('Restore', style: TextStyle(color: Colors.white70, fontSize: 11, decoration: TextDecoration.underline)),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    cardDesc,
                    style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: tiers.map((tier) {
                      final pid = tier['id']!;
                      final prod = _products.where((p) => p.id == pid).toList();
                      final displayPrice = prod.isNotEmpty ? prod.first.price : tier['price']!;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _darkGreen,
                              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => _buySupport(pid),
                            child: Column(children: [
                              Text(displayPrice, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                              const SizedBox(height: 2),
                              Text(tier['title']!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9.5, color: Colors.black54)),
                            ]),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('info_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSupportOrGoldCard(),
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
            Text(body, style: const TextStyle(fontSize: 13.5, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

class _GoldCardPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    const spacing = 36.0;
    for (double x = size.width * 0.42; x < size.width + spacing; x += spacing) {
      for (double y = 0; y < size.height + spacing; y += spacing) {
        final c = Offset(x, y);
        canvas.drawCircle(c, 13, p);
        final path = Path();
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          final r = i.isEven ? 15.0 : 7.0;
          final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GoldCardPatternPainter oldDelegate) => false;
}
