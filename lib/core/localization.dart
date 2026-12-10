import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's language choice, persisted in SharedPreferences.
///
/// English is the default. Swahili is available for the onboarding, Home,
/// navigation and Settings surfaces first; data such as transaction categories
/// and merchant names stay exactly as the user (or M-Pesa) wrote them.
class LanguageController extends ChangeNotifier {
  static const _key = 'app_language';
  static const english = 'en';
  static const swahili = 'sw';

  String _language = english;

  String get language => _language;
  bool get isSwahili => _language == swahili;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved == swahili || saved == english) _language = saved!;
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    if (code != _language && (code == english || code == swahili)) {
      _language = code;
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, _language);
    }
  }
}

/// Provides the language controller to the widget tree.
class LocalizationScope extends InheritedNotifier<LanguageController> {
  const LocalizationScope({
    super.key,
    required LanguageController notifier,
    required super.child,
  }) : super(notifier: notifier);

  static LanguageController of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<LocalizationScope>();
    return scope?.notifier ?? LanguageController();
  }
}

/// Localised strings for the English and Swahili surfaces.
///
/// Keys are stable; the maps are the only copy of user-visible copy. Missing
/// keys fall back to the key itself so a new screen can be added incrementally.
class AppStrings {
  const AppStrings(this._map, [this._isSwahili = false]);

  final Map<String, String> _map;
  final bool _isSwahili;

  String t(String key) => _map[key] ?? key;

  String f(String key, [Map<String, String> args = const {}]) {
    var value = t(key);
    args.forEach((name, replacement) {
      value = value.replaceAll('{$name}', replacement);
    });
    return value;
  }

  String pf(int n, String oneKey, String manyKey,
      [Map<String, String> args = const {}]) {
    return f(n == 1 ? oneKey : manyKey, args);
  }

  static AppStrings of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<LocalizationScope>();
    if (scope == null) return const AppStrings(_english, false);
    final code = scope.notifier?.language ?? LanguageController.english;
    return AppStrings(
      code == LanguageController.swahili ? _swahili : _english,
      code == LanguageController.swahili,
    );
  }

  String get greeting {
    final h = DateTime.now().hour;
    final key = h < 12
        ? 'home.goodMorning'
        : h < 17
            ? 'home.goodAfternoon'
            : h < 21
                ? 'home.goodEvening'
                : 'home.goodNight';
    return t(key);
  }

  String monthName(DateTime date) {
    const swahili = <String>[
      'Januari',
      'Machwa',
      'Marachi',
      'Aprili',
      'Mayi',
      'Jun',
      'Julili',
      'Agosti',
      'Septemba',
      'Oktoba',
      'Novemba',
      'Desemba',
    ];
    const english = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return (isSwahili ? swahili : english)[date.month - 1];
  }

  bool get isSwahili => _isSwahili;

  List<String> get welcomeTitles =>
      [for (var i = 0; i < 4; i++) t('welcome.title$i')];

  List<String> get welcomeSubtitles =>
      [for (var i = 0; i < 4; i++) t('welcome.subtitle$i')];

  List<WhyItem> get whyItems => [
        WhyItem(
          Icons.phone_iphone_rounded,
          t('why.item0.title'),
          t('why.item0.detail'),
        ),
        WhyItem(
          Icons.lock_outline_rounded,
          t('why.item1.title'),
          t('why.item1.detail'),
        ),
        WhyItem(
          Icons.offline_bolt_rounded,
          t('why.item2.title'),
          t('why.item2.detail'),
        ),
        WhyItem(
          Icons.flag_rounded,
          t('why.item3.title'),
          t('why.item3.detail'),
        ),
      ];

  String get whyHeading => t('why.heading');
  String get whySubtitle => t('why.subtitle');
}

class WhyItem {
  const WhyItem(this.icon, this.title, this.detail);
  final IconData icon;
  final String title;
  final String detail;
}

const _english = <String, String>{
  // Welcome / onboarding.
  'welcome.title0': 'Your money, understood.',
  'welcome.title1': 'Your data stays on this phone.',
  'welcome.title2': 'M-Pesa messages, optional',
  'welcome.title3': 'Make it yours.',
  'welcome.subtitle0':
      'Pesa Planner turns M-Pesa messages into spending, budgets and a clear monthly picture.',
  'welcome.subtitle1':
      'No account, no server and no uploads. The optional AI is off unless you turn it on.',
  'welcome.subtitle2':
      'Read your messages to import transactions automatically. You can skip this and still use every feature.',
  'welcome.subtitle3':
      'Pick a look, add a name and optionally set a monthly budget. Change any of it later.',
  'welcome.intro.feature0.title': 'M-Pesa messages, understood',
  'welcome.intro.feature0.body':
      'Paybill, till, send, withdraw and balance messages, including the fees you pay.',
  'welcome.intro.feature1.title': 'Budgets and monthly progress',
  'welcome.intro.feature1.body':
      'Set limits per category, see what is left and spot overspending.',
  'welcome.intro.feature2.title': 'Assets and NSE market watch',
  'welcome.intro.feature2.body':
      'Track cash, savings, loans and holdings alongside daily spending.',
  'welcome.intro.feature3.title': 'Private by default',
  'welcome.intro.feature3.body':
      'On-device storage, no account and no uploads.',
  'welcome.intro.footer':
      'No account. No card. No connection required to start.',
  'welcome.whyHeading': 'Why Pesa Planner',
  'welcome.whySubtitle':
      'Built for M-Pesa users in Kenya. No accounts, no uploads, no hype.',
  'welcome.never0': 'Upload your messages or data',
  'welcome.never1': 'Sell or share your data',
  'welcome.never2': 'Require an account',
  'welcome.privacy.feature0.title': 'On-device database',
  'welcome.privacy.feature0.body':
      'Transactions, budgets and categories are stored locally in Drift, on this phone.',
  'welcome.privacy.feature1.title': 'No account',
  'welcome.privacy.feature1.body':
      'There is no sign-in and no profile account. Your data is not tied to a server.',
  'welcome.privacy.feature2.title': 'No uploads',
  'welcome.privacy.feature2.body':
      'Messages are parsed on the device and never uploaded.',
  'welcome.privacy.feature3.title': 'AI is optional',
  'welcome.privacy.feature3.body':
      'The categoriser runs through your own proxy only if you turn it on. This flow uses no AI.',
  'welcome.neverHeading': 'What we never do',
  'welcome.sms.bullet0':
      'What we access: your message inbox, only to find M-Pesa and bank messages.',
  'welcome.sms.bullet1':
      'What we do: parse paybill, till, send, withdraw and balance messages on this device.',
  'welcome.sms.bullet2':
      'What we never do: upload message contents, read other apps, or sell data.',
  'welcome.smsHow': 'How SMS access works',
  'welcome.sms.granted': 'SMS access granted',
  'welcome.sms.blocked': 'SMS access is blocked',
  'welcome.sms.notGranted': 'SMS access not granted',
  'welcome.sms.notChecked': 'SMS permission not checked yet',
  'welcome.sms.bodyGranted':
      'New M-Pesa messages can be imported from More > M-Pesa Messages & Permissions.',
  'welcome.sms.bodyBlocked':
      'Allow Pesa Planner in Android Settings > Apps > Permissions > SMS, then return here.',
  'welcome.sms.bodyDenied':
      'You can continue without SMS. Add transactions by hand or import a CSV statement later.',
  'welcome.sms.bodyDefault':
      'You can continue without SMS. The permission is requested only if you choose to allow it.',
  'welcome.sms.notBlocked': 'You are not blocked without SMS',
  'welcome.sms.manual.title': 'Add transactions manually',
  'welcome.sms.manual.body': 'Type a payment in Activity when it happens.',
  'welcome.sms.csv.title': 'Import a CSV statement',
  'welcome.sms.csv.body':
      'More > M-Pesa Messages & Permissions > Import statement (CSV). '
          'Works with M-Pesa and bank exports.',
  'welcome.sms.openSettings': 'Open settings',
  'welcome.sms.allow': 'Allow SMS access',
  'welcome.sms.checking': 'Checking…',
  'welcome.finish.appearance': 'Appearance',
  'welcome.finish.appearanceHint':
      'Applies immediately. Auto follows your device setting.',
  'welcome.finish.yourName': 'Your name',
  'welcome.finish.nameHint': 'What should we call you?',
  'welcome.finish.monthlyBudget': 'Monthly budget (optional)',
  'welcome.finish.monthlyBudgetHint':
      'Set a limit for one category now, or skip and add it in Budget later.',
  'welcome.finish.budgetError': 'Enter an amount above 0',
  'welcome.finish.budgetErrorLong':
      'Enter a monthly limit above 0, or leave it blank to skip.',
  'welcome.finish.budgetChange':
      'You can change or remove this any time in Budget.',
  'welcome.finish.category': 'Category',
  'welcome.finish.monthlyLimit': 'Monthly limit',
  'welcome.finish.footer': 'You can change theme, name and budget later.',
  'welcome.finish.skipHint': 'You can skip this step and come back any time.',
  'welcome.finish.allLocal': 'All local by default.',
  'welcome.privateNote':
      'Private by default. Nothing leaves this phone unless you choose AI.',
  'welcome.permissionsHint':
      'Review permissions anytime in More > M-Pesa Messages & Permissions.',
  'welcome.alreadyTitle': 'Onboarding complete',
  'welcome.alreadyBody':
      'Your name, budgets and data are already set up. You can run the first-run flow again whenever you like.',
  'welcome.alreadyReplay': 'Replay onboarding',
  'welcome.step': 'Step {n} of {total}',
  'welcome.back': 'Back',
  'welcome.skip': 'Skip for now',
  'welcome.continue': 'Continue',
  'welcome.continueWithoutSms': 'Continue without SMS',
  'welcome.finishButton': 'Finish',
  'welcome.language': 'Language',
  'welcome.english': 'English',
  'welcome.swahili': 'Kiswahili',
  'welcome.languageHint':
      'Choose the language for this screen. It can be changed in Settings.',

  // Why Pesa Planner (also used by About).
  'why.heading': 'Why Pesa Planner',
  'why.subtitle':
      'Built for M-Pesa users in Kenya. No accounts, no uploads, no hype.',
  'why.item0.title': 'Built for M-Pesa',
  'why.item0.detail':
      'Paybill, till, send and withdrawal messages — including the fees you pay.',
  'why.item1.title': 'Private by default',
  'why.item1.detail':
      'On-device database, no account, and AI only if you turn it on.',
  'why.item2.title': 'Works offline',
  'why.item2.detail':
      'Budgets, reports and NSE market watch without a connection.',
  'why.item3.title': 'Made for Kenya',
  'why.item3.detail':
      'KES formatting, EAT market hours and local M-Pesa categories.',

  // Home.
  'home.goodMorning': 'Good morning',
  'home.goodAfternoon': 'Good afternoon',
  'home.goodEvening': 'Good evening',
  'home.goodNight': 'Good evening',
  'home.welcome': 'Welcome to Pesa Planner',
  'home.welcomeBack': 'Welcome back, {name}',
  'home.balance': 'M-Pesa balance',
  'home.asOf': 'as of {date}',
  'home.setupTitle': 'Let’s get you set up',
  'home.setupBody':
      'Import your M-Pesa messages and Pesa Planner will track your spending, budgets and balance automatically.',
  'home.import': 'Import M-Pesa messages',
  'home.snapshot': 'This month at a glance',
  'home.local': 'Local',
  'home.spent': 'Spent',
  'home.budget': 'Budget',
  'home.noBudget': 'No budget set',
  'home.topCategory': 'Top category',
  'home.addBudgetHint': 'Add a category budget in Budgets to see what is left.',
  'home.insight.overBudgetTitle': "You're over budget",
  'home.insight.overBudgetDetail': '{over} over your {budget} budget.',
  'home.insight.almostTitle': 'Almost at your budget',
  'home.insight.almostDetail': '{left} left before you reach {budget}.',
  'home.insight.aLotTitle': 'A lot is not budgeted',
  'home.insight.aLotDetail':
      '{unbudgeted} of this month’s {spent} spending has no category limit.',
  'home.insight.biggestTitle': 'Biggest category: {category}',
  'home.insight.biggestDetail': '{value} · {share}% of this month’s spending.',
  'home.insight.feesTitle': 'Fees add up',
  'home.insight.feesDetail': 'You paid {fees} in M-Pesa charges this month.',
  'home.insight.cleanTitle': 'A clean slate',
  'home.insight.cleanDetail': 'No expenses recorded this month yet.',
  'home.insight.steadyTitle': 'Steady month',
  'home.insight.steadyDetail': 'Top category is {category} at {value}.',
  'home.income': 'Income · {month}',
  'home.spentStat': 'Spent · {month}',
  'home.netWorth': 'Net worth',
  'home.setBudget': 'Set a monthly budget',
  'home.setBudgetHint': 'Stay on top of spending by category.',
  'home.monthlyBudget': 'Monthly budget',
  'home.left': '{left} left',
  'home.over': '{over} over budget',
  'home.leftOf': '{left} left of {budget}',
  'home.overOf': '{over} over {budget}',
  'home.spentOf': '{spent} of {limit} spent',
  'home.recent': 'Recent activity',
  'home.seeAll': 'See all',
  'home.noTransactions': 'No transactions yet',
  'home.noTransactionsBody': 'Import your M-Pesa messages to get started.',
  'home.importAction': 'Import messages',
  'home.settings': 'Settings',
  'home.loadError':
      'Could not load your dashboard. Your data is safe on this device.',
  'home.reports': 'Reports: daily to annual, top payees and fees',

  // Navigation.
  'nav.home': 'Home',
  'nav.transactions': 'Transactions',
  'nav.insights': 'Insights',
  'nav.budgets': 'Budgets',
  'nav.more': 'More',

  // Settings.
  'settings.yourName': 'Your name',
  'settings.addName': 'Add your name',
  'settings.editName': 'Edit name',
  'settings.appearance': 'Appearance',
  'settings.auto': 'Auto',
  'settings.light': 'Light',
  'settings.dark': 'Dark',
  'settings.colourTheme': 'Colour theme',
  'settings.themeHint': 'Choose the palette used across the app.',
  'settings.dynamicColour': 'Material You dynamic colours',
  'settings.dynamicHint':
      'Follow your wallpaper and system accent on Android 12+',
  'settings.language': 'Language',
  'settings.languageHint':
      'Choose the language used by onboarding, Home, navigation and Settings.',
  'settings.security': 'Security',
  'settings.appLock': 'App lock',
  'settings.appLockHint': 'PIN or biometrics, lock on background',
  'appLock.title': 'App lock',
  'appLock.enable': 'Enable app lock',
  'appLock.enableHint':
      'Choose a 4–6 digit PIN. You can add biometrics after enabling.',
  'appLock.newPin': 'New PIN',
  'appLock.confirmPin': 'Confirm PIN',
  'appLock.currentPin': 'Current PIN',
  'appLock.confirmNewPin': 'Confirm new PIN',
  'appLock.biometrics': 'Use biometrics when available',
  'appLock.biometricsHint': 'You can always fall back to your PIN.',
  'appLock.lockAfter': 'Lock after',
  'appLock.immediately': 'Immediately',
  'appLock.thirtySeconds': '30 seconds',
  'appLock.oneMinute': '1 minute',
  'appLock.fiveMinutes': '5 minutes',
  'appLock.tenMinutes': '10 minutes',
  'appLock.oneHour': '1 hour',
  'appLock.cancel': 'Cancel',
  'appLock.enableAction': 'Enable',
  'appLock.change': 'Change',
  'appLock.disable': 'Disable',
  'appLock.enabled': 'App lock enabled',
  'appLock.disabled': 'App lock disabled',
  'appLock.biometricsEnabled': 'Biometrics enabled',
  'appLock.biometricsDisabled': 'Biometrics disabled',
  'appLock.delayUpdated': 'Lock delay updated',
  'appLock.locked': 'Locked',
  'appLock.pinUpdated': 'PIN updated',
  'appLock.pinMismatch': 'Enter matching 4–6 digit PINs.',
  'appLock.pinInvalid': 'Enter a 4–6 digit PIN and try again.',
  'appLock.updateError': 'Could not update app lock. Try again.',
  'appLock.changePin': 'Change PIN',
  'appLock.disableTitle': 'Disable app lock',
  'appLock.lockNow': 'Lock now',
  'appLock.lockNowHint': 'Lock immediately and require PIN or biometrics.',
  'appLock.on': 'App lock is on',
  'appLock.off': 'App lock is off',
  'appLock.onBody':
      'You will be asked for your PIN or biometrics after a background gap or on the next launch.',
  'appLock.offBody':
      'Add biometric or PIN protection so your transactions stay private when the app is not in use.',
  'appLock.seconds': 'Immediately',
  'appLock.secondsCount': '{count} seconds',
  'appLock.minutes': '{count} minutes',
  'appLock.hours': '{count} hours',
  'appLock.changePinItem': 'Change PIN',
  'appLock.disableItem': 'Disable app lock',
  'appLock.enableItem': 'Enable app lock',
  'settings.data': 'Data',
  'settings.importSms': 'Import M-Pesa messages',
  'settings.importSmsHint': 'Read your whole inbox and add new transactions',
  'settings.categories': 'Manage categories',
  'settings.categoriesHint': 'Add, rename or delete your own categories',
  'settings.rules': 'Saved payee rules',
  'settings.rulesHint': 'Auto-categorisation overrides — edit or delete',
  'settings.backup': 'Back up & restore',
  'settings.backupHint': 'Export a CSV and database backup, or restore one',
  'settings.privacy': 'Everything stays on your phone.',
  'settings.nameTitle': 'Your name',
  'settings.nameHint': 'What should we call you?',
  'settings.cancel': 'Cancel',
  'settings.save': 'Save',

  // Transactions (Activity) list.
  'tx.title': 'Transactions',
  'tx.selected': '{n} selected',
  'tx.selectedLocked': '· {n} locked',
  'tx.clearSelection': 'Clear selection',
  'tx.cancelSelection': 'Cancel selection',
  'tx.categorize': 'Categorize',
  'tx.categorizeN': 'Categorize {n}',
  'tx.tag': 'Tag',
  'tx.aiCategorize': 'AI categorize unknowns',
  'tx.selectMultiple': 'Select multiple',
  'tx.manageCategories': 'Manage categories',
  'tx.importMessages': 'Import M-Pesa messages',
  'tx.searchHint': 'Search payee or category',
  'tx.all': 'All',
  'tx.today': 'Today',
  'tx.yesterday': 'Yesterday',
  'tx.emptyTitle': 'No transactions yet',
  'tx.emptyBody': 'Import your M-Pesa messages to see every payment here.',
  'tx.emptyAction': 'Import M-Pesa messages',
  'tx.nothingWithTag': 'Nothing with that tag',
  'tx.nothingFound': 'Nothing found',
  'tx.nothingWithTagBody':
      'Try another tag, or clear the filter to see every transaction.',
  'tx.nothingFoundBody': 'Try a different search, category or tag.',
  'tx.clearFilters': 'Clear filters',
  'tx.loadError':
      'Could not load your transactions. Your data is safe on this device.',
  'tx.aiCategorized': 'AI categorized {n} payees',
  'tx.aiFailed': 'AI failed: {error}',
  'tx.bulkTitle': 'Categorize {n}',
  'tx.bulkUpdated': '{n} updated',
  'tx.bulkPartial': '{n} updated · {skipped} kept (locked to a category)',
  'tx.bulkUpdatedKept': '{n} updated · {n} kept (locked to a category)',
  'tx.tagsUpdated': 'Tags updated',
  'tx.tagTitle': 'Tag {n} transactions',
  'tx.tagCount': '{name} · {n}',
  'tx.categoryCount': '{name} · {n}',

  // Transaction details.
  'txdetails.title': 'Transaction Details',
  'txdetails.party': 'Party',
  'txdetails.description': 'Description',
  'txdetails.datetime': 'Date & Time',
  'txdetails.category': 'Category',
  'txdetails.bucket': 'Bucket',
  'txdetails.tags': 'Tags',
  'txdetails.code': 'Transaction Code',
  'txdetails.balanceAfter': 'Balance After',
  'txdetails.addTags': 'Add tags',
  'txdetails.tagOne': '{n} tag',
  'txdetails.tagMany': '{n} tags',
  'txdetails.receivedFrom': 'Received from {who}',
  'txdetails.sentTo': 'Sent to {who}',
  'txdetails.paidTo': 'Paid to {who}',
  'txdetails.paidToAccount': 'Paid to {who} · Account {account}',
  'txdetails.cashWithdrawal': 'Cash withdrawal at {who}',
  'txdetails.cashDeposit': 'Cash deposit at {who}',
  'txdetails.airtime': 'Airtime purchase',
  'txdetails.fuliza': 'Fuliza M-PESA',
  'txdetails.transfer': 'Transfer with {who}',
  'txdetails.copyCode': 'Copy code',
  'txdetails.codeCopied': 'Transaction code copied',
  'txdetails.delete': 'Delete transaction',
  'txdetails.deleteTitle': 'Delete transaction?',
  'txdetails.deleteBody':
      'It will be removed from your reports and budgets, and '
          'skipped on future imports.',
  'txdetails.descriptionTitle': 'Description',
  'txdetails.updateCategory': 'Update Category',
  'txdetails.similarOne':
      'Found {n} similar transaction. Would you like to apply this '
          'category to all of them?',
  'txdetails.similarMany':
      'Found {n} similar transactions. Would you like to apply this '
          'category to all of them?',
  'txdetails.noJustThisOne': 'No, just this one',
  'txdetails.yesUpdateAll': 'Yes, update all',
  'txdetails.categoryChanged': 'Category changed to {category}',
  'txdetails.updatedAll': '{n} transactions set to {category}',
  'txdetails.movedTo': 'Moved to {bucket}. Reports and budgets updated.',
  'txdetails.tagsUpdated': 'Tags updated',
  'txdetails.smsImport': 'SMS Import',
  'txdetails.save': 'Save',
  'txdetails.cancel': 'Cancel',
  'txdetails.editDescription': 'Edit description',

  // AI Insights.
  'ai.title': 'AI Insights',
  'ai.refreshTooltip': 'Refresh insights',
  'ai.cardTitle': 'AI insights',
  'ai.offLabel': 'Local insights · AI wording off',
  'ai.onLabel': 'Local insights first · AI wording opt-in',
  'ai.bodyOff': 'Everything here is computed on this device. AI wording is '
      'opt-in: nothing is sent to a proxy until you turn it on '
      'and approve a request. Insights are information, not '
      'financial advice.',
  'ai.bodyOn': 'Everything here is computed on this device. When you ask '
      'for AI wording, the current month totals and each '
      'transaction\'s date, type, amount, fee, payee, category '
      'and bucket go to your AI proxy — only after you preview '
      'and approve the exact request.',
  'ai.errorTitle': 'Could not load local insights',
  'ai.retry': 'Try again',
  'ai.countOne': '{n} insight uses AI-generated wording, labelled here and not '
      'financial advice.',
  'ai.countMany':
      '{n} insights use AI-generated wording, labelled here and not '
          'financial advice.',
  'ai.enable': 'Enable AI insights',
  'ai.ask': 'Ask AI to rewrite',
  'ai.retryAi': 'Try AI wording again',
  'ai.sending': 'Sending…',
  'ai.turnOff': 'Turn AI off',
  'ai.enableTitle': 'Turn on AI insights?',
  'ai.enableBody':
      'AI insights first compute everything on this device. If you ask '
          'for AI wording, this app sends the current month\'s totals and '
          'each transaction\'s date, type, amount, fee, payee, category and '
          'bucket to your AI proxy.\n\n'
          'It does not send transaction codes, balances, raw SMS text or '
          'your notes. Other months are not sent. The proxy is authenticated '
          'with the x-ai-key secret saved on this device.\n\n'
          'You can turn AI off at any time; local insights keep working '
          'with no network at all.',
  'ai.enableConfirm': 'Turn on AI insights',
  'ai.cancel': 'Cancel',
  'ai.enabledSnack':
      'AI insights on. Nothing is sent until you ask and approve the preview.',
  'ai.disabledSnack': 'AI wording turned off. Local insights keep working.',
  'ai.noResults': 'No insights are loaded yet. Try refresh.',
  'ai.nothingToRewrite': 'There are no insights to rewrite right now.',
  'ai.addSecret': 'Add the AI proxy secret in AI proxy & secrets first.',
  'ai.applied': 'AI wording applied to {n} {insight}.',
  'ai.appliedMany': 'AI wording applied to {n} insights.',
  'ai.failed': 'AI wording unavailable: {message}',
  'ai.categorizeSnackOne': '{n} payee categorised.',
  'ai.categorizeSnackMany': '{n} payees categorised.',
  'ai.categorizeFailed': 'Categorisation failed: {message}',
  'ai.urlRequired': 'Enter a proxy URL first.',
  'ai.urlInvalid': 'Enter a full http:// or https:// URL.',
  'ai.urlSaved': 'Proxy URL saved.',
  'ai.secretRequired': 'Enter the x-ai-key secret first.',
  'ai.secretSaved': 'Secret saved on this device.',
  'ai.dismissed': 'Dismissed “{title}”.',
  'ai.undo': 'Undo',
  'ai.restored': 'All insights shown again.',
  'ai.showDismissed': 'Show {n} dismissed insights',
  'ai.section': 'Insights',
  'ai.emptyDismissed': 'All insights dismissed',
  'ai.emptyNone': 'No insights yet',
  'ai.emptyDismissedBody':
      'Your insights are saved on this device. Show them again to '
          'bring the full list back.',
  'ai.emptyNoneBody':
      'Add M-Pesa transactions or set a category budget and this '
          'screen will compute local insights here.',
  'ai.showAll': 'Show all insights',
  'ai.footnote':
      'Local insights use rules on this device (budgets, history, recurring '
          'charges and fees). AI wording only rewrites text and never changes '
          'amounts, categories or decisions. AI-generated content is labelled '
          'and is not financial advice.',
  'ai.settingsTitle': 'AI proxy & secrets',
  'ai.settingsSubtitle': 'Endpoint, x-ai-key secret and categorisation',
  'ai.switchTitle': 'AI wording',
  'ai.switchOn': 'On. Nothing is sent until you ask and approve the preview.',
  'ai.switchOff': 'Off. Local insights only; nothing leaves this device.',
  'ai.endpoint': 'Proxy endpoint',
  'ai.endpointHint': 'The default works on an emulator (10.0.2.2). On a real '
      'phone use your PC\'s LAN IP.',
  'ai.saveUrl': 'Save URL',
  'ai.useEmulator': 'Use emulator default',
  'ai.secretTitle': 'x-ai-key secret',
  'ai.secretLabel': 'Saved secret',
  'ai.showSecret': 'Show secret',
  'ai.hideSecret': 'Hide secret',
  'ai.secretHint': 'Must match AI_PROXY_SECRET on the proxy. Stored on this '
      'device only; the preview never shows the secret.',
  'ai.saveSecret': 'Save secret',
  'ai.categorise': 'Categorise uncategorised payees',
  'ai.categorising': 'Categorising…',
  'ai.categoriseHint':
      'Batches the payees you have not corrected with the existing '
          'proxy. Your own categories, learned rules and locked '
          'transactions keep priority.',
  'aiInsights.title': 'AI Insights',
  'aiInsights.refreshTooltip': 'Refresh insights',
  'aiInsights.enableTitle': 'Turn on AI insights?',
  'aiInsights.enableBody':
      'AI insights first compute everything on this device. If you ask for '
          'AI wording, this app sends the current month\'s totals and each '
          'transaction\'s date, type, amount, fee, payee, category and bucket to '
          'your AI proxy.\n\nIt does not send transaction codes, balances, raw '
          'SMS text or your notes. Other months are not sent. The proxy is '
          'authenticated with the x-ai-key secret saved on this device.\n\nYou '
          'can turn AI off at any time; local insights keep working with no '
          'network at all.',
  'aiInsights.cancel': 'Cancel',
  'aiInsights.enableAction': 'Turn on AI insights',
  'aiInsights.enabledSnack':
      'AI insights on. Nothing is sent until you ask and approve the preview.',
  'aiInsights.disabledSnack':
      'AI wording turned off. Local insights keep working.',
  'aiInsights.insights': 'Insights',
  'aiInsights.showDismissed': 'Show {count} dismissed {insight}',
  'aiInsights.statusTitle': 'AI insights',
  'aiInsights.statusOn': 'Local insights first · AI wording opt-in',
  'aiInsights.statusOff': 'Local insights · AI wording off',
  'aiInsights.statusOnBody':
      'Everything here is computed on this device. When you ask for AI '
          'wording, the current month totals and each transaction\'s date, type, '
          'amount, fee, payee, category and bucket go to your AI proxy — only '
          'after you preview and approve the exact request.',
  'aiInsights.statusOffBody':
      'Everything here is computed on this device. AI wording is opt-in: '
          'nothing is sent to a proxy until you turn it on and approve a request. '
          'Insights are information, not financial advice.',
  'aiInsights.aiUnavailable':
      'AI wording is unavailable: {error}\nLocal insights are unchanged.',
  'aiInsights.aiUses':
      '{count} {insight} use AI-generated wording, labelled here and not '
          'financial advice.',
  'aiInsights.busy': 'Sending…',
  'aiInsights.ask': 'Ask AI to rewrite',
  'aiInsights.retryAi': 'Try AI wording again',
  'aiInsights.enable': 'Enable AI insights',
  'aiInsights.turnOff': 'Turn AI off',
  'aiInsights.loadFailed': 'Could not load local insights',
  'aiInsights.retry': 'Try again',
  'aiInsights.empty': 'No insights yet',
  'aiInsights.allDismissed': 'All insights dismissed',
  'aiInsights.emptyBody':
      'Add M-Pesa transactions or set a category budget and this screen will '
          'compute local insights here.',
  'aiInsights.dismissedBody':
      'Your insights are saved on this device. Show them again to bring the '
          'full list back.',
  'aiInsights.showAll': 'Show all insights',
  'aiInsights.footnote':
      'Local insights use rules on this device (budgets, history, recurring '
          'charges and fees). AI wording only rewrites text and never changes '
          'amounts, categories or decisions. AI-generated content is labelled and '
          'is not financial advice.',
  'aiInsights.settingsTitle': 'AI proxy & secrets',
  'aiInsights.settingsSubtitle': 'Endpoint, x-ai-key secret and categorisation',
  'aiInsights.wording': 'AI wording',
  'aiInsights.wordingOn':
      'On. Nothing is sent until you ask and approve the preview.',
  'aiInsights.wordingOff':
      'Off. Local insights only; nothing leaves this device.',
  'aiInsights.endpoint': 'Proxy endpoint',
  'aiInsights.endpointHint':
      'The default works on an emulator (10.0.2.2). On a real phone use your '
          'PC\'s LAN IP.',
  'aiInsights.saveUrl': 'Save URL',
  'aiInsights.useEmulator': 'Use emulator default',
  'aiInsights.secret': 'x-ai-key secret',
  'aiInsights.savedSecret': 'Saved secret',
  'aiInsights.hideSecret': 'Hide secret',
  'aiInsights.showSecret': 'Show secret',
  'aiInsights.saveSecret': 'Save secret',
  'aiInsights.secretHint':
      'Must match AI_PROXY_SECRET on the proxy. Stored on this device only; '
          'the preview never shows the secret.',
  'aiInsights.categorising': 'Categorising…',
  'aiInsights.categorise': 'Categorise uncategorised payees',
  'aiInsights.categoriseHint':
      'Batches the payees you have not corrected with the existing proxy. '
          'Your own categories, learned rules and locked transactions keep '
          'priority.',
  'aiInsights.loadError': 'Could not load insights: {error}',
  'aiInsights.noLoaded': 'No insights are loaded yet. Try refresh.',
  'aiInsights.noRewrite': 'There are no insights to rewrite right now.',
  'aiInsights.noSecret': 'Add the AI proxy secret in AI proxy & secrets first.',
  'aiInsights.applied': '{applied} payees categorised.',
  'aiInsights.aiApplied': 'AI wording applied to {count} {insight}.',
  'aiInsights.aiFailed': 'AI wording unavailable: {error}',
  'aiInsights.categoriseFailed': 'Categorisation failed: {error}',
  'aiInsights.noUrl': 'Enter a proxy URL first.',
  'aiInsights.invalidUrl': 'Enter a full http:// or https:// URL.',
  'aiInsights.urlSaved': 'Proxy URL saved.',
  'aiInsights.noSecretSave': 'Enter the x-ai-key secret first.',
  'aiInsights.secretSaved': 'Secret saved on this device.',
  'aiInsights.restored': 'All insights shown again.',
  'aiInsights.dismissed': 'Dismissed “{title}”.',
  'aiInsights.undo': 'Undo',
  // Budget.
  'budget.title': 'Budget',
  'budget.add': 'Add budget',
  'budget.emptyTitle': 'No budgets yet',
  'budget.emptyBody': 'Set a monthly limit for categories like Groceries or '
      'Eating Out and track progress here.',
  'budget.createFirst': 'Create first budget',
  'budget.yourBudgets': 'Your budgets',
  'budget.unbudgeted': 'Spending without a budget',
  'budget.setLimit': 'Set limit',
  'budget.left': 'Left to spend',
  'budget.over': 'Over budget by',
  'budget.perDay': 'About {amount} per day for {days} days',
  'budget.spentOf': '{spent} of {limit}',
  'budget.remaining': '{amount} remaining',
  'budget.overLimit': '{amount} over the limit',
  'budget.overBadge': 'Over',
  'budget.editLimit': 'Edit limit',
  'budget.removeMenuItem': 'Remove',
  'budget.dialogEdit': 'Edit budget',
  'budget.dialogNew': 'New budget',
  'budget.dialogAllCategorised': 'Every category already has a budget.',
  'budget.dialogCategory': 'Category',
  'budget.dialogLimit': 'Monthly limit',
  'budget.dialogError': 'Enter an amount above 0',
  'budget.dialogCancel': 'Cancel',
  'budget.dialogSave': 'Save',
  'budget.removeTitle': 'Remove budget?',
  'budget.removeBody': 'Stop tracking a limit for {category}.',
  'budget.removeAction': 'Remove',

  // Reports.
  'reports.title': 'Reports',
  'reports.importTooltip': 'Import M-Pesa SMS',
  'reports.daily': 'Daily',
  'reports.weekly': 'Weekly',
  'reports.monthly': 'Monthly',
  'reports.quarterly': 'Quarterly',
  'reports.semiAnnual': 'Semi-annual',
  'reports.annual': 'Annual',
  'reports.previous': 'Previous',
  'reports.next': 'Next',
  'reports.netBalance': 'Net balance',
  'reports.income': 'Income',
  'reports.spent': 'Spent',
  'reports.fees': 'Fees',
  'reports.feesCard': 'Fees & Fuliza',
  'reports.feesCardBody': '{amount} in fees · breakdown and Fuliza detail',
  'reports.noSpendingTitle': 'No spending in this period',
  'reports.noSpendingBody':
      'Try another period, or import your M-Pesa messages.',
  'reports.donutTitle': 'Spending by category',
  'reports.donutSubtitle': 'Tap a slice or a row to inspect it',
  'reports.trendTitle': 'Spending trend',
  'reports.trendSubtitle': 'Spending per {unit}',
  'reports.payeesTitle': 'Top payees',
  'reports.payeesSubtitle': 'Tap a row to inspect its share',
  'reports.colCategory': 'Category',
  'reports.colAmount': 'Amount',
  'reports.colShare': 'Share',
  'reports.colPeriod': 'Period',
  'reports.colSpent': 'Spent',
  'reports.colRank': '#',
  'reports.colPayee': 'Payee',
  'reports.totalSpent': 'Total spent',
  'reports.percentOfSpent': '{percent}% of spending',
  'reports.shareOfSpending': '{pct}% of spending',
  'reports.delta': '{pct}% spending vs previous',
  'reports.loadError':
      'Could not load reports. Your data is safe on this device.',

  // Fees & Fuliza.
  'fees.title': 'Fees & Fuliza',
  'fees.feesPaid': 'Fees paid',
  'fees.averageFee': 'Average fee',
  'fees.withFees': 'With fees',
  'fees.fulizaInterest': 'Fuliza interest',
  'fees.dayLabel': 'Day {n}: {amount}',
  'fees.fulizaBorrowed': 'Fuliza borrowed',
  'fees.fulizaCount': '{count} Fuliza {transaction}',
  'fees.fulizaCountOne': '{count} Fuliza transaction',
  'fees.fulizaCountMany': '{count} Fuliza transactions',
  'fees.noFees': 'No fees in this period.',
  'fees.byCategory': 'Fees by category',
  'fees.byType': 'Fees by type',
  'fees.daily': 'Daily fees',
  'fees.dayTooltip': 'Day {n}: {amount}',
  'fees.loadError':
      'Could not load fees and Fuliza details. Your data is safe on '
          'this device.',

  // Assets.
  'assets.title': 'Assets',
  'assets.add': 'Add',
  'assets.netWorth': 'Net worth',
  'assets.assets': 'Assets',
  'assets.liabilities': 'Liabilities',
  'assets.nsePortfolio': 'NSE portfolio',
  'assets.portfolioValue': '{value} · {pl}',
  'assets.holding': '{symbol} · {shares}',
  'assets.costLine': '{cost} · {pl}',
  'assets.whereMoney': 'Where your money is',
  'assets.assetsSection': 'Assets',
  'assets.liabilitiesSection': 'Liabilities',
  'assets.wallet': 'M-Pesa wallet',
  'assets.walletAuto': 'Auto · {time}',
  'assets.empty': 'Add savings, property, investments…',
  'assets.addItem': 'Add item',
  'assets.editItem': 'Edit item',
  'assets.assetSegment': 'Asset',
  'assets.liabilitySegment': 'Liability',
  'assets.name': 'Name',
  'assets.nameHint': 'e.g. M-Shwari, Land in Kisumu',
  'assets.nameHintLiability': 'e.g. Car loan',
  'assets.kindCash': 'Cash',
  'assets.kindBankAccount': 'Bank account',
  'assets.kindSavings': 'Savings',
  'assets.kindInvestment': 'Investment',
  'assets.kindProperty': 'Property',
  'assets.kindVehicle': 'Vehicle',
  'assets.kindBusiness': 'Business',
  'assets.kindOther': 'Other',
  'assets.kindLoan': 'Loan',
  'assets.kindCreditFuliza': 'Credit / Fuliza',
  'assets.kindOwedToSomeone': 'Owed to someone',
  'assets.kindOtherDebt': 'Other debt',
  'assets.kindMPesaWallet': 'M-Pesa wallet',
  'assets.type': 'Type',
  'assets.currentValue': 'Current value',
  'assets.amountOwed': 'Amount owed',
  'assets.save': 'Save',
  'assets.cancel': 'Cancel',
  'assets.edit': 'Edit',
  'assets.delete': 'Delete',
  'assets.deleteTitle': 'Delete "{name}"?',
  'assets.deleteBody': 'This cannot be undone.',
  'assets.removeHoldingTitle': 'Remove {symbol}?',
  'assets.removeHoldingBody':
      'This removes the holding and its value from your net worth.',
  'assets.addHolding': 'Add NSE holding',
  'assets.symbol': 'Symbol (e.g. SCOM)',
  'assets.shares': 'Shares',
  'assets.avgPrice': 'Average buy price',
  'assets.addAction': 'Add',
  'assets.nameError': 'Give it a name',
  'assets.valueError': 'Enter a valid amount',
  'assets.deleteHolding': 'Delete holding',

  // NSE Market Watch.
  'nse.title': 'NSE Market Watch',
  'nse.refresh': 'Refresh quotes',
  'nse.refreshing': 'Refreshing…',
  'nse.marketOpen': 'Market is open',
  'nse.marketClosed': 'Market is closed',
  'nse.quotes': 'Quotes',
  'nse.tickerCount': '{count} tickers',
  'nse.hours': '9:00 AM – 3:00 PM EAT, weekdays',
  'nse.open': 'OPEN',
  'nse.closed': 'CLOSED',
  'nse.live': 'LIVE',
  'nse.stale': 'STALE',
  'nse.offline': 'OFFLINE',
  'nse.emptyState': 'EMPTY',
  'nse.loading': 'LOADING',
  'nse.feed': 'Feed',
  'nse.feedHint':
      'JSON URL polled while this screen is open. Defaults to the local '
          'proxy on port 3000; use a static JSON URL (data branch or Pages) '
          'for a hosted feed. On a physical phone use your PC LAN IP '
          '(for example http://192.168.1.10:3000/api/nse), not the emulator '
          'address.',
  'nse.urlLabel': 'Quotes URL',
  'nse.urlHint': 'https://host/nse.json',
  'nse.keyLabel': 'Proxy API key (optional)',
  'nse.keyHint': 'Only if the proxy requires one',
  'nse.saveRefresh': 'Save & refresh',
  'nse.sandbox': 'Sandbox data',
  'nse.sample': 'Sample data',
  'nse.useDefault': 'Use default',
  'nse.refreshHint':
      'Quotes refresh every 60 seconds while the market is open, then '
          'every 5 minutes when closed. This screen only reads the feed.',
  'nse.noQuotesOfflineTitle': 'No cached quotes',
  'nse.noQuotesTitle': 'Waiting for quotes',
  'nse.noQuotesOfflineBody':
      'The feed could not be reached and nothing is cached yet. '
          'Check the URL (and proxy key) below, then refresh.',
  'nse.noQuotesBody':
      'Quotes appear here after the first successful fetch from '
          'the NSE feed.',
  'nse.offlineFresh':
      'Offline — {detail}. Showing the last cached quotes; check the URL '
          'and any proxy key, then refresh.',
  'nse.offlineEmpty':
      'Offline — {detail}. No quotes are cached yet. Check the URL and any '
          'proxy key below, then refresh.',
  'nse.staleMessage':
      'Stale — the last successful refresh was {age} ago. Quotes update '
          'when the feed responds.',
  'nse.updated': 'Updated {time} · {relative}',
  'nse.waitingFirst': 'Waiting for the first fetch…',
  'nse.noDataYet': 'No feed data yet',
  'nse.saved': 'Feed updated.',
  'nse.invalidUrl': 'Enter a valid http(s) feed URL.',
  'nse.cachedNote': 'Quotes are cached on this device and are not real-time. '
      'The feed is read-only.',
  'nse.disclaimer':
      'Delayed, informational data — not real-time and not investment advice.',
  'nse.traded': '{count} traded',
  'nse.yield': 'yield {value}%',
  'nse.justNow': 'just now',
  'nse.minAgo': '{n}m ago',
  'nse.hourAgo': '{n}h ago',
  'nse.dayAgo': '{n}d ago',
  'nse.delayed': 'Delayed, informational',
  'nse.retry': 'Retry',
  'nse.up': 'up',
  'nse.down': 'down',
  'nse.unchanged': 'unchanged',
  'nse.unavailable': 'unavailable',
  'nse.reopens': 'Reopens {time} EAT',
  'nse.keyStored': 'Stored on this device only.',
  'nse.checkFeed': 'Check feed settings',
  'nse.relativeNow': 'just now',
  'nse.relativeMinutes': '{n}m ago',
  'nse.relativeHours': '{n}h ago',
  'nse.relativeDays': '{n}d ago',

  // Tags.
  'tags.title': 'Manage Tags',
  'tags.newTag': 'New tag',
  'tags.nameLabel': 'Name (without the #)',
  'tags.nameHint': 'SideHustle',
  'tags.renameTitle': 'Rename tag',
  'tags.renameLabel': 'Name',
  'tags.deleteTitle': 'Delete "#{name}"?',
  'tags.deleteBody': 'Its transactions keep their history; the tag is removed.',
  'tags.empty': 'No tags yet. Create one to get started.',
  'tags.info': 'Tags group transactions however you like, e.g. #SideHustle '
      'or #Chama. They stay on this device.',
  'tags.count': '{n} transactions',
  'tags.rules': 'Saved payee rules',
  'tags.rulesBody': 'Payee rules override tags for matching payees. '
      'View or edit them here.',
  'tags.add': 'Add',
  'tags.save': 'Save',
  'tags.edit': 'Edit',
  'tags.delete': 'Delete',
  'tags.cancel': 'Cancel',

  // More hub.
  'more.title': 'More',
  'more.addName': 'Add your name',
  'more.profileSubtitle': 'Profile, theme and appearance',
  'more.groupMoney': 'Money & Assets',
  'more.groupAnalytics': 'Analytics & Markets',
  'more.groupOrganization': 'Organization',
  'more.groupPermissions': 'Permissions & Preferences',
  'more.groupCommunity': 'Community',
  'more.assetsTitle': 'Assets',
  'more.assetsSubtitle': 'Cash, savings, loans and net worth',
  'more.reportsTitle': 'Reports',
  'more.reportsSubtitle': 'Daily to annual, top payees, fees & Fuliza',
  'more.aiTitle': 'AI Insights',
  'more.aiSubtitle': 'Batch-categorise payees with the proxy',
  'more.nseTitle': 'NSE Market Watchout',
  'more.nseSubtitle': 'Watchlist and market status',
  'more.categoriesTitle': 'Manage Categories',
  'more.categoriesSubtitle': 'Built-in and custom categories',
  'more.tagsTitle': 'Manage Tags',
  'more.tagsSubtitle': 'Custom tags and saved payee rules',
  'more.smsTitle': 'M-Pesa Messages & Permissions',
  'more.smsSubtitle': 'SMS access, disclosure and re-import',
  'more.notificationsTitle': 'Notifications',
  'more.notificationsSubtitle': 'Budget alerts, weekly summary, NSE alerts',
  'more.profileTitle': 'Profile',
  'more.profileSubtitle2': 'Name, theme mode and data options',
  'more.aboutTitle': 'About',
  'more.aboutSubtitle': 'Why Pesa Planner, privacy and data',
  'more.shareTitle': 'Share with Friends',
  'more.shareSubtitle': 'Invite someone to track M-Pesa & NSE',
  'more.shareText': 'I track my M-Pesa spending and NSE holdings in Pesa Planner — '
      'offline-first, on-device. Give it a go: https://example.com/mpesa_planner',

  // SMS permissions.
  'sms.title': 'M-Pesa Messages & Permissions',
  'sms.granted': 'SMS access granted',
  'sms.notGranted': 'SMS access not granted',
  'sms.notChecked': 'Not checked yet',
  'sms.allow': 'Allow SMS access',
  'sms.grantedLabel': 'Granted',
  'sms.openSettings': 'Open settings',
  'sms.blockedBody': 'Access is blocked. Allow Pesa Planner in Android '
      'Settings > Apps > Permissions > SMS, then return.',
  'sms.howWeUse': 'How we use SMS access',
  'sms.howWeUseBody': 'Pesa Planner reads the message inbox only to recognise '
      'M-Pesa and bank messages, parses them on this device, and '
      'never uploads message contents. Google Play requires this '
      'disclosure for SMS access. On Android 14 and newer only the '
      'default SMS app can read SMS, so if permission is denied '
      'here, set Pesa Planner as the default SMS app or re-import '
      'from that context.',
  'sms.reimport': 'Re-import the whole inbox',
  'sms.importStatement': 'Import statement (CSV)',
  'sms.csvOnly': 'CSV only — PDF statements are not supported yet.',
  'sms.unparsed': 'Unparsed messages',
  'sms.unparsedNone':
      'None. Every M-Pesa, bank and statement row was recognised.',
  'sms.resultTitle': 'Statement import',
  'sms.scanned': 'Scanned: {n} rows',
  'sms.added': 'Added',
  'sms.duplicates': 'Duplicates',
  'sms.notCompleted': 'Not completed',
  'sms.notRecognised': 'Not recognised',
  'sms.ok': 'OK',
  'sms.errorTitle': 'Could not import statement',
  'sms.readError': 'Could not read "{file}".',
  'sms.pickerError': 'Could not open the file picker: {error}',
  'sms.importError': 'Could not read "{file}": {error}',
  'sms.statusLabel': 'Status: {status}',

  // Saved payee rules.
  'rules.title': 'Saved rules',
  'rules.editTitle': 'Edit rule',
  'rules.payee': 'Payee',
  'rules.cancel': 'Cancel',
  'rules.save': 'Save',
  'rules.edit': 'Edit',
  'rules.delete': 'Delete',
  'rules.updated': 'Rule updated · {n} transaction(s) re-categorised',
  'rules.deleteTitle': 'Delete rule?',
  'rules.deleteBody': '"{pattern}" will no longer be auto-categorised. '
      'Transactions that already use a category keep it.',
  'rules.loadError':
      'Could not load your saved rules. Your data is safe on this device.',
  'rules.emptyTitle': 'No saved rules',
  'rules.emptyBody': 'When you apply a category to a payee, the rule is saved '
      'here. Edit or delete it from now on instead of hunting '
      'down an old transaction.',
  'rules.infoBody': 'Rules apply when new messages are imported. Deleting one '
      'does not change transactions already stored.',
  'rules.usedIn': '→ {category} · used in {n} {transaction}',

  // Search.
  'search.title': 'Search',
  'search.hint': 'Search payee, category or note',
  'search.empty': 'Type to search your transactions.',
  'search.noResults': 'No transactions match “{query}”.',
  'search.loadError':
      'Could not search your transactions. Your data is safe on this device.',

  // Import preview.
  'import.pdfUnsupportedTitle': "PDF statements aren't supported yet",
  'import.pdfUnsupportedBody':
      "PDF statements aren't supported yet. Export a CSV from your M-Pesa app "
          'instead (export it as CSV first). Nothing has been imported.',
  'import.back': 'Back',
  'import.previewTitle': 'Preview import',
  'import.previewWithName': 'Preview · {name}',
  'import.file': 'File: {name}',
  // About.
  'about.title': 'About',
  'about.tagline': 'Offline-first M-Pesa money, budgets and NSE market watch.',
  'about.chipDevice': 'On device',
  'about.chipNoAccount': 'No account',
  'about.chipMpesa': 'M-Pesa',
  'about.whyHeading': 'Why Pesa Planner',
  'about.privacyHeading': 'Privacy and data',
  'about.privacy.storedTitle': 'Stored on this device',
  'about.privacy.storedBody':
      'Transactions, budgets, categories and settings live in a '
          'local database on your phone.',
  'about.privacy.noAccountTitle': 'No account',
  'about.privacy.noAccountBody':
      'There is no sign-in and no profile account. Your data is '
          'not tied to a server.',
  'about.privacy.noUploadsTitle': 'No uploads',
  'about.privacy.noUploadsBody':
      'SMS is parsed on the device. AI is optional and off unless '
          'you explicitly turn it on; this app never sends data for '
          'the local insights on Home.',
  'about.privacy.note':
      'Uninstalling the app removes its local database. Export a '
          'backup first if you want to keep your data.',
  'about.permissionsHeading': 'Permissions',
  'about.permissions.smsTitle': 'SMS (optional)',
  'about.permissions.smsBody':
      'Requested only if you choose to import messages. If you '
          'decline, you can still add transactions manually or '
          'import a CSV statement from More > M-Pesa Messages.',
  'about.permissions.notificationsTitle': 'Notifications (optional)',
  'about.permissions.notificationsBody':
      'Budget alerts and summaries, only if you enable them.',
  'about.permissions.lockTitle': 'App lock (planned)',
  'about.permissions.lockBody':
      'Optional biometric/PIN protection is not part of this '
          'build. No lock control is shown because it is not enabled.',
  'about.replayTitle': 'Replay onboarding',
  'about.replayBody': 'Run the first-run flow again. Your name, budgets '
      'and data stay.',
  'about.footer': 'Pesa Planner {version} · Made for M-Pesa users in Kenya.',

  // App lock settings.
  'lock.title': 'App lock',
  'lock.enableTitle': 'Enable app lock',
  'lock.pinHint': 'Choose a 4–6 digit PIN. You can add biometrics after '
      'enabling.',
  'lock.newPin': 'New PIN',
  'lock.confirmPin': 'Confirm PIN',
  'lock.biometricsSwitch': 'Use biometrics when available',
  'lock.biometricsSwitchHint': 'You can always fall back to your PIN.',
  'lock.lockAfter': 'Lock after',
  'lock.immediately': 'Immediately',
  'lock.thirtySeconds': '30 seconds',
  'lock.oneMinute': '1 minute',
  'lock.fiveMinutes': '5 minutes',
  'lock.tenMinutes': '10 minutes',
  'lock.oneHour': '1 hour',
  'lock.enable': 'Enable',
  'lock.enableError': 'Enter matching 4–6 digit PINs.',
  'lock.pinInvalid': 'Enter a 4–6 digit PIN and try again.',
  'lock.enabledSnack': 'App lock enabled',
  'lock.changeTitle': 'Change PIN',
  'lock.currentPin': 'Current PIN',
  'lock.changeAction': 'Change',
  'lock.pinUpdated': 'PIN updated',
  'lock.disableTitle': 'Disable app lock',
  'lock.disableAction': 'Disable',
  'lock.disabledSnack': 'App lock disabled',
  'lock.onTitle': 'App lock is on',
  'lock.offTitle': 'App lock is off',
  'lock.onBody': 'You will be asked for your PIN or biometrics after '
      'a background gap or on the next launch.',
  'lock.offBody': 'Add biometric or PIN protection so your transactions '
      'stay private when the app is not in use.',
  'lock.biometrics': 'Use biometrics',
  'lock.biometricsHint': 'Falls back to your PIN.',
  'lock.biometricsOnSnack': 'Biometrics enabled',
  'lock.biometricsOffSnack': 'Biometrics disabled',
  'lock.lockNow': 'Lock now',
  'lock.lockNowHint': 'Lock immediately and require PIN or biometrics.',
  'lock.lockedSnack': 'Locked',
  'lock.delayUpdated': 'Lock delay updated',
  'lock.changePinButton': 'Change PIN',
  'lock.disableButton': 'Disable app lock',
  'lock.error': 'Could not update app lock. Try again.',
  'lock.minutes': '{n} minutes',
  'lock.hours': '{n} hours',
  'lock.seconds': '{n} seconds',

  // Charts, range picker and category picker.
  'chart.dataTable': 'Data table',
  'chart.showChart': 'Chart',
  'chart.emptyNoData': 'No data in this period',
  'chart.emptyNoSpending': 'No spending in this period',
  'chart.emptyNoIncomeSpending': 'No income or spending in this period',
  'chart.emptyNoNse': 'No NSE holdings yet',
  'chart.emptyNoNetWorth': 'No net worth history yet',
  'chart.other': 'Other',
  'chart.categoriesCount': '{n} categories',
  'chart.ofSpending': '{pct}% of spending',
  'chart.totalSpent': 'Total spent',
  'chart.nsePortfolio': 'NSE portfolio',
  'chart.totalSincePurchase': 'Total {value} · {pl} since purchase',
  'chart.holdingsSubtitle':
      'Allocation and gain/loss at the latest market prices',
  'chart.unpricedHoldings':
      '{n} holding(s) have no market price yet and are excluded',
  'chart.holdings': 'NSE holdings',
  'chart.holdingsSummary': 'No NSE holdings yet.',
  'chart.holdingsSummaryData':
      'NSE holdings. Total value {value}, total gain/loss {pl} ({pct}%).',
  'chart.gainLoss': 'Gain/loss',
  'chart.gainLossPercent': 'Gain/loss %',
  'chart.symbol': 'Symbol',
  'chart.name': 'Name',
  'chart.shares': 'Shares',
  'chart.price': 'Price',
  'chart.value': 'Value',
  'chart.cost': 'Cost',
  'chart.category': 'Category',
  'chart.period': 'Period',
  'chart.payee': 'Payee',
  'chart.amount': 'Amount',
  'chart.share': 'Share',
  'chart.rank': '#',
  'chart.fees': 'Fees',
  'chart.budget': 'Budget',
  'chart.date': 'Date',
  'chart.wallet': 'Wallet',
  'chart.assets': 'Assets',
  'chart.liabilities': 'Liabilities',
  'chart.netWorth': 'Net worth',
  'chart.income': 'Income',
  'chart.spent': 'Spent',
  'chart.net': 'Net',
  'chart.legendIncome': 'Income',
  'chart.legendSpent': 'Spent',
  'chart.legendDailySpend': 'Daily spend',
  'chart.legendBudgetLimit': 'Budget limit',
  'chart.netLine': 'Net {value}',
  'chart.incomeVsSpending': 'Income vs spending',
  'chart.incomeExpensesPerPeriod': 'Income and expenses per period',
  'chart.incomeVsSpendingSummary':
      'Income versus spending. Income {income}, spending {expenses}, net {net}.',
  'chart.topPayees': 'Top payees',
  'chart.topPayeesSubtitle': 'Tap a bar to inspect its share',
  'chart.merchantsSummary': 'Top merchants. {items}',
  'chart.merchantInspector':
      '{name} is {share}% of spending in this period ({amount}).',
  'chart.spendingTrend': 'Spending trend',
  'chart.dailySpendBudget': 'Daily spend against your budget',
  'chart.noBudgetSet': 'No monthly budget set — add one in Budgets',
  'chart.tooltipSpent': 'Spent {amount}',
  'chart.tooltipBudget': 'Budget {amount}',
  'chart.trendSummaryBudget':
      'Spending trend. Total spent {spent} against a budget of {budget}.',
  'chart.trendSummaryNoBudget':
      'Spending trend. Total spent {spent}. No monthly budget is set.',
  'chart.netWorthOverTime': 'Net worth over time',
  'chart.netWorthSubtitle':
      "Wallet plus today’s assets and holdings, less liabilities",
  'chart.netWorthSummary':
      'Net worth over time. Latest net worth {value} from {label}.',
  'chart.spendingByCategory': 'Spending by category',
  'chart.sliceHint': 'Tap a slice to inspect it',
  'chart.donutSummary': 'Spending by category, total {total}. {items}.',
  'chart.donutSummaryEmpty': 'No spending in this period.',

  // Time-range chips in the chart selector.
  'range.week': 'Week',
  'range.threeMonths': '3 months',
  'range.year': 'Year',
  'range.custom': 'Custom',
  'range.startDate': 'Start date',
  'range.endDate': 'End date',
  'range.chooseDates': 'Choose start and end dates',

  // Category picker and manager.
  'category.newCategory': 'New category',
  'category.renameCategory': 'Rename category',
  'category.cancel': 'Cancel',
  'category.save': 'Save',
  'category.nameHint': 'e.g. Pets, Gifts, Side hustle',
  'category.duplicateError': '"{name}" is empty or already exists',
  'category.chooseCategory': 'Choose a category',
  'category.new': 'New',
  'category.applyToPayee': 'Apply to all from this payee',
  'category.applyHint': 'Future messages will use this too',
  'category.renameError': 'Could not rename to "{name}"',
  'category.deleteTitle': 'Delete "{name}"?',
  'category.deleteBody':
      'Its transactions move to "Other" and its budget is removed.',
  'categories.title': 'Categories',
  'categories.newCategory': 'New category',
  'categories.custom': 'Custom',
  'categories.builtIn': 'Built-in',
  'categories.renameTooltip': 'Rename',
  'categories.deleteTooltip': 'Delete',

  // Global quick add.
  'quickadd.title': 'Quick add',
  'quickadd.close': 'Close',
  'quickadd.expense': 'Expense',
  'quickadd.income': 'Income',
  'quickadd.amount': 'Amount',
  'quickadd.note': 'Note (optional)',
  'quickadd.noteHint': 'What was this for?',
  'quickadd.category': 'Category',
  'quickadd.adding': 'Adding…',
  'quickadd.addTransaction': 'Add transaction',
  'quickadd.privacy':
      'Saved on this device. Learned rules and locked transactions are '
          'never changed.',
  'quickadd.amountError': 'Enter an amount greater than zero.',
  'quickadd.duplicate': 'That entry already exists.',
  'quickadd.added': 'Added {amount} to {category}',

  // Tag picker sheet.
  'tagpicker.title': 'Tags',
  'tagpicker.done': 'Done',
  'tagpicker.newHint': 'New tag name (without #)',
  'tagpicker.create': 'Create',
  'tagpicker.empty': 'No tags yet. Create one above to get started.',
  'tagpicker.updateError': 'Could not update tags: {error}',
  'tagpicker.createError': 'Could not create tag: {error}',

  // Welcome theme selector.
  'welcome.theme.auto': 'Auto',
  'welcome.theme.light': 'Light',
  'welcome.theme.dark': 'Dark',
};

const _swahili = <String, String>{
  'welcome.title0': 'Pesako yaeleweka.',
  'welcome.title1': 'Data yako inauma kwenye simu hii.',
  'welcome.title2': 'Messa ya M-Pesa, hiari',
  'welcome.title3': 'Fanya iwe yako.',
  'welcome.subtitle0':
      'Pesa Planner inatumia messa ya M-Pesa kuhesabu matumizi, bajeti na picha ya mwezi.',
  'welcome.subtitle1':
      'Hakuna akaunti, sebua wala upload. AI ya hiari inaoffa tu uiyafungua.',
  'welcome.subtitle2':
      'Soma messa yako kuifikisha mishapoko otomatiki. Unaweza kupasha hii na kutumia kila kitu.',
  'welcome.subtitle3':
      'Chagua muundo, ongeza jina na baadhi ya bajeti ya mwezi. Ubadiliste baadaye.',
  'welcome.intro.feature0.title': 'Messa ya M-Pesa, zinazoelewa',
  'welcome.intro.feature0.body':
      'Paybill, till, send, withdraw na balance, pamoja na ada unazolipa.',
  'welcome.intro.feature1.title': 'Bajeti na maendeleo ya mwezi',
  'welcome.intro.feature1.body':
      'Wekeza kikomo kwa kundi, uone kile kilichobaki na gundua kuwa zaidi ya kikomo.',
  'welcome.intro.feature2.title': 'Malipo na NSE',
  'welcome.intro.feature2.body':
      'Fuatilia pesa, mkopo na hisa pamoja na matumizi ya kila siku.',
  'welcome.intro.feature3.title': 'Private kwa kanuni',
  'welcome.intro.feature3.body':
      'Hifadhi kwenye kifaa, bila akaunti wala upload.',
  'welcome.intro.footer':
      'Hakuna akaunti. Hakuna kadi. Hakuna muunganiko wa kuanzia.',
  'welcome.whyHeading': 'Kwa nini Pesa Planner',
  'welcome.whySubtitle':
      'Jengwa kwa watumiaji wa M-Pesa kenya. Bila akaunti, upload wala hype.',
  'welcome.never0': 'Upload messa au data yako',
  'welcome.never1': 'Auza au shiriki data yako',
  'welcome.never2': 'Zihitaji akaunti',
  'welcome.privacy.feature0.title': 'Hifadhi kwenye kifaa',
  'welcome.privacy.feature0.body':
      'Misha, bajeti na vikundi huhifadhiwa ndani ya Drift kwenye simu yako.',
  'welcome.privacy.feature1.title': 'Hakuna akaunti',
  'welcome.privacy.feature1.body':
      'Hakuna kuingia au akaunti ya profaili. Data yako haifikii sebua.',
  'welcome.privacy.feature2.title': 'Hakuna upload',
  'welcome.privacy.feature2.body':
      'Messa huweregushwa kwenye kifaa na hakuploadwi.',
  'welcome.privacy.feature3.title': 'AI ni hiari',
  'welcome.privacy.feature3.body':
      'Kaguzi husafiri kupitia proxy yako tu ukiyafungua. Hotuba hii haitumii AI.',
  'welcome.neverHeading': 'Hakuna tutakifanya',
  'welcome.sms.bullet0':
      'Tunapofikia: inbox yako, tu kupata messa ya M-Pesa na benki.',
  'welcome.sms.bullet1':
      'Tunachofanya: tafsiri paybill, till, send, withdrawal na balance kwenye kifaa hiki.',
  'welcome.sms.bullet2':
      'Hakuna kutofanya: upload maudhui ya messa, soma programu nyingine, auauza data.',
  'welcome.smsHow': 'Jinsi ruhusa ya SMS inavyofanya kazi',
  'welcome.sms.granted': 'Mfuko wa SMS umepewa',
  'welcome.sms.blocked': 'Mfuko wa SMS umefungwa',
  'welcome.sms.notGranted': 'Mfuko wa SMS haupewa',
  'welcome.sms.notChecked': 'Ruhusa ya SMS baitajivuzi bado',
  'welcome.sms.bodyGranted':
      'Messa mpya ya M-Pesa inaweza kuifikisha kwa More > M-Pesa Messages & Permissions.',
  'welcome.sms.bodyBlocked':
      'Ruhusu Pesa Planner katika Settings ya Android > Apps > Permissions > SMS, kisha rudi hapa.',
  'welcome.sms.bodyDenied':
      'Unaweza kuendelea bila SMS. Ongeza mishapoko kwa mkono auifikisha CSV statement baadaye.',
  'welcome.sms.bodyDefault':
      'Unaweza kuendelea bila SMS. Ruhusa inahitajika tu ukiyafungua.',
  'welcome.sms.notBlocked': 'Hunaizuwa bila SMS',
  'welcome.sms.manual.title': 'Ongeza mishapoko kwa mkono',
  'welcome.sms.manual.body': 'Andika malipo kwenye Activity ukiweza.',
  'welcome.sms.csv.title': 'Import CSV statement',
  'welcome.sms.csv.body':
      'More > M-Pesa Messages & Permissions > Import statement (CSV). '
          'Inafanya kazi na M-Pesa na banki.',
  'welcome.sms.openSettings': 'Fungua settings',
  'welcome.sms.allow': 'Ruhusu SMS',
  'welcome.sms.checking': 'Kuangalia…',
  'welcome.finish.appearance': 'Muundo',
  'welcome.finish.appearanceHint':
      'Inashiriki mara moja. Auto fuata mipaka ya kifaa chako.',
  'welcome.finish.yourName': 'Jina lako',
  'welcome.finish.nameHint': 'Tunaweza kukuita nani?',
  'welcome.finish.monthlyBudget': 'Bajeti ya mwezi (hiari)',
  'welcome.finish.monthlyBudgetHint':
      'Wekea kikomo kwa kundi moja sasa, au pause na ongeza kwenye Budget baadaye.',
  'welcome.finish.budgetError': 'Weka thamani kubwa ya 0',
  'welcome.finish.budgetErrorLong':
      'Weka kikomo cha mwezi kubwa ya 0, au linganishi kuwa tupu ya kuwaachia.',
  'welcome.finish.budgetChange':
      'Unaweza kubadilisha au kuiondoza wakati wowote kwenye Budget.',
  'welcome.finish.category': 'Kundi',
  'welcome.finish.monthlyLimit': 'Kikomo cha mwezi',
  'welcome.finish.footer':
      'Unaweza kubadilisha muundo, jina na bajeti baadaye.',
  'welcome.finish.skipHint':
      'Unaweza kupasha hatua hii na kurudi wakati wowote.',
  'welcome.finish.allLocal': 'Yote ndani ya kifaa kwa kanuni.',
  'welcome.privateNote':
      'Private kwa kanuni. Hakuna kitu kinachotoka simu hii isipokuwa utachagua AI.',
  'welcome.permissionsHint':
      'Tathmini ruhusa wakati wowote kwa More > M-Pesa Messages & Permissions.',
  'welcome.alreadyTitle': 'Onboarding imekamilika',
  'welcome.alreadyBody':
      'Jina, bajeti na data yako tayari yamewekwa. Unaweza kuendesha mtiririko wa kwanza tena wakati wowote.',
  'welcome.alreadyReplay': 'Replay onboarding',
  'welcome.step': 'Hatua {n} ya {total}',
  'welcome.back': 'Rudi',
  'welcome.skip': 'Pause sasa',
  'welcome.continue': 'Endelea',
  'welcome.continueWithoutSms': 'Endelea bila SMS',
  'welcome.finishButton': 'Maliza',
  'welcome.language': 'Lugha',
  'welcome.english': 'English',
  'welcome.swahili': 'Kiswahili',
  'welcome.languageHint':
      'Chagua lugha ya skrini hii. Inaweza kubadilishwa katika Settings.',
  'why.heading': 'Kwa nini Pesa Planner',
  'why.subtitle':
      'Jengwa kwa watumiaji wa M-Pesa kenya. Bila akaunti, upload wala hype.',
  'why.item0.title': 'Jengwa kwa M-Pesa',
  'why.item0.detail':
      'Messa ya paybill, till, send na withdrawal — pamoja na ada unazolipa.',
  'why.item1.title': 'Private kwa kanuni',
  'why.item1.detail':
      'Hifadhi kwenye kifaa, bila akaunti, na AI tu ukiyafungua.',
  'why.item2.title': 'Inafanya kazi bila intaneti',
  'why.item2.detail': 'Bajeti, ripoti na NSE bila muunganiko.',
  'why.item3.title': 'Jengwa kwa Kenya',
  'why.item3.detail': 'KES, saa za NSE za EAT na vikundi vya M-Pesa vya Kenya.',
  'home.goodMorning': 'Habari ya asubuhi',
  'home.goodAfternoon': 'Habari ya mchana',
  'home.goodEvening': 'Habari ya jioni',
  'home.goodNight': 'Usiku njema',
  'home.welcome': 'Karibu kwa Pesa Planner',
  'home.welcomeBack': 'Karibu tena, {name}',
  'home.balance': 'Balance ya M-Pesa',
  'home.asOf': 'kama wa {date}',
  'home.setupTitle': 'Tuweze kupakua',
  'home.setupBody':
      'Import messa ya M-Pesa yako na Pesa Planner itaukas matumizi, bajeti na balance otomatiki.',
  'home.import': 'Import messa ya M-Pesa',
  'home.snapshot': 'Mwezi huu kwa matukio',
  'home.local': 'Ndani',
  'home.spent': 'Metomwa',
  'home.budget': 'Bajeti',
  'home.noBudget': 'Bajeti haijawekwa',
  'home.topCategory': 'Kundi kuu',
  'home.addBudgetHint':
      'Weka bajeti ya kundi kwenye Budgets kuona kile kilichobaki.',
  'home.insight.overBudgetTitle': 'Umeza bajeti',
  'home.insight.overBudgetDetail': '{over} zaidi ya bajeti yako ya {budget}.',
  'home.insight.almostTitle': 'Ni karibu na bajeti',
  'home.insight.almostDetail': '{left} baki kabla ya kufika {budget}.',
  'home.insight.aLotTitle': 'Baadhi ya kutosha bajeti',
  'home.insight.aLotDetail':
      '{unbudgeted} ya matumizi ya mwezi huu {spent} yana bila kikomo kwa kundi.',
  'home.insight.biggestTitle': 'Kundi kuu: {category}',
  'home.insight.biggestDetail': '{value} · {share}% ya matumizi ya mwezi huu.',
  'home.insight.feesTitle': 'Ada huongozera',
  'home.insight.feesDetail': 'Ulipaya {fees} ada za M-Pesa mwezi huu.',
  'home.insight.cleanTitle': 'Freshi',
  'home.insight.cleanDetail': 'Bila matumizi yakaandikwa mwezi huu bado.',
  'home.insight.steadyTitle': 'Mwezi mwili',
  'home.insight.steadyDetail': 'Kundi kuu ni {category} kwa {value}.',
  'home.income': 'Pato · {month}',
  'home.spentStat': 'Metomwa · {month}',
  'home.netWorth': 'Thabati',
  'home.setBudget': 'Weka bajeti ya mwezi',
  'home.setBudgetHint': 'Sogeza matumizi kwa kundi.',
  'home.monthlyBudget': 'Bajeti ya mwezi',
  'home.left': '{left} baki',
  'home.over': '{over} zaidi ya bajeti',
  'home.leftOf': '{left} baki ya {budget}',
  'home.overOf': '{over} zaidi ya {budget}',
  'home.spentOf': '{spent} ya {limit} metomwa',
  'home.recent': 'Shughali za hivi karibuni',
  'home.seeAll': 'Ona zote',
  'home.noTransactions': 'Bila mishapoko bado',
  'home.noTransactionsBody': 'Import messa ya M-Pesa yako kuanza.',
  'home.importAction': 'Import messa',
  'home.settings': 'Mipangilio',
  'home.loadError':
      'Haikuweza kupakua dashbodi. Data yako salama kwenye simu hii.',
  'home.reports': 'Ripoti: siku kwa mwaka, wawindaji wa kwanza na ada',
  'nav.home': 'Home',
  'nav.transactions': 'Mishapoko',
  'nav.insights': 'Ushahidi',
  'nav.budgets': 'Bajeti',
  'nav.more': 'Zaidi',
  'settings.yourName': 'Jina lako',
  'settings.addName': 'Ongeza jina',
  'settings.editName': 'Badilisha jina',
  'settings.appearance': 'Muundo',
  'settings.auto': 'Auto',
  'settings.light': 'Nuru',
  'settings.dark': 'Giza',
  'settings.colourTheme': 'Mandhari ya rangi',
  'settings.themeHint': 'Chagua palette inayotumika kwenye app yote.',
  'settings.dynamicColour': 'Rangi za dynamic za Material You',
  'settings.dynamicHint':
      'Fuata wallpaper yako na accent ya mfumo wa Android 12+',
  'settings.language': 'Lugha',
  'settings.languageHint':
      'Chagua lugha inayotumika katika onboarding, Home, navigation na Settings.',
  'settings.security': 'Usalama',
  'settings.appLock': 'Kikao cha kifungu',
  'settings.appLockHint': 'PIN au biometri, kuzuika nebere',
  'appLock.title': 'Kikao cha kifungu',
  'appLock.enable': 'Weka kikao cha kifungu',
  'appLock.enableHint':
      'Chagua PIN ya 4–6 namba. Unaweza kuongeza biometri baadaye.',
  'appLock.newPin': 'PIN mpya',
  'appLock.confirmPin': 'Thibitisha PIN',
  'appLock.currentPin': 'PIN ya sasa',
  'appLock.confirmNewPin': 'Thibitisha PIN mpya',
  'appLock.biometrics': 'Tumia biometri pale inapopatikana',
  'appLock.biometricsHint': 'Unaweza bila shaka kurudisha PIN.',
  'appLock.lockAfter': 'Kuzuika baada ya',
  'appLock.immediately': 'Mara moja',
  'appLock.thirtySeconds': 'dakika 30',
  'appLock.oneMinute': 'dakika 1',
  'appLock.fiveMinutes': 'dakika 5',
  'appLock.tenMinutes': 'dakika 10',
  'appLock.oneHour': 'saa 1',
  'appLock.cancel': 'Ghairi',
  'appLock.enableAction': 'Weka',
  'appLock.change': 'Badilisha',
  'appLock.disable': 'Istimua',
  'appLock.enabled': 'Kikao cha kifungu kimewekwa',
  'appLock.disabled': 'Kikao cha kifungu kimewasilizwa',
  'appLock.biometricsEnabled': 'Biometri imewekwa',
  'appLock.biometricsDisabled': 'Biometri imezimwa',
  'appLock.delayUpdated': 'Muda wa kuzuika ubebadilishwa',
  'appLock.locked': 'Kimezuiwa',
  'appLock.pinUpdated': 'PIN imebadilishwa',
  'appLock.pinMismatch': 'Weka PIN mbili zinazolingana za 4–6 namba.',
  'appLock.pinInvalid': 'Weka PIN ya 4–6 namba na ujaribu tena.',
  'appLock.updateError': 'Haiweza kubadilisha kikao cha kifungu. Jaribu tena.',
  'appLock.changePin': 'Badilisha PIN',
  'appLock.disableTitle': 'Istimua kikao cha kifungu',
  'appLock.lockNow': 'Kuzuika sasa',
  'appLock.lockNowHint': 'Kuzuika mara moja na hitaji PIN au biometri.',
  'appLock.on': 'Kikao cha kifungu imewekwa',
  'appLock.off': 'Kikao cha kifungu haipeweki',
  'appLock.onBody':
      'Utapitiwa PIN au biometri baada ya kuchukua nje au kuanza tena.',
  'appLock.offBody':
      'Ongeza biometri au PIN ili mishapoko yako ifike private utapoti app.',
  'appLock.seconds': 'Mara moja',
  'appLock.secondsCount': 'sekunde {count}',
  'appLock.minutes': 'dakika {count}',
  'appLock.hours': 'saa {count}',
  'appLock.changePinItem': 'Badilisha PIN',
  'appLock.disableItem': 'Istimua kikao cha kifungu',
  'appLock.enableItem': 'Weka kikao cha kifungu',
  'settings.data': 'Data',
  'settings.importSms': 'Import messa ya M-Pesa',
  'settings.importSmsHint': 'Soma inbox yako yote na ongeza mishapoko mpya',
  'settings.categories': 'Sarama vikundi',
  'settings.categoriesHint': 'Ongeza, badilisha au futa vikundi vyako',
  'settings.rules': 'Mishipo yaliyohifadhiwa',
  'settings.rulesHint': 'Mabadiliko ya kaguzi otomatiki — badilisha au futa',
  'settings.backup': 'Hifadhi na rudisha',
  'settings.backupHint': 'Tokea CSV na hifadhi ya database, au rudisha moja',
  'settings.privacy': 'Yote binafsi kwenye simu yako.',
  'settings.nameTitle': 'Jina lako',
  'settings.nameHint': 'Tunaweza kukuita nani?',
  'settings.cancel': 'Ghairi',
  'settings.save': 'Hifadhi',

  // Transactions (Activity) list.
  'tx.title': 'Mishapoko',
  'tx.selected': '{n} zilizochaguliwa',
  'tx.selectedLocked': '· {n} ziko kwenye kikomo',
  'tx.clearSelection': 'Futa chaguo',
  'tx.cancelSelection': 'Anisia chaguo',
  'tx.categorize': 'Ganza kundi',
  'tx.categorizeN': 'Ganza kundi {n}',
  'tx.tag': 'Alama',
  'tx.aiCategorize': 'Ganza kundi kwa AI',
  'tx.selectMultiple': 'Chagua vingi',
  'tx.manageCategories': 'Sarama vikundi',
  'tx.importMessages': 'Import messa ya M-Pesa',
  'tx.searchHint': 'Tafuta mpato au kundi',
  'tx.all': 'Zote',
  'tx.today': 'Leo',
  'tx.yesterday': 'Jana',
  'tx.emptyTitle': 'Bila mishapoko bado',
  'tx.emptyBody': 'Import messa ya M-Pesa yako kuona malipo yote hapa.',
  'tx.emptyAction': 'Import messa ya M-Pesa',
  'tx.nothingWithTag': 'Hakuna alama hiyo',
  'tx.nothingFound': 'Hakuna matokeo',
  'tx.nothingWithTagBody':
      'Jaribu alama nyingine, au futa filtri kuona mishapoko yote.',
  'tx.nothingFoundBody': 'Jaribu utafutu, kundi au alama tofauti.',
  'tx.clearFilters': 'Futa filtri',
  'tx.loadError': 'Haikuweza kupakua mishapoko yako. Data yako salama kwenye '
      'simu hii.',
  'tx.aiCategorized': 'AI aligawanya kundi kwa {n} wapande',
  'tx.aiFailed': 'AI ilikataa: {error}',
  'tx.bulkTitle': 'Ganza kundi {n}',
  'tx.bulkUpdated': '{n} imebadilishwa',
  'tx.bulkPartial':
      '{n} imebadilishwa · {skipped} zimekwili (zibandikiwa kwa kundi)',
  'tx.bulkUpdatedKept':
      '{n} imebadilishwa · {n} zimepi (zilizowekwa kwa kundi)',
  'tx.tagsUpdated': 'Alama zimesasishwa',
  'tx.tagTitle': 'Seta {n} mishapoko',
  'tx.tagCount': '{name} · {n}',
  'tx.categoryCount': '{name} · {n}',

  // Transaction details.
  'txdetails.title': 'Maelezo ya Mishapoko',
  'txdetails.party': 'Mshirika',
  'txdetails.description': 'Maelezo',
  'txdetails.datetime': 'Tarehe na saa',
  'txdetails.category': 'Kundi',
  'txdetails.bucket': 'Aina ya pesa',
  'txdetails.tags': 'Alama',
  'txdetails.code': 'Msimbo wa Mishapoko',
  'txdetails.balanceAfter': 'Baki baada',
  'txdetails.addTags': 'Ongeza alama',
  'txdetails.tagOne': '{n} alama',
  'txdetails.tagMany': '{n} alama',
  'txdetails.receivedFrom': 'Kupokea kutoka {who}',
  'txdetails.sentTo': 'Kutumia kwa {who}',
  'txdetails.paidTo': 'Kulipita kwa {who}',
  'txdetails.paidToAccount': 'Kulipita kwa {who} · Akaunti {account}',
  'txdetails.cashWithdrawal': 'Kukopa pesa kwa mtazamo wa {who}',
  'txdetails.cashDeposit': 'Kuweka pesa kwa mtazamo wa {who}',
  'txdetails.airtime': 'Kununua airtime',
  'txdetails.fuliza': 'Fuliza M-PESA',
  'txdetails.transfer': 'Kusafiri kwa {who}',
  'txdetails.copyCode': 'Nakili msimbo',
  'txdetails.codeCopied': 'Msimbo wa msimbo umeakiliwa',
  'txdetails.delete': 'Futa mishapoko',
  'txdetails.deleteTitle': 'Futa mishapoko?',
  'txdetails.deleteBody': 'Itatondolewa kwa ripoti na bajeti zako, na '
      'kupitisha uingizaji wa baadaye.',
  'txdetails.descriptionTitle': 'Maelezo',
  'txdetails.updateCategory': 'Sasisha Kundi',
  'txdetails.similarOne':
      'Kuna mishapoko {n} inayofanana. Unataka kuongeza kundi '
          'hili kwa yote?',
  'txdetails.similarMany':
      'Kuna mishapoko {n} inayofanana. Unataka kuongeza kundi '
          'hili kwa yote?',
  'txdetails.noJustThisOne': 'Hapana, hii pekee',
  'txdetails.yesUpdateAll': 'Ndiyo, sasisha yote',
  'txdetails.categoryChanged': 'Kundi kubadilishwa kuwa {category}',
  'txdetails.updatedAll': 'Mishapoko {n} imewekwa kwa {category}',
  'txdetails.movedTo':
      'Imehusuka kuwa {bucket}. Ripoti na bajeti zimesasishwa.',
  'txdetails.tagsUpdated': 'Alama zimesasishwa',
  'txdetails.smsImport': 'Uingizaji wa SMS',
  'txdetails.save': 'Hifadhi',
  'txdetails.cancel': 'Ghairi',
  'txdetails.editDescription': 'Hariri maelezo',

  // AI Insights.
  'ai.title': 'Ushahidi wa AI',
  'ai.refreshTooltip': 'Harakisha ushahidi',
  'ai.cardTitle': 'Ushahidi wa AI',
  'ai.offLabel': 'Ushahidi wa kifaa · AI bado imezima',
  'ai.onLabel': 'Ushahidi wa kifaa kwanza · AI inaweza kuongeza maneno',
  'ai.bodyOff': 'Kila kitu hapa hikipatikana kwenye kifaa hiki. Maneno ya AI '
      'ni ya hiari: hakuna kitu kinachotumwa kwenye sebua mpaka '
      'uizime na idhinisi ombi.',
  'ai.bodyOn': 'Kila kitu hapa hikipatikana kwenye kifaa hiki. Ukiomba maneno '
      'ya AI, jumla ya mwezi huu na tarehe, aina, kiasi, ada, mpato, '
      'kundi na kikapu cha kila mishapoko kutoka kwenye AI proxy yako '
      '— tu baada ya kuona na idhinisi ombi halisi.',
  'ai.errorTitle': 'Haikuweza kupakua ushahidi wa kifaa',
  'ai.retry': 'Jaribu tena',
  'ai.countOne': '{n} ushahidi unatumia maneno ya AI, yaliyowekwa alama hapa '
      'na si ushauri wa pesa.',
  'ai.countMany': '{n} ushahidi zinatumia maneno ya AI, yaliyowekwa alama hapa '
      'na si ushauri wa pesa.',
  'ai.enable': 'Washa ushahidi wa AI',
  'ai.ask': 'Muulize AI kupinga upya',
  'ai.retryAi': 'Jaribu maneno ya AI tena',
  'ai.sending': 'Tumpwa…',
  'ai.turnOff': 'Washa AI off',
  'ai.enableTitle': 'Washa ushahidi wa AI?',
  'ai.enableBody':
      'Ushahidi wa AI kwanza hikupakua kila kitu kwenye kifaa hiki. '
          'Ukiomba maneno ya AI, hii app inatuma jumla ya mwezi huu na '
          'tarehe, aina, kiasi, ada, mpato, kundi na kikapu cha kila '
          'mishapoko kwenda kwenye AI proxy yako.\n\n'
          'Haitumui msimbo wa mishapoko, salari, maandishi ya SMS '
          'rasmi au maelezo yako. Mwezi mwingine haujatumwa. Proxy '
          'inathibitishwa na siri ya x-ai-key iliyohifadhiwa kwenye '
          'kifaa hiki.\n\n'
          'Unaweza kuzima AI wakati wowote; ushahidi wa kifaa unakaa '
          'fanya kazi bila mtandao wowote.',
  'ai.enableConfirm': 'Washa ushahidi wa AI',
  'ai.cancel': 'Ghairi',
  'ai.enabledSnack': 'Ushahidi wa AI umewasha. Hakuna kitu kitakachotumwa '
      'mpaka uulize na idhinisi ombi.',
  'ai.disabledSnack':
      'Maneno ya AI yamezimika. Ushahidi wa kifaa unakubaliaka.',
  'ai.noResults': 'Bado haijapakua ushahidi. Jaribu harakisha.',
  'ai.nothingToRewrite': 'Hakuna ushahidi wa kupinga upya sasa hivi.',
  'ai.addSecret': 'Ongeza siri ya AI proxy kwanza katika AI proxy & secrets.',
  'ai.applied': 'Maneno ya AI yameingia kwa {n} {insight}.',
  'ai.appliedMany': 'Maneno ya AI yameingia kwa {n} ushahidi.',
  'ai.failed': 'Maneno ya AI haipatikani: {message}',
  'ai.categorizeSnackOne': '{n} wapande waligawanywa.',
  'ai.categorizeSnackMany': '{n} wapande waligawanywa.',
  'ai.categorizeFailed': 'Kugawanya kundi kukataa: {message}',
  'ai.urlRequired': 'Ongeza URL ya proxy kwanza.',
  'ai.urlInvalid': 'Ongeza URL kamili ya http:// au https://.',
  'ai.urlSaved': 'URL ya proxy imehifadhiwa.',
  'ai.secretRequired': 'Ongeza siri ya x-ai-key kwanza.',
  'ai.secretSaved': 'Siri imehifadhiwa kwenye kifaa hiki.',
  'ai.dismissed': 'Umeondoa “{title}”.',
  'ai.undo': 'Futa',
  'ai.restored': 'Ushahidi wote umeshawakilisha tena.',
  'ai.showDismissed': 'Ona {n} zilizopuuzwa',
  'ai.section': 'Ushahidi',
  'ai.emptyDismissed': 'Ushahidi wote wameondolewa',
  'ai.emptyNone': 'Bado hakuna ushahidi',
  'ai.emptyDismissedBody': 'Ushahidi zako zimehifadhiwa kwenye kifaa hiki. Ona '
      'zote tena kufikia orodha yote.',
  'ai.emptyNoneBody': 'Ongeza mishapoko ya M-Pesa au weka bajeti la kundi na '
      'skrini hii itahesabu ushahidi wa kifaa hapa.',
  'ai.showAll': 'Ona ushahidi wote',
  'ai.footnote': 'Ushahidi wa kifaa unatumia maswali kwenye kifaa hiki '
      '(bajeti, historia, ada za mara kwa mara na ada). Maneno '
      'ya AI hubadilisha maandishi tu na hayabadilishi kiasi, '
      'vikundi au maamuzi. Yaliyoundwa na AI yamewekwa alama '
      'na si ushauri wa pesa.',
  'ai.settingsTitle': 'AI proxy & siri',
  'ai.settingsSubtitle': 'Endpoint, siri ya x-ai-key na kugawanya kundi',
  'ai.switchTitle': 'Maneno ya AI',
  'ai.switchOn': 'Washa. Hakuna kitu kitakachotumwa mpaka uulize na '
      'idhinisi ombi.',
  'ai.switchOff': 'OFF. Ushahidi wa kifaa tu; hakuna kitu kinachotoka '
      'kwenye kifaa hiki.',
  'ai.endpoint': 'Endpoint ya proxy',
  'ai.endpointHint': 'Mtpango default huufanya kwenye emulator '
      '(10.0.2.2). Kwa simu halisi tumbe IP ya LAN ya PC yako.',
  'ai.saveUrl': 'Hifadhi URL',
  'ai.useEmulator': 'Tumbe default ya emulator',
  'ai.secretTitle': 'Siri ya x-ai-key',
  'ai.secretLabel': 'Siri iliyohifadhiwa',
  'ai.showSecret': 'Ona siri',
  'ai.hideSecret': 'Ficha siri',
  'ai.secretHint': 'Ilinahitaji kulingana na AI_PROXY_SECRET kwenye '
      'proxy. Imehifadhiwa kwenye kifaa hiki tu; ombi '
      'hauonyeshi siri.',
  'ai.saveSecret': 'Hifadhi siri',
  'ai.categorise': 'Gawanya wapande wasiokaguliwa',
  'ai.categorising': 'Kugawanya…',
  'ai.categoriseHint': 'Inabatchi wapande ambao hujagawanya kwa proxy '
      'iliyopo. Vikundi vya wako, maswali yaliyojifunza '
      'na mishapoko iliyozuilika vina nafasi ya kwanza.',
  'aiInsights.title': 'Agizo za AI',
  'aiInsights.refreshTooltip': 'Harakisha agizo',
  'aiInsights.enableTitle': 'Weka agizo za AI?',
  'aiInsights.enableBody':
      'Agizo za AI kwanza huhesabu kila kitu kwenye kifaa hiki. Ukiuliza '
          'maneno ya AI, app hii kutuma jumla ya mwezi huo na tarehe, aina, '
          'kiasi, ada, mpelezo, kundi na safu ya kila mishapoko kwenye proxy '
          'ya AI yako.\n\nHaitumii msimamo ya mishapoko, salio, SMS ya ndiemi '
          'au maelezo yako. Mwezi mwingine hauitumiwi. Proxy ina otomatiki na '
          'siri ya x-ai-key iliyohifadhiwa kwenye kifaa hiki.\n\nUnaweza kuzima '
          'AI wakati wowote; agizo za kifaa hazikacoderwa bila mtandao.',
  'aiInsights.cancel': 'Ghairi',
  'aiInsights.enableAction': 'Weka agizo za AI',
  'aiInsights.enabledSnack':
      'Agizo za AI zimewekwa. Hakuna kitu kinachotumwa mpaka ulika na '
          'idhinishe ombi.',
  'aiInsights.disabledSnack':
      'Maneno ya AI yamezimwa. Agizo za kifaa hazikacoderwa.',
  'aiInsights.insights': 'Agizo',
  'aiInsights.showDismissed': 'Ona {count} {insight} zilizokatatwa',
  'aiInsights.statusTitle': 'Agizo za AI',
  'aiInsights.statusOn': 'Agizo za kwanza · maneno ya AI yafikirie',
  'aiInsights.statusOff': 'Agizo za kwanza · maneno ya AI haifikiri',
  'aiInsights.statusOnBody':
      'Kila kitu hapa hupimwa kwenye kifaa hiki. Ukiuliza maneno ya AI, '
          'jumla ya mwezi huo na tarehe, aina, kiasi, ada, mpelezo, kundi na '
          'safu ya kila mishapoko zitagoma proxy ya AI yako — tu baada ya '
          'kuangalia na idhinishi ombi sahihi.',
  'aiInsights.statusOffBody':
      'Kila kitu hapa hupimwa kwenye kifaa hiki. Maneno ya AI ni ya '
          'kuchukua: hakuna kitu kinachotumwa kwa proxy mpaka uzime na '
          'idhinishe ombi. Agizo ni taarifa, si ushauri wa fedha.',
  'aiInsights.aiUnavailable':
      'Maneno ya AI hayapatikani: {error}\nAgizo za kifaa hazijabadilishwa.',
  'aiInsights.aiUses':
      '{count} {insight} hutumia maneno ya AI, yaliyotajwa hapa na si '
          'ushauri wa fedha.',
  'aiInsights.busy': 'Kupata…',
  'aiInsights.ask': 'Muulize AI kupandika upya',
  'aiInsights.retryAi': 'Jaribu tena maneno ya AI',
  'aiInsights.enable': 'Weka agizo za AI',
  'aiInsights.turnOff': 'Zima AI',
  'aiInsights.loadFailed': 'Haiweza kupata agizo za kifaa',
  'aiInsights.retry': 'Jaribu tena',
  'aiInsights.empty': 'Bado hakuna agizo',
  'aiInsights.allDismissed': 'Agizo zote zilikatatwa',
  'aiInsights.emptyBody':
      'Ongeza mishapoko ya M-Pesa au weka bajeti ya kundi na screen hii ita '
          'hesabu agizo za kifaa hapa.',
  'aiInsights.dismissedBody':
      'Agizo zako zimehifadhiwa kwenye kifaa hiki. Ona tena ili rejesha '
          'orodha yote.',
  'aiInsights.showAll': 'Ona agizo zote',
  'aiInsights.footnote':
      'Agizo za kifaa hutumia sheria kwenye kifaa (bajeti, historia, '
          'malipo ya mara moja na ada). Maneno ya AI hubadilisha maneno tu na '
          'habadilishi kiasi, vikundi au maamuzi. Yaliyotajwa na AI yameweka '
          'alama na si ushauri wa fedha.',
  'aiInsights.settingsTitle': 'AI proxy na siri',
  'aiInsights.settingsSubtitle':
      'Njia ya endpoint, siri ya x-ai-key na kugawanya',
  'aiInsights.wording': 'Maneno ya AI',
  'aiInsights.wordingOn':
      'Imewekwa. Hakuna kitu kinachotumwa mpaka ulika na idhinishe ombi.',
  'aiInsights.wordingOff':
      'Imezimwa. Agizo za kifaa tu; hakuna kinachotumwa kutoka kwenye kifaa.',
  'aiInsights.endpoint': 'Njia ya proxy',
  'aiInsights.endpointHint':
      'Kwa kipande cha kujaribu (emulator) default ni (10.0.2.2). Kwa simu '
          'halisi tumia IP ya LAN ya PC yako.',
  'aiInsights.saveUrl': 'Hifadhi URL',
  'aiInsights.useEmulator': 'Tumia default ya emulator',
  'aiInsights.secret': 'Siri ya x-ai-key',
  'aiInsights.savedSecret': 'Siri iliyohifadhiwa',
  'aiInsights.hideSecret': 'Ficha siri',
  'aiInsights.showSecret': 'Ona siri',
  'aiInsights.saveSecret': 'Hifadhi siri',
  'aiInsights.secretHint':
      'Ilinahitaji kulingana na AI_PROXY_SECRET kwenye proxy. Imehifadhiwa '
          'kwenye kifaa hiki tu; ombi hauonyeshi siri.',
  'aiInsights.categorising': 'Kugawanya…',
  'aiInsights.categorise': 'Gawanya wapande wasiokaguliwa',
  'aiInsights.categoriseHint':
      'Inabatchi wapande ambao hujagawanya kwa proxy iliyopo. Vikundi vya '
          'wako, maswali yaliyojifunza na mishapoko iliyozuilika vina nafasi '
          'ya kwanza.',
  'aiInsights.loadError': 'Haiweza kupata agizo: {error}',
  'aiInsights.noLoaded':
      'Bado hakuna agizo zilizopatikana. Jaribu kuharakisha.',
  'aiInsights.noRewrite': 'Hakuna agizo za kupandika upya wakati huu.',
  'aiInsights.noSecret':
      'Ongeza siri ya AI proxy kwenye AI proxy na siri kwanza.',
  'aiInsights.applied': '{applied} wapande wamegawanywa.',
  'aiInsights.aiApplied': 'Maneno ya AI yameimara kwa {count} {insight}.',
  'aiInsights.aiFailed': 'Maneno ya AI hayapatikani: {error}',
  'aiInsights.categoriseFailed': 'Kugawanya kukaosa: {error}',
  'aiInsights.noUrl': 'Weka URL ya proxy kwanza.',
  'aiInsights.invalidUrl': 'Weka URL kamili ya http:// au https://.',
  'aiInsights.urlSaved': 'URL ya proxy imehifadhiwa.',
  'aiInsights.noSecretSave': 'Weka siri ya x-ai-key kwanza.',
  'aiInsights.secretSaved': 'Siri imehifadhiwa kwenye kifaa hiki.',
  'aiInsights.restored': 'Agizo zote zimerudishwa.',
  'aiInsights.dismissed': 'Agizo “{title}” lilikatatwa.',
  'aiInsights.undo': 'Futa',
  // Budget.
  'budget.title': 'Bajeti',
  'budget.add': 'Ongeza bajeti',
  'budget.emptyTitle': 'Bado hakuna bajeti',
  'budget.emptyBody': 'Weka kikomo cha mwezi kwa vikundi kama Groceries au '
      'Eating Out na fuata maendeleo hapa.',
  'budget.createFirst': 'Unza bajeti ya kwanza',
  'budget.yourBudgets': 'Bajeti zako',
  'budget.unbudgeted': 'Matumizi bila bajeti',
  'budget.setLimit': 'Weka kikomo',
  'budget.left': 'Baki ya kutumia',
  'budget.over': 'Zaidi ya bajeti kwa',
  'budget.perDay': 'Karibu {amount} kwa siku kwa siku {days}',
  'budget.spentOf': '{spent} ya {limit}',
  'budget.remaining': '{amount} baki',
  'budget.overLimit': '{amount} zaidi ya kikomo',
  'budget.overBadge': 'Zaidi',
  'budget.editLimit': 'Hariri kikomo',
  'budget.removeMenuItem': 'Ondoa',
  'budget.dialogEdit': 'Hariri bajeti',
  'budget.dialogNew': 'Bajeti mpya',
  'budget.dialogAllCategorised': 'Kila kundi tayari ana bajeti.',
  'budget.dialogCategory': 'Kundi',
  'budget.dialogLimit': 'Kikomo cha mwezi',
  'budget.dialogError': 'Weka thamani kubwa ya 0',
  'budget.dialogCancel': 'Ghairi',
  'budget.dialogSave': 'Hifadhi',
  'budget.removeTitle': 'Ondoa bajeti?',
  'budget.removeBody': 'Simamua fuatilia kikomo kwa {category}.',
  'budget.removeAction': 'Ondoa',

  // Reports.
  'reports.title': 'Ripoti',
  'reports.importTooltip': 'Import SMS ya M-Pesa',
  'reports.daily': 'Kila siku',
  'reports.weekly': 'Kwa wiki',
  'reports.monthly': 'Kwa mwezi',
  'reports.quarterly': 'Kwa mwezi wa tatu',
  'reports.semiAnnual': 'Kwa mwezi mbili',
  'reports.annual': 'Kwa mwaka',
  'reports.previous': 'Ili ya kabla',
  'reports.next': 'Inayofuata',
  'reports.netBalance': 'Balance ya jumla',
  'reports.income': 'Pato',
  'reports.spent': 'Metomwa',
  'reports.fees': 'Ada',
  'reports.feesCard': 'Ada na Fuliza',
  'reports.feesCardBody': '{amount} ada · muhtasari na maelezo ya Fuliza',
  'reports.noSpendingTitle': 'Hakuna matumizi kwa kipindi hiki',
  'reports.noSpendingBody':
      'Jaribu kipindi kingine, au import messa ya M-Pesa yako.',
  'reports.donutTitle': 'Matumizi kwa kundi',
  'reports.donutSubtitle': 'Gusa sehemu au safu ili kuona maelezo',
  'reports.trendTitle': 'Mwashikaji wa matumizi',
  'reports.trendSubtitle': 'Matumizi kwa {unit}',
  'reports.payeesTitle': 'Wawindaji wa kwanza',
  'reports.payeesSubtitle': 'Gusa safu ili kuona asilimia yake',
  'reports.colCategory': 'Kundi',
  'reports.colAmount': 'Kiasi',
  'reports.colShare': 'Asilimia',
  'reports.colPeriod': 'Kipindi',
  'reports.colSpent': 'Metomwa',
  'reports.colRank': '#',
  'reports.colPayee': 'Mpato',
  'reports.totalSpent': 'Jumla ya metomwa',
  'reports.percentOfSpent': '{percent}% ya matumizi',
  'reports.shareOfSpending': '{pct}% ya matumizi',
  'reports.delta': '{pct}% matumizi ikilinganishwa na ya awali',
  'reports.loadError': 'Haipo ripoti. Data yako sali kwenye kifaa hiki.',

  // Fees & Fuliza.
  'fees.title': 'Ada na Fuliza',
  'fees.feesPaid': 'Ada zilizolipwa',
  'fees.averageFee': 'Ada ya kati',
  'fees.withFees': 'Zenye ada',
  'fees.fulizaInterest': 'Riba ya Fuliza',
  'fees.dayLabel': 'Siku {n}: {amount}',
  'fees.fulizaBorrowed': 'Fuliza iliyochukuliwa',
  'fees.fulizaCount': '{count} mishapoko ya Fuliza',
  'fees.fulizaCountOne': '{count} mishapoko ya Fuliza',
  'fees.fulizaCountMany': '{count} mishapoko ya Fuliza',
  'fees.noFees': 'Hakuna ada kwa kipindi hiki.',
  'fees.byCategory': 'Ada kwa kundi',
  'fees.byType': 'Ada kwa aina',
  'fees.daily': 'Ada za kila siku',
  'fees.dayTooltip': 'Siku {n}: {amount}',
  'fees.loadError': 'Haikuweza kupakua ada na maelezo ya Fuliza. Data yako '
      'salama kwenye simu hii.',

  // Assets.
  'assets.title': 'Mali',
  'assets.add': 'Ongeza',
  'assets.netWorth': 'Thabati',
  'assets.assets': 'Mali',
  'assets.liabilities': 'Dhamana',
  'assets.nsePortfolio': 'Hifadhi ya NSE',
  'assets.portfolioValue': '{value} thamani · {pl}',
  'assets.holding': '{symbol} · {shares}',
  'assets.costLine': 'gharama {cost} · {pl}',
  'assets.whereMoney': 'Mta wa pesa yako',
  'assets.assetsSection': 'Mali',
  'assets.liabilitiesSection': 'Dhamana',
  'assets.wallet': 'Pfuddo ya M-Pesa',
  'assets.walletAuto': 'Otomatiki · {time}',
  'assets.empty': 'Ongeza ukokotoji, mali ya ardhi, vyama vya biashara…',
  'assets.addItem': 'Ongeza kitu',
  'assets.editItem': 'Hariri kitu',
  'assets.assetSegment': 'Mali',
  'assets.liabilitySegment': 'Dhamana',
  'assets.name': 'Jina',
  'assets.nameHint': 'Mfano. M-Shwari, Ardhi ya Kisumu',
  'assets.nameHintLiability': 'Mfano. Mkopo wa gari',
  'assets.kindCash': 'Pesha',
  'assets.kindBankAccount': 'Akunti ya benki',
  'assets.kindSavings': 'Ekicha',
  'assets.kindInvestment': 'Uwekezaji',
  'assets.kindProperty': 'Properties',
  'assets.kindVehicle': 'Gari',
  'assets.kindBusiness': 'Biashara',
  'assets.kindOther': 'Nyingine',
  'assets.kindLoan': 'Mkopo',
  'assets.kindCreditFuliza': 'Credit / Fuliza',
  'assets.kindOwedToSomeone': 'Mtulani',
  'assets.kindOtherDebt': 'Udhibiti mengine',
  'assets.kindMPesaWallet': 'Tasha ya M-Pesa',
  'assets.type': 'Aina',
  'assets.currentValue': 'Thamani ya sasa',
  'assets.amountOwed': 'Kiasi kisicholipwa',
  'assets.save': 'Hifadhi',
  'assets.cancel': 'Ghairi',
  'assets.edit': 'Hariri',
  'assets.delete': 'Futa',
  'assets.deleteTitle': 'Futa "{name}"?',
  'assets.deleteBody': 'Hii haiwezi kubadilishwa tena.',
  'assets.removeHoldingTitle': 'Ondoa {symbol}?',
  'assets.removeHoldingBody':
      'Hii inaondoa hifadhi na thamani yake kwenye thabati lako.',
  'assets.addHolding': 'Ongeza hifadhi ya NSE',
  'assets.symbol': 'Simu (mfano. SCOM)',
  'assets.shares': 'Pawingu',
  'assets.avgPrice': 'Soko la soko la kati',
  'assets.addAction': 'Ongeza',
  'assets.nameError': 'Taja jina',
  'assets.valueError': 'Weka kiasi sahihi',
  'assets.deleteHolding': 'Futa hifadhi',

  // NSE Market Watch.
  'nse.title': 'Fuata NSE',
  'nse.refresh': 'Harakisha quotes',
  'nse.refreshing': 'Harakisha…',
  'nse.marketOpen': 'Soko linapokuwa',
  'nse.marketClosed': 'Soko linapumuka',
  'nse.quotes': 'Quotes',
  'nse.tickerCount': '{count} nashamba',
  'nse.hours': '9:00 AM – 3:00 PM EAT, wiki',
  'nse.open': 'BU',
  'nse.closed': 'ZIMBO',
  'nse.live': 'LIVE',
  'nse.stale': 'SENGEU',
  'nse.offline': 'BOHECA',
  'nse.emptyState': 'EOFU',
  'nse.loading': 'INAPAKI',
  'nse.feed': 'Kifungu',
  'nse.feedHint': 'URL ya JSON inapakuliwa wakati skrini hii imewaka. '
      'Inakapa default kwenye proxy ya kifaa kwenye port 3000; '
      'tumia URL ya JSON ya static (data branch au Pages) '
      'kwa feed iliyowekwa ndani. Kwa simu halisi tumbe IP ya '
      'LAN ya PC yako (mfano http://192.168.1.10:3000/api/nse), '
      'sii anwani ya emulator.',
  'nse.urlLabel': 'URL ya quotes',
  'nse.urlHint': 'https://host/nse.json',
  'nse.keyLabel': 'Siri ya API ya proxy (hiari)',
  'nse.keyHint': 'Tu kama proxy inahitaji',
  'nse.saveRefresh': 'Hifadhi & harakisha',
  'nse.sandbox': 'Data ya sandbox',
  'nse.sample': 'Data ya sampuli',
  'nse.useDefault': 'Tumbe default',
  'nse.refreshHint': 'Quotes huharakisha kila dakika 60 wakati soko '
      'linapokuwa, kisha kila dakika 5 wakati linapumuka. '
      'Skrini hii inasoma tu feed.',
  'nse.noQuotesOfflineTitle': 'Hakuna quotes zilizohifadhiwa',
  'nse.noQuotesTitle': 'Inakupata quotes',
  'nse.noQuotesOfflineBody':
      'Feed haiwezi kufikia na hakuna quotes zilizohifadhiwa. '
          'Angalia URL (na siri ya proxy) chini, kisha harakisha.',
  'nse.noQuotesBody': 'Quotes zitakuja hapa baada ya kukamilisha kwanza '
      'kutoka NSE feed.',
  'nse.offlineFresh': 'BOHECA — {detail}. Inaonyesha quotes zilizohifadhiwa '
      'zilizopita; angalia URL na siri yoyote ya proxy, '
      'kisha harakisha.',
  'nse.offlineEmpty': 'BOHECA — {detail}. Hakuna quotes zilizohifadhiwa. '
      'Angalia URL na siri ya proxy chini, kisha harakisha.',
  'nse.staleMessage': 'SENGEU — harakisha ya kwanza ya mafanikio ilikuwa '
      '{age} mmoja. Quotes hubadilika pali feed kujibu.',
  'nse.updated': 'Imesawasilishwa {time} · {relative}',
  'nse.waitingFirst': 'Inakupatia kufikia kwanza…',
  'nse.noDataYet': 'Bado hakuna data ya feed',
  'nse.saved': 'Feed imesasishwa.',
  'nse.invalidUrl': 'Ongeza URL ya feed halali ya http(s).',
  'nse.cachedNote': 'Quotes zimehifadhiwa kwenye kifaa hiki na haziwa ya '
      'wakati halisi. Feed inasoma tu.',
  'nse.disclaimer': 'Data ya kuchelewa, ya taarifa — si ya wakati halisi '
      'na si ushauri wa uwekezaji.',
  'nse.traded': '{count} zilizobidi',
  'nse.yield': 'yield {value}%',
  'nse.justNow': 'sasa hivi',
  'nse.minAgo': '{n} dakika zilizopita',
  'nse.hourAgo': '{n} saa zilizopita',
  'nse.dayAgo': '{n} siku zilizopita',
  'nse.delayed': 'Kuchelewa, ya taarifa',
  'nse.retry': 'Harakisha tena',
  'nse.up': 'inapanda',
  'nse.down': 'inapungua',
  'nse.unchanged': 'haibadiliki',
  'nse.unavailable': 'haipatikani',
  'nse.reopens': 'Inaisha saa {time} EAT',
  'nse.keyStored': 'Iibaki kwenye kifaa hiki.',
  'nse.checkFeed': 'Soma settings za feed',
  'nse.relativeNow': 'sasa hivi',
  'nse.relativeMinutes': '{n}m iliyopita',
  'nse.relativeHours': '{n}h iliyopita',
  'nse.relativeDays': '{n}d iliyopita',

  // Tags.
  'tags.title': 'Sarama Alama',
  'tags.newTag': 'Alama mpya',
  'tags.nameLabel': 'Jina (bila #)',
  'tags.nameHint': 'SideHustle',
  'tags.renameTitle': 'Badilisha jina la alama',
  'tags.renameLabel': 'Jina',
  'tags.deleteTitle': 'Futa "#{name}"?',
  'tags.deleteBody': 'Mishapoko yako yana historia; alama inaondolewa.',
  'tags.empty': 'Bado hakuna alama. Unza moja kuanzia.',
  'tags.info': 'Alama zinagawanya mishapoko kwa unana, kama '
      '#SideHustle au #Chama. Zinabaki kwenye kifaa hiki.',
  'tags.count': '{n} mishapoko',
  'tags.rules': 'Mishipo yaliyohifadhiwa',
  'tags.rulesBody': 'Mishipo ya mpato yanaingiliza alama kwa wapande '
      'wanaolingana. Ona au harili hapa.',
  'tags.add': 'Ongeza',
  'tags.save': 'Hifadhi',
  'tags.edit': 'Hariri',
  'tags.delete': 'Futa',
  'tags.cancel': 'Ghairi',

  // More hub.
  'more.title': 'Zaidi',
  'more.addName': 'Ongeza jina lako',
  'more.profileSubtitle': 'Profaili, muundo na onewano',
  'more.groupMoney': 'Pesa na Mali',
  'more.groupAnalytics': 'Analytics na Soko',
  'more.groupOrganization': 'Mpangilio',
  'more.groupPermissions': 'Ruhusa na Mipangilio',
  'more.groupCommunity': 'Jamii',
  'more.assetsTitle': 'Mali',
  'more.assetsSubtitle': 'Pesa, ukokotoji, mkopo na thabati',
  'more.reportsTitle': 'Ripoti',
  'more.reportsSubtitle':
      'Kila siku hadi mwaka, wawindaji wa kwanza, ada na Fuliza',
  'more.aiTitle': 'Ushahidi wa AI',
  'more.aiSubtitle': 'Gawanya wapande kwa proxy kwa batch',
  'more.nseTitle': 'Fuata NSE',
  'more.nseSubtitle': 'Orodha ya kufuatilia na hali ya soko',
  'more.categoriesTitle': 'Sarama Vikundi',
  'more.categoriesSubtitle': 'Vikundi vya msingi na vya kubwa',
  'more.tagsTitle': 'Sarama Alama',
  'more.tagsSubtitle': 'Alama zilizobadilika na mishipo yaliyohifadhiwa',
  'more.smsTitle': 'Messa ya M-Pesa & Ruhusa',
  'more.smsSubtitle': 'Ruhusa ya SMS, ujumbe na uingizaji upya',
  'more.notificationsTitle': 'Mtangazo',
  'more.notificationsSubtitle':
      'Alerts za bajeti, muhtasari wa wiki, alerts za NSE',
  'more.profileTitle': 'Profaili',
  'more.profileSubtitle2': 'Jina, huduma ya muundo na chaguo za data',
  'more.aboutTitle': 'Kuhusu',
  'more.aboutSubtitle': 'Kwa nini Pesa Planner, faragha na data',
  'more.shareTitle': 'Shirikisha na Marafiki',
  'more.shareSubtitle': 'Mpe mtu mwongozo kufuatilia M-Pesa & NSE',
  'more.shareText':
      'Ninapfuata matumizi yangu ya M-Pesa na hifadhi zangu za NSE '
          'kwenye Pesa Planner — bila intaneti, kwenye kifaa. '
          'Jaribu: https://example.com/mpesa_planner',

  // SMS permissions.
  'sms.title': 'Messa ya M-Pesa & Ruhusa',
  'sms.granted': 'Ruhusa ya SMS imepitwa',
  'sms.notGranted': 'Ruhusa ya SMS haipitwa',
  'sms.notChecked': 'Bado haijajadiliwa',
  'sms.allow': 'Ruhusu SMS',
  'sms.grantedLabel': 'Imepitwa',
  'sms.openSettings': 'Fungua mipangilio',
  'sms.blockedBody': 'Ruhusa imefungwa. Ruhusu Pesa Planner katika Android '
      'Settings > Apps > Permissions > SMS, kisha rudi.',
  'sms.howWeUse': 'Tunaitumia ruhusa ya SMS',
  'sms.howWeUseBody': 'Pesa Planner inasoma inbox ya messa tu ili kutambua '
      'messa ya M-Pesa na benki, inatafsiri kwenye kifaa hiki, '
      'na hakuna upload ya maudhui ya messa. Google Play '
      'inahitaji ujumbe huu kwa ruhusa ya SMS. Kwa Android 14 '
      'na zaidi ni app ya SMS ya kwenye msingi pekee inayoweza '
      'kusoma SMS, kwa hiyo ukikataa hapa weka Pesa Planner '
      'kama app ya SMS ya kwenye msingi au import upya kutoka '
      'hapo.',
  'sms.reimport': 'Import upya inbox yote',
  'sms.importStatement': 'Import statement (CSV)',
  'sms.csvOnly': 'Tu CSV — statement za PDF bado hazijawasaidishwa.',
  'sms.unparsed': 'Messa isiyotafsiriwa',
  'sms.unparsedNone': 'Hakuna. Kila mistari ya M-Pesa, benki na statement '
      'yameathirika.',
  'sms.resultTitle': 'Uingizaji wa statement',
  'sms.scanned': 'Imescan: mistari {n}',
  'sms.added': 'Yaliongezwa',
  'sms.duplicates': 'Nyaya',
  'sms.notCompleted': 'Isiyokamilika',
  'sms.notRecognised': 'Haitafsiriwa',
  'sms.ok': 'Sawa',
  'sms.errorTitle': 'Haiweza kuimport statement',
  'sms.readError': 'Haiweza kufunga "{file}".',
  'sms.pickerError': 'Haiweza kufungua chaguo ya faili: {error}',
  'sms.importError': 'Haiweza kufunga "{file}": {error}',
  'sms.statusLabel': 'Hali: {status}',

  // Saved payee rules.
  'rules.title': 'Mishipo yaliyohifadhiwa',
  'rules.editTitle': 'Hariri mishipo',
  'rules.payee': 'Mpato',
  'rules.cancel': 'Ghairi',
  'rules.save': 'Hifadhi',
  'rules.edit': 'Hariri',
  'rules.delete': 'Futa',
  'rules.updated': 'Mishipo imesasishwa · mishapoko {n} yamegawanywa upya',
  'rules.deleteTitle': 'Futa mishipo?',
  'rules.deleteBody': '"{pattern}" haitaitumia kugawanya kundi otomatiki. '
      'Mishapoko yaliyotumia kundi yanaibaki.',
  'rules.loadError': 'Haikuweza kupakua mishipo yako yaliyohifadhiwa. Data '
      'yako salama kwenye simu hii.',
  'rules.emptyTitle': 'Hakuna mishipo yaliyohifadhiwa',
  'rules.emptyBody': 'Utuapanga kundi kwa mpato, mishipo hii huhifadhiwa. '
      'Harili au futa hapa badala ya kutafuta mishapoko '
      'ya zamani.',
  'rules.infoBody': 'Mishipo yanaingilika wakati messa mpya zinapouza. '
      'Kufuta moja haibadilishi mishapoko yaliyohifadhiwa '
      'tayari.',
  'rules.usedIn': '→ {category} · tumeshwa {n} {transaction}',

  // Search.
  'search.title': 'Tafuta',
  'search.hint': 'Tafuta mpato, kundi au maelezo',
  'search.empty': 'Andika kuitafuta mishapoko yako.',
  'search.noResults': 'Hakuna mishapoko inayolingana na “{query}”.',
  'search.loadError': 'Haikuweza kutaftua mishapoko yako. Data yako salama '
      'kwenye simu hii.',

  // Import preview.
  'import.pdfUnsupportedTitle': 'PDF bado hainguwekwa',
  'import.pdfUnsupportedBody':
      'Statement za PDF bado haziwezi kubadilishwa. Tuma CSV kutoka '
          'programu ya M-Pesa kisha kuuingiza hapo. Hakuna kitu kiliingizwa.',
  'import.back': 'Rudi',
  'import.previewTitle': 'Onyesha ujumbe',
  'import.previewWithName': 'Onyesha · {name}',
  'import.file': 'Faili: {name}',
  // About.
  'about.title': 'Kuhusu',
  'about.tagline': 'M-Pesa ya kifaa, bajeti na fuatilia NSE bila intaneti.',
  'about.chipDevice': 'Kwenye kifaa',
  'about.chipNoAccount': 'Bila akaunti',
  'about.chipMpesa': 'M-Pesa',
  'about.whyHeading': 'Kwa nini Pesa Planner',
  'about.privacyHeading': 'Faragha na data',
  'about.privacy.storedTitle': 'Imehifadhiwa kwenye kifaa',
  'about.privacy.storedBody':
      'Mishapoko, bajeti, vikundi na mipangiko yako yako '
          'hukaa ndani ya database ya kifaa kwenye simu yako.',
  'about.privacy.noAccountTitle': 'Bila akaunti',
  'about.privacy.noAccountBody':
      'Hakuna kuingia na akaunti ya profaili. Data yako '
          'haifikii sebua.',
  'about.privacy.noUploadsTitle': 'Hakuna upload',
  'about.privacy.noUploadsBody':
      'SMS inafanywa kwenye kifaa. AI ni ya hiari na imezima '
          'isipokuwa uichoreleza. App hii haitumui data kwa '
          'ushahidi wa kifaa kwenye Home.',
  'about.privacy.note': 'Kufuta app inaondoa database ya kifaa yako. Toa '
      'backup kwanza kama unataka kuweka data yako.',
  'about.permissionsHeading': 'Ruhusa',
  'about.permissions.smsTitle': 'SMS (hiari)',
  'about.permissions.smsBody':
      'Inahitajika tu ukichagua kupaka messa. Ukikataa, '
          'unaweza bado kuongeza mishapoko kwa mkono au import '
          'statement (CSV) kutoka More > M-Pesa Messages.',
  'about.permissions.notificationsTitle': 'Mtangazo (hiari)',
  'about.permissions.notificationsBody':
      'Alerts za bajeti na muhtasari, tu ukichagua.',
  'about.permissions.lockTitle': 'Kikao cha kifungu (mada)',
  'about.permissions.lockBody':
      'Olaya ya biometri/PIN haipo katika ujenzi huu. '
          'Hakuna kizamo cha kuzuika kwa sababu haijawezwa.',
  'about.replayTitle': 'Cheza onboarding tena',
  'about.replayBody': 'Endesha mtiririko wa kwanza tena. Jina lako, bajeti '
      'zako na data zibaki.',
  'about.footer': 'Pesa Planner {version} · Jengwa kwa watumiaji wa '
      'M-Pesa kenya.',

  // App lock settings.
  'lock.title': 'Kikao cha kifungu',
  'lock.enableTitle': 'Washa kikao cha kifungu',
  'lock.pinHint': 'Chagua PIN ya namba 4–6. Unaweza kuongeza biometri '
      'baadaye.',
  'lock.newPin': 'PIN mpya',
  'lock.confirmPin': 'Thibitisha PIN',
  'lock.biometricsSwitch': 'Tumia biometri ukiwaya',
  'lock.biometricsSwitchHint': 'Bado unaweza kukaa kwenye PIN.',
  'lock.lockAfter': 'Zika baada ya',
  'lock.immediately': 'Mara moja',
  'lock.thirtySeconds': 'dakika 30',
  'lock.oneMinute': 'dakika 1',
  'lock.fiveMinutes': 'dakika 5',
  'lock.tenMinutes': 'dakika 10',
  'lock.oneHour': 'saa 1',
  'lock.enable': 'Washa',
  'lock.enableError': 'Andika PINs zinazolingana 4–6.',
  'lock.pinInvalid': 'Andika PIN ya 4–6 namba na jaribu tena.',
  'lock.enabledSnack': 'Kikao cha kifungu kimewasha',
  'lock.changeTitle': 'Badilisha PIN',
  'lock.currentPin': 'PIN ya sasa',
  'lock.changeAction': 'Badilisha',
  'lock.pinUpdated': 'PIN imesasishwa',
  'lock.disableTitle': 'Zuia kikao cha kifungu',
  'lock.disableAction': 'Zuia',
  'lock.disabledSnack': 'Kikao cha kifungu kimezimika',
  'lock.onTitle': 'Kikao cha kifungu kimepo',
  'lock.offTitle': 'Kikao cha kifungu haipo',
  'lock.onBody': 'Utakaribwa na PIN au biometri baada ya kipindi cha '
      'nje au kwenye kuanzisha kifaa.',
  'lock.offBody': 'Ongeza olaya ya biometri au PIN ili mishapoko yakuwa '
      'ya faragha wakati app haipatikani.',
  'lock.biometrics': 'Tumia biometri',
  'lock.biometricsHint': 'Inakaa kwenye PIN.',
  'lock.biometricsOnSnack': 'Biometrics imewashwa',
  'lock.biometricsOffSnack': 'Biometrics zimezimika',
  'lock.lockNow': 'Zika sasa',
  'lock.lockNowHint': 'Zika mara moja na hitaji PIN au biometri.',
  'lock.lockedSnack': 'Imezimika',
  'lock.delayUpdated': 'Muda wa kuzuika umesasishwa',
  'lock.changePinButton': 'Badilisha PIN',
  'lock.disableButton': 'Zuia kikao cha kifungu',
  'lock.error': 'Haiweza kusasisha kikao cha kifungu. Jaribu tena.',
  'lock.minutes': 'dakika {n}',
  'lock.hours': 'saa {n}',
  'lock.seconds': 'dakika {n}',

  // Charts, range picker and category picker.
  'chart.dataTable': 'Jedwali ya data',
  'chart.showChart': 'Charti',
  'chart.emptyNoData': 'Hakuna data kwa kipindi hiki',
  'chart.emptyNoSpending': 'Hakuna matumizi kwa kipindi hiki',
  'chart.emptyNoIncomeSpending': 'Hakuna pato wala matumizi kwa kipindi hiki',
  'chart.emptyNoNse': 'Bado hakuna hifadhi za NSE',
  'chart.emptyNoNetWorth': 'Bado hakuna historia ya thabati',
  'chart.other': 'Nyingine',
  'chart.categoriesCount': '{n} vikundi',
  'chart.ofSpending': '{pct}% ya matumizi',
  'chart.totalSpent': 'Jumla ya metomwa',
  'chart.nsePortfolio': 'Hifadhi ya NSE',
  'chart.totalSincePurchase': 'Jumla {value} · {pl} kutoka kupatikana',
  'chart.holdingsSubtitle':
      'Muundo na mapato/upoza kwenye bei za soko za hivi karibuni',
  'chart.unpricedHoldings': '{n} hifadhi bila bei ya soko bado na zimeondolewa',
  'chart.holdings': 'Hifadhi za NSE',
  'chart.holdingsSummary': 'Bado hakuna hifadhi za NSE.',
  'chart.holdingsSummaryData':
      'Hifadhi za NSE. Thamani ya jumla {value}, mapato/upoza ya jumla '
          '{pl} ({pct}%).',
  'chart.gainLoss': 'Mapato/upoza',
  'chart.gainLossPercent': 'Mapato/upoza %',
  'chart.symbol': 'Alama',
  'chart.name': 'Jina',
  'chart.shares': 'Pawingu',
  'chart.price': 'Bei',
  'chart.value': 'Thamani',
  'chart.cost': 'Gharama',
  'chart.category': 'Kundi',
  'chart.period': 'Kipindi',
  'chart.payee': 'Mpato',
  'chart.amount': 'Kiasi',
  'chart.share': 'Asilimia',
  'chart.rank': '#',
  'chart.fees': 'Ada',
  'chart.budget': 'Bajeti',
  'chart.date': 'Tarehe',
  'chart.wallet': 'Pfuddo',
  'chart.assets': 'Mali',
  'chart.liabilities': 'Dhamana',
  'chart.netWorth': 'Thabati',
  'chart.income': 'Pato',
  'chart.spent': 'Metomwa',
  'chart.net': 'Jumla',
  'chart.legendIncome': 'Pato',
  'chart.legendSpent': 'Metomwa',
  'chart.legendDailySpend': 'Matumizi ya kila siku',
  'chart.legendBudgetLimit': 'Kikomo cha bajeti',
  'chart.netLine': 'Jumla {value}',
  'chart.incomeVsSpending': 'Pato dhidi ya matumizi',
  'chart.incomeExpensesPerPeriod': 'Pato na matumizi kwa kipindi',
  'chart.incomeVsSpendingSummary':
      'Pato dhidi ya matumizi. Pato {income}, matumizi {expenses}, '
          'jumla {net}.',
  'chart.topPayees': 'Wawindaji wa kwanza',
  'chart.topPayeesSubtitle': 'Gusa ncha ya kuona asilimia yake',
  'chart.merchantsSummary': 'Wawindaji wa kwanza. {items}',
  'chart.merchantInspector':
      '{name} ni {share}% ya matumizi kwa kipindi hiki ({amount}).',
  'chart.spendingTrend': 'Mwashikaji wa matumizi',
  'chart.dailySpendBudget': 'Matumizi ya kila siku dhidi ya bajeti yako',
  'chart.noBudgetSet': 'Hakuna bajeti ya mwezi — ongeza katika Bajeti',
  'chart.tooltipSpent': 'Metomwa {amount}',
  'chart.tooltipBudget': 'Bajeti {amount}',
  'chart.trendSummaryBudget':
      'Mwashikaji wa matumizi. Jumla ya metomwa {spent} dhidi ya bajeti '
          'ya {budget}.',
  'chart.trendSummaryNoBudget':
      'Mwashikaji wa matumizi. Jumla ya metomwa {spent}. Hakuna bajeti '
          'ya mwezi.',
  'chart.netWorthOverTime': 'Thabati kwa wakati',
  'chart.netWorthSubtitle':
      'Pfuddo pamoja na mali na hifadhi za leo, zisizoorodheshwa na '
          'dhamana',
  'chart.netWorthSummary':
      'Thabati kwa wakati. Thabati ya mwisho ni {value} kutoka {label}.',
  'chart.spendingByCategory': 'Matumizi kwa kundi',
  'chart.sliceHint': 'Gusa sehemu ya kuona maelezo',
  'chart.donutSummary': 'Matumizi kwa kundi, jumla {total}. {items}.',
  'chart.donutSummaryEmpty': 'Hakuna matumizi kwa kipindi hiki.',

  // Time-range chips in the chart selector.
  'range.week': 'Wiki',
  'range.threeMonths': 'Miezi 3',
  'range.year': 'Mwaka',
  'range.custom': 'Kipihimo',
  'range.startDate': 'Tarehe ya kuanza',
  'range.endDate': 'Tarehe ya kumaliza',
  'range.chooseDates': 'Chagua tarehe ya kuanza na ya kumaliza',

  // Category picker and manager.
  'category.newCategory': 'Kundi mpya',
  'category.renameCategory': 'Badilisha jina la kundi',
  'category.cancel': 'Ghairi',
  'category.save': 'Hifadhi',
  'category.nameHint': 'Mfano. Paka, Zawadi, Side hustle',
  'category.duplicateError': '"{name}" ni tupu au ipo tayari',
  'category.chooseCategory': 'Chagua kundi',
  'category.new': 'Mpya',
  'category.applyToPayee': 'Tumia kwa wote kutoka kwa mpato huu',
  'category.applyHint': 'Messa ya baadaye itatumia hii pia',
  'category.renameError': 'Haiweza kubadilishwa kuwa "{name}"',
  'category.deleteTitle': 'Futa "{name}"?',
  'category.deleteBody':
      'Mishapoko yako yahamishwa kuwa "Nyingine" na bajeti yako '
          'inaondolewa.',
  'categories.title': 'Vikundi',
  'categories.newCategory': 'Kundi mpya',
  'categories.custom': 'Ya kipato',
  'categories.builtIn': 'Ya msingi',
  'categories.renameTooltip': 'Badilisha jina',
  'categories.deleteTooltip': 'Futa',

  // Global quick add.
  'quickadd.title': 'Ongeza haraka',
  'quickadd.close': 'Funga',
  'quickadd.expense': 'Gharama',
  'quickadd.income': 'Pato',
  'quickadd.amount': 'Kiasi',
  'quickadd.note': 'Maelezo (hiari)',
  'quickadd.noteHint': 'Ili nini hii ilifanywa?',
  'quickadd.category': 'Kundi',
  'quickadd.adding': 'Ongeza…',
  'quickadd.addTransaction': 'Ongeza mishapoko',
  'quickadd.privacy':
      'Imehifadhiwa kwenye simu hii. Maagizo yaliyojifunza na mishapoko '
          'iliyozuilika habadilishwi.',
  'quickadd.amountError': 'Weka kiasi zaidi ya sifuri.',
  'quickadd.duplicate': 'Hii ingiazima tayari ipo.',
  'quickadd.added': 'Meiongezwa {amount} kwenye {category}',

  // Tag picker sheet.
  'tagpicker.title': 'Alama',
  'tagpicker.done': 'Sasa',
  'tagpicker.newHint': 'Jina mpya la alama (bila #)',
  'tagpicker.create': 'Anza',
  'tagpicker.empty': 'Bado hakuna alama. Unza moja juu kuanzia.',
  'tagpicker.updateError': 'Haiweza kusasisha alama: {error}',
  'tagpicker.createError': 'Haiweza kunda alama: {error}',

  // Welcome theme selector.
  'welcome.theme.auto': 'Otomatiki',
  'welcome.theme.light': 'Nuru',
  'welcome.theme.dark': 'Giza',
};
