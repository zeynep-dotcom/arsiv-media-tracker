import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';

enum _PaymentPlan {
  monthly('Aylık', '49,90 TL / ay'),
  yearly('Yıllık', '399,90 TL / yıl');

  const _PaymentPlan(this.label, this.price);
  final String label;
  final String price;
}

/// Hafta 4 mock akışı: ödeme servisi çağrılmaz, kullanıcı planı değiştirilmez.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  _PaymentPlan _plan = _PaymentPlan.monthly;
  bool _busy = false;
  bool _success = false;

  Future<void> _pay() async {
    if (_busy || _success) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _success = true;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Premium')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: _success ? _successContent() : _paymentContent(),
        ),
      ),
    ),
  );

  List<Widget> _paymentContent() => [
    const Icon(Icons.workspace_premium, size: 64, color: AppColors.gold),
    const SizedBox(height: 16),
    const Text('ARŞİV Premium',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
    const SizedBox(height: 12),
    const Text(
      'Bu bir demo ödeme akışıdır. Gerçek para çekilmez '
      've üyeliğin değişmez. Fiyatlar örnektir.',
      textAlign: TextAlign.center,
      style: TextStyle(color: AppColors.textSecondary, height: 1.5),
    ),
    const SizedBox(height: 24),
    const Text('Plan seç',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    const SizedBox(height: 12),
    for (final plan in _PaymentPlan.values) ...[
      Semantics(
        selected: _plan == plan,
        button: true,
        child: Material(
          color: _plan == plan ? AppColors.cardHigh : AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: _plan == plan ? AppColors.gold : AppColors.divider,
            ),
          ),
          child: ListTile(
            enabled: !_busy,
            leading: Icon(
              _plan == plan ? Icons.radio_button_checked : Icons.radio_button_off,
              color: AppColors.gold,
            ),
            title: Text(plan.label),
            subtitle: Text(plan.price),
            onTap: _busy ? null : () => setState(() => _plan = plan),
          ),
        ),
      ),
      const SizedBox(height: 12),
    ],
    const SizedBox(height: 12),
    const Text('Premium özellikleri',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    const SizedBox(height: 8),
    for (final feature in const [
      'Sınırsız kütüphane',
      'Gelişmiş istatistikler',
      'Reklamsız kullanım',
    ])
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.check, color: AppColors.gold),
        title: Text(feature),
      ),
    const SizedBox(height: 24),
    FilledButton(
      onPressed: _busy ? null : _pay,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: _busy
            ? const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  semanticsLabel: 'Demo ödeme işleniyor',
                ),
              )
            : const Text('Demo ödemeyi tamamla'),
      ),
    ),
  ];

  List<Widget> _successContent() => [
    const SizedBox(height: 48),
    const Icon(Icons.check_circle_outline, size: 80, color: AppColors.green),
    const SizedBox(height: 24),
    const Text('Demo ödeme tamamlandı',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
    const SizedBox(height: 16),
    Text('${_plan.label} plan seçildi.', textAlign: TextAlign.center),
    const SizedBox(height: 8),
    const Text(
      'Gerçek ödeme yapılmadı. Premium üyelik etkinleştirilmedi.',
      textAlign: TextAlign.center,
      style: TextStyle(color: AppColors.textSecondary, height: 1.5),
    ),
    const SizedBox(height: 24),
    FilledButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Hesabıma dön'),
    ),
  ];
}
