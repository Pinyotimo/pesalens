import 'package:flutter/material.dart';
import '../../core/profile.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/database.dart';
import '../import/import_ui.dart';

/// First-run screen: welcome message, name, and optional full SMS import.
class WelcomeScreen extends StatefulWidget {
  final AppDb db;
  final ProfileController profile;
  const WelcomeScreen({super.key, required this.db, required this.profile});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _start({required bool import}) async {
    final name = _name.text.trim();
    if (import) await runImport(context, widget.db);
    if (!mounted) return;
    await widget.profile.completeOnboarding(name);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: AppColors.hero(context)),
        child: CustomPaint(
          painter: HeroPainter(),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    FadeSlideIn(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(28),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 24,
                                offset: const Offset(0, 10)),
                          ],
                        ),
                        child: const Icon(Icons.account_balance_wallet_rounded,
                            size: 44, color: Color(0xFF0B7C80)),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const FadeSlideIn(
                      index: 1,
                      child: Text('Welcome to\nPesa Planner',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1)),
                    ),
                    const SizedBox(height: 12),
                    FadeSlideIn(
                      index: 2,
                      child: Text(
                          'Turn your M-Pesa messages into a clear picture of where your money goes.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 15,
                              height: 1.4)),
                    ),
                    const SizedBox(height: 24),
                    const FadeSlideIn(
                      index: 3,
                      child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _Pill(Icons.pie_chart_rounded, 'Budgets'),
                            _Pill(Icons.insights_rounded, 'Reports'),
                            _Pill(Icons.savings_rounded, 'Assets'),
                            _Pill(Icons.lock_rounded, 'Private'),
                          ]),
                    ),
                    const SizedBox(height: 28),
                    FadeSlideIn(
                      index: 4,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('What should we call you?',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _name,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.done,
                                decoration: const InputDecoration(
                                    hintText: 'Your name',
                                    prefixIcon: Icon(Icons.person_rounded)),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: () => _start(import: true),
                                icon: const Icon(Icons.sms_rounded),
                                label: const Text('Import my M-Pesa messages'),
                              ),
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: () => _start(import: false),
                                child: const Text('Skip for now'),
                              ),
                              Text(
                                  'Messages are read on your phone and never uploaded.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                      fontSize: 12)),
                            ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill(this.icon, this.label);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: Colors.white),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13)),
        ]),
      );
}
