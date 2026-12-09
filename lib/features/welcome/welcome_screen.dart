import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/profile.dart';
import '../../core/security/app_lock_controller.dart';
import '../../core/theme.dart';
import '../../data/database.dart';
import 'onboarding_controller.dart';
import 'why_pesa_planner.dart';

/// First-run flow: what the app does, privacy on-device, the optional SMS
/// permission (with a clear path that does not need SMS), theme, name and an
/// optional monthly budget. Skippable and re-openable through
/// [OnboardingController] (About exposes the replay action).
class WelcomeScreen extends StatefulWidget {
  final AppDb db;
  final ProfileController profile;
  final ThemeController themeController;
  final AppLockController? appLockController;
  final OnboardingController? onboarding;

  /// When true the flow shows even if onboarding was completed before
  /// (used by the About screen's replay action).
  final bool replay;

  const WelcomeScreen({
    super.key,
    required this.db,
    required this.profile,
    required this.themeController,
    this.appLockController,
    this.onboarding,
    this.replay = false,
  });

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const int _stepCount = 4;
  static const List<String> _titles = [
    'Your money, understood.',
    'Your data stays on this phone.',
    'M-Pesa messages, optional',
    'Make it yours.',
  ];
  static const List<String> _subtitles = [
    'Pesa Planner turns M-Pesa messages into spending, budgets and a clear '
        'monthly picture.',
    'No account, no server and no uploads. The optional AI is off unless you '
        'turn it on.',
    'Read your messages to import transactions automatically. You can skip '
        'this and still use every feature.',
    'Pick a look, add a name and optionally set a monthly budget. Change any '
        'of it later.',
  ];

  final TextEditingController _name = TextEditingController();
  final TextEditingController _budget = TextEditingController();

  late final OnboardingController _onboarding;
  late final ThemeController _theme;
  bool _ownsOnboarding = false;

  int _step = 0;
  bool _busy = false;
  bool _ready = false;
  bool _budgetError = false;
  PermissionStatus? _smsStatus;
  List<String> _categories = const [];
  String? _budgetCategory = 'Groceries';

  @override
  void initState() {
    super.initState();
    _ownsOnboarding = widget.onboarding == null;
    _onboarding =
        widget.onboarding ?? OnboardingController(profile: widget.profile);
    _theme = widget.themeController;
    _load();
  }

  Future<void> _load() async {
    await _onboarding.load();
    if (!mounted) return;
    setState(() => _ready = true);
    try {
      final cats = await widget.db.allCategories();
      if (!mounted) return;
      setState(() {
        _categories =
            cats.where((c) => c != 'Income' && c != 'Cash Deposit').toList();
        if (_categories.isEmpty) {
          _budgetCategory = null;
        } else {
          _budgetCategory ??= _categories.contains('Groceries')
              ? 'Groceries'
              : _categories.first;
        }
      });
    } catch (_) {
      // Categories are optional; the budget step still works without them.
    }
    await _loadSms();
  }

  Future<void> _loadSms() async {
    try {
      final status = await Permission.sms.status;
      if (mounted) setState(() => _smsStatus = status);
    } catch (_) {
      if (mounted) setState(() => _smsStatus = null);
    }
  }

  bool get _readyToShow =>
      _ready &&
      (widget.replay ||
          _onboarding.showOnboarding ||
          !widget.profile.onboarded);

  /// Shown when onboarding is finished and this flow was not opened to
  /// replay. A perpetual progress indicator would be a dead end, so offer the
  /// replay action instead (About pushes the flow directly with replay: true).
  Widget _alreadyComplete(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.check_circle_rounded, size: 56, color: cs.primary),
              const SizedBox(height: 16),
              Text(
                'Onboarding complete',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Your name, budgets and data are already set up. You can run '
                'the first-run flow again whenever you like.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _replay,
                icon: const Icon(Icons.replay_rounded),
                label: const Text('Replay onboarding'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _replay() async {
    await _onboarding.replay();
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    if (_ownsOnboarding) _onboarding.dispose();
    _name.dispose();
    _budget.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_readyToShow) return _alreadyComplete(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: AppColors.hero(context)),
        child: SafeArea(
          child: Column(
            children: [
              _topBar(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(),
                        const SizedBox(height: 18),
                        _stepDots(),
                        const SizedBox(height: 20),
                        _buildStep(context),
                        const SizedBox(height: 12),
                        Text(
                          'Private by default. Nothing leaves this phone '
                          'unless you choose AI.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _bottomBar(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          if (_step > 0)
            IconButton(
              tooltip: 'Back',
              style: IconButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: _busy ? null : _back,
            )
          else
            const SizedBox(width: 48),
          const SizedBox(width: 8),
          Text(
            'Step ${_step + 1} of $_stepCount',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          if (_step < _stepCount - 1)
            TextButton(
              onPressed: _busy ? null : _skip,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Skip for now'),
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _titles[_step],
          style: TextStyle(
            color: Colors.white,
            fontSize: 30,
            height: 1.08,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _subtitles[_step],
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 14.5,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _stepDots() {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _stepCount; i++) ...[
            Container(
              width: i == _step ? 22 : 8,
              height: 4,
              decoration: BoxDecoration(
                color: i == _step
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (i < _stepCount - 1) const SizedBox(width: 5),
          ],
        ],
      ),
    );
  }

  Widget _bottomBar(BuildContext context) {
    final granted = _smsStatus == PermissionStatus.granted;
    final label = _step == 2
        ? (granted ? 'Continue' : 'Continue without SMS')
        : 'Continue';
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Column(
          children: [
            if (_step > 0)
              TextButton(
                onPressed: _busy ? null : _back,
                child: const Text('Back'),
              )
            else
              const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _next,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0B5D47),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(_step == _stepCount - 1 ? 'Finish' : label),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _step == _stepCount - 1
                  ? 'You can change theme, name and budget later.'
                  : 'You can skip this step and come back any time.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'All local by default.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _next() async {
    if (_busy) return;
    if (_step < _stepCount - 1) {
      setState(() => _step++);
      return;
    }
    await _finish();
  }

  Future<void> _back() async {
    if (_busy || _step == 0) return;
    setState(() => _step--);
  }

  Future<void> _skip() async {
    if (_busy) return;
    await _finish();
  }

  Future<void> _finish() async {
    if (_busy) return;
    final raw = _budget.text.replaceAll(',', '').trim();
    final amount = double.tryParse(raw);
    if (_budget.text.trim().isNotEmpty && (amount == null || amount <= 0)) {
      setState(() => _budgetError = true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (amount != null && amount > 0 && _budgetCategory != null) {
        await widget.db.setBudget(_budgetCategory!, amount);
      }
      final name = _name.text.trim();
      await _onboarding.finish(name: name.isEmpty ? widget.profile.name : name);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not finish onboarding: $e')),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (Navigator.canPop(context)) Navigator.pop(context);
  }

  Future<void> _requestSms() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await Permission.sms.request();
      if (!mounted) return;
      setState(() => _smsStatus = status);
    } catch (_) {
      if (mounted) setState(() => _smsStatus = null);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSmsSettings() async {
    try {
      await openAppSettings();
    } catch (_) {
      // The explanation on this screen still applies if the call fails.
    }
  }

  Widget _buildStep(BuildContext context) {
    return switch (_step) {
      0 => _introStep(context),
      1 => _privacyStep(context),
      2 => _smsStep(context),
      _ => _finishStep(context),
    };
  }

  Widget _panel(BuildContext context, Widget child) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: child,
    );
  }

  Widget _featureRow(
    IconData icon,
    String title,
    String body, {
    Color? color,
  }) {
    final cs = Theme.of(context).colorScheme;
    final accent = color ?? cs.primary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _neverRow(IconData icon, String text) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: cs.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 12.5, height: 1.35, color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }

  Widget _smsBullet(IconData icon, String text) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 12.5, height: 1.35, color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }

  Widget _introStep(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _featureRow(
                Icons.sms_rounded,
                'M-Pesa messages, understood',
                'Paybill, till, send, withdraw and balance messages, including '
                    'the fees you pay.',
              ),
              const SizedBox(height: 14),
              _featureRow(
                Icons.pie_chart_rounded,
                'Budgets and monthly progress',
                'Set limits per category, see what is left and spot overspending.',
              ),
              const SizedBox(height: 14),
              _featureRow(
                Icons.account_balance_wallet_rounded,
                'Assets and NSE market watch',
                'Track cash, savings, loans and holdings alongside daily spending.',
              ),
              const SizedBox(height: 14),
              _featureRow(
                Icons.lock_outline_rounded,
                'Private by default',
                'On-device storage, no account and no uploads.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Why Pesa Planner',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'The short version, without naming other apps.',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              const WhyPesaPlannerSection(showHeading: false),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'No account. No card. No connection required to start.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.88),
          ),
        ),
      ],
    );
  }

  Widget _privacyStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _featureRow(
                Icons.phone_android_rounded,
                'On-device database',
                'Transactions, budgets and categories are stored locally in '
                    'Drift, on this phone.',
              ),
              const SizedBox(height: 14),
              _featureRow(
                Icons.person_off_outlined,
                'No account',
                'There is no sign-in and no profile account. Your data is not '
                    'tied to a server.',
              ),
              const SizedBox(height: 14),
              _featureRow(
                Icons.cloud_off_rounded,
                'No uploads',
                'Messages are parsed on the device and never uploaded.',
              ),
              const SizedBox(height: 14),
              _featureRow(
                Icons.auto_awesome_rounded,
                'AI is optional',
                'The categoriser runs through your own proxy only if you turn '
                    'it on. This flow uses no AI.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What we never do',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              _neverRow(
                  Icons.cloud_upload_outlined, 'Upload your messages or data'),
              _neverRow(Icons.store_outlined, 'Sell or share your data'),
              _neverRow(Icons.login_outlined, 'Require an account'),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Review permissions anytime in More > M-Pesa Messages & Permissions.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            color: Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }

  Widget _smsStep(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final granted = _smsStatus == PermissionStatus.granted;
    final permanent = _smsStatus == PermissionStatus.permanentlyDenied;
    final denied = _smsStatus == PermissionStatus.denied;
    final icon = granted
        ? Icons.check_circle_rounded
        : permanent
            ? Icons.block_rounded
            : Icons.lock_outline_rounded;
    final color = granted
        ? AppColors.income(context)
        : permanent
            ? cs.error
            : cs.primary;
    final title = granted
        ? 'SMS access granted'
        : permanent
            ? 'SMS access is blocked'
            : denied
                ? 'SMS access not granted'
                : 'SMS permission not checked yet';
    final body = granted
        ? 'New M-Pesa messages can be imported from More > M-Pesa Messages '
            '& Permissions.'
        : permanent
            ? 'Allow Pesa Planner in Android Settings > Apps > Permissions > '
                'SMS, then return here.'
            : denied
                ? 'You can continue without SMS. Add transactions by hand or '
                    'import a CSV statement later.'
                : 'You can continue without SMS. The permission is requested '
                    'only if you choose to allow it.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How SMS access works',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              _smsBullet(
                Icons.check_outlined,
                'What we access: your message inbox, only to find M-Pesa and '
                'bank messages.',
              ),
              _smsBullet(
                Icons.search_rounded,
                'What we do: parse paybill, till, send, withdraw and balance '
                'messages on this device.',
              ),
              _smsBullet(
                Icons.block_outlined,
                'What we never do: upload message contents, read other apps, '
                'or sell data.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                body,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (permanent) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _openSmsSettings,
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Open settings'),
                ),
              ],
              if (!granted) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _requestSms,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sms_outlined),
                  label: Text(_busy ? 'Checking…' : 'Allow SMS access'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You are not blocked without SMS',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              _featureRow(
                Icons.edit_note_rounded,
                'Add transactions manually',
                'Type a payment in Activity when it happens.',
              ),
              const SizedBox(height: 12),
              _featureRow(
                Icons.upload_file_rounded,
                'Import a CSV statement',
                'More > M-Pesa Messages & Permissions > Import statement (CSV).',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _finishStep(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panel(
          context,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Appearance',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Applies immediately. Auto follows your device setting.',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('Auto'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Light'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Dark'),
                    ),
                  ],
                  selected: {_theme.mode},
                  onSelectionChanged: (v) => _theme.setMode(v.first),
                ),
              ),
              const SizedBox(height: 20),
              const Divider(height: 20),
              Text(
                'Your name',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'What should we call you?',
                  prefixIcon: Icon(Icons.person_rounded),
                ),
              ),
              const SizedBox(height: 20),
              const Divider(height: 20),
              Text(
                'Monthly budget (optional)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Set a limit for one category now, or skip and add it in '
                'Budget later.',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: _budgetCategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final c in _categories)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: _categories.isEmpty
                          ? null
                          : (v) => setState(() => _budgetCategory = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _budget,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Monthly limit',
                        prefixText: 'KSh ',
                        errorText:
                            _budgetError ? 'Enter an amount above 0' : null,
                      ),
                      onChanged: (_) {
                        if (_budgetError) setState(() => _budgetError = false);
                      },
                    ),
                  ),
                ],
              ),
              if (_budgetError)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Enter a monthly limit above 0, or leave it blank to skip.',
                    style: TextStyle(
                        fontSize: 12,
                        color: cs.error,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'You can change or remove this any time in Budget.',
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
