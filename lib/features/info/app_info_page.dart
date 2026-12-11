import 'package:flutter/material.dart';
import '../../core/localization/app_lang.dart';

class AppInfoPage extends StatelessWidget {
  const AppInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('info_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _InfoCard(
            title: AppLang.t('info_1_t'),
            primary: primary,
            body: AppLang.t('info_1_b'),
          ),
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
