/// English UI strings, keyed by `area.name`. This is the source of truth;
/// every key should also exist in [swahiliStrings] (a missing key shows the
/// raw key, so `test/string_parity_test.dart` checks they match).
const englishStrings = <String, String>{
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
  'home.sinceMonthStart': '{change} this month',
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
  'home.billsTitle': 'Bills due soon',
  'home.billToday': 'Due today',
  'home.billTomorrow': 'Due tomorrow',
  'home.billInDays': 'Due in {n} days',
  'home.billOverdue': 'Was due {n} days ago',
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
  'settings.colourBlind': 'Colour-blind safe colours',
  'settings.colourBlindHint':
      'Show gains in blue and losses in orange instead of green and red.',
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
      'AI insights first compute everything on this device. If you ask for AI wording or an AI summary, this app sends your AI proxy, which passes it to your AI provider, the totals and each transaction\'s date, type, amount, fee, payee, category and bucket for the current month or the period you choose. A period summary also includes the previous period\'s totals.\n\nIt does not send transaction codes, balances, raw SMS text or your notes. The proxy is authenticated with the x-ai-key secret saved on this device.\n\nYou can turn AI off at any time; local insights keep working with no network at all.',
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
      'Everything here is computed on this device. When you ask for AI wording or a summary, that month\'s or period\'s totals and transactions (date, type, amount, fee, payee, category and bucket) go to your AI proxy and provider, only after you preview and approve the exact request.',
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
  'nse.notSetUp':
      'Live prices are not set up. Add your own quotes URL below to use them.',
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
  'goals.title': 'Savings goals',
  'goals.add': 'Add goal',
  'goals.edit': 'Edit goal',
  'goals.name': 'Goal name',
  'goals.target': 'Target (KSh)',
  'goals.amount': 'Amount (KSh)',
  'goals.noDeadline': 'No deadline',
  'goals.setDeadline': 'Set deadline',
  'goals.clearDeadline': 'Clear deadline',
  'goals.cancel': 'Cancel',
  'goals.save': 'Save',
  'goals.delete': 'Delete',
  'goals.deleteTitle': 'Delete goal?',
  'goals.deleteBody': '“{name}” and its saved progress will be removed.',
  'goals.invalid': 'Enter a name and a target above zero.',
  'goals.duplicate': 'You already have a goal with that name.',
  'goals.addMoney': 'Add money',
  'goals.withdrawMoney': 'Withdraw',
  'goals.reached': 'Goal reached 🎉',
  'goals.daysLeft': '{n} days left',
  'goals.pastDeadline': 'Deadline passed {n} days ago',
  'goals.perMonth': 'Save {amount} a month to get there',
  'goals.loadError': 'Could not load your goals. Your data is safe.',
  'goals.emptyTitle': 'No savings goals yet',
  'goals.emptyBody': 'Set a target, like an emergency fund, and track it here.',
  'more.goalsTitle': 'Savings goals',
  'more.goalsSubtitle': 'Targets, progress and deadlines',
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
  'privacy.title': 'Privacy: what leaves your phone',
  'privacy.intro': 'Pesa Planner works offline. This page lists exactly what '
      'stays on your phone and what is sent anywhere, and only when you turn '
      'a feature on.',
  'privacy.stayTitle': 'Stays on this phone',
  'privacy.stayBody': 'Your transactions, balances, budgets, savings goals, '
      'tags, rules, assets and settings are stored in a database on this '
      'device. The app has no account and no server of its own.',
  'privacy.neverTitle': 'Never sent anywhere',
  'privacy.neverBody': 'Your SMS text, phone numbers, M-Pesa codes and '
      'balances. Your PIN is stored only as a salted hash.',
  'privacy.backupTitle': 'Cloud backup is off',
  'privacy.backupBody': 'Android cloud backup and phone-to-phone transfer are '
      'disabled for this app, so your data is not copied to a Google account '
      'automatically. Backups you make yourself can be protected with a '
      'passphrase.',
  'privacy.optionalTitle': 'Only if you set it up',
  'privacy.catTitle': 'AI categorisation',
  'privacy.catBody': 'Sends payee names only (no amounts, no phone numbers) to '
      'the proxy address you chose, to suggest a category.',
  'privacy.insightsTitle': 'AI wording for insights',
  'privacy.insightsBody':
      'After you opt in and review a preview, sends this month\'s or a chosen period\'s totals and transactions (date, type, amount, fee, payee, category) to your proxy, which passes them to your AI provider. Nothing goes until you tap Send.',
  'privacy.nseTitle': 'NSE market data',
  'privacy.nseBody': 'Fetches share prices from the feed address below. The '
      'request contains no personal data, only your network address and the '
      'optional proxy key.',
  'privacy.notSetUp': 'Not set up',
  'privacy.on': 'On',
  'privacy.off': 'Off, nothing is sent',
  'privacy.sendsTo': 'Sends to {url}',
  'privacy.insecure': '{url} is a remote address on plain http. Use https.',
  'more.privacyTitle': 'Privacy',
  'more.privacySubtitle': 'What stays on your phone and what is sent',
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
  'sms.reportTooltip': 'Report this message',
  'sms.reportTitle': 'Report unrecognised message',
  'sms.reportBody': 'Names, phone numbers and account numbers are masked '
      'automatically. Check the text below and make sure nothing private '
      'remains before you share it.',
  'sms.reportShare': 'Share',
  'sms.reportCancel': 'Cancel',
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
  'search.amount': 'Amount',
  'search.min': 'Minimum (KSh)',
  'search.max': 'Maximum (KSh)',
  'search.dates': 'Dates',
  'search.category': 'Category',
  'search.apply': 'Apply',
  'search.cancel': 'Cancel',
  'search.noMatches': 'No transactions match these filters.',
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
  'analysis.tabCharts': 'Charts',
  'analysis.tabInsights': 'Insights',
  'chart.netSavings': 'Net savings',
  'chart.priceSubtitle':
      'Daily price, recorded each time you refresh the market feed',
  'chart.priceEmpty':
      'No price history yet. It builds up each time you refresh the NSE market feed.',
  'chart.priceOneDay':
      'Only one day recorded so far. Refresh again on another day to see a trend.',
  'chart.candle': 'Monthly balance range',
  'chart.candleSubtitle':
      'M-Pesa wallet: open, high, low and close. Hollow rose, filled fell.',
  'chart.candleEmpty': 'No balances recorded yet.',
  'chart.open': 'Open',
  'chart.close': 'Close',
  'chart.high': 'High',
  'chart.low': 'Low',
  'chart.waterfall': 'Cash flow',
  'chart.waterfallSubtitle': 'Income, less spending and fees, leaves savings',
  'chart.savings': 'Savings',
  'chart.shortfall': 'Shortfall',
  'chart.heatmap': 'Daily spending',
  'chart.heatmapHint': 'Darker days had more spending. Tap a day.',
  'chart.heatmapDay': '{date}: {amount}',
  'chart.heatmapTotal': 'Month total: {amount}',
  'chart.budgetPace': 'Budget progress',
  'chart.budgetPaceSubtitle': 'This month. The tick marks where today is.',
  'chart.budgetEmpty': 'Set a category budget to track progress here.',
  'chart.budgetOver': 'Over by {amount}',
  'chart.budgetLeft': '{amount} left',
  'chart.loadError': 'Could not load charts.',
  'chart.priceTitle': 'NSE share price',
  'range.week': '1W',
  'range.threeMonths': '3M',
  'range.year': '1Y',
  'range.month': '1M',
  'range.all': 'All',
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
  // AI Insights restyle.
  'aiInsights.on': 'On',
  'aiInsights.off': 'Off',
  'aiInsights.nothingSent': 'Nothing was sent. Your data stays on this device.',
  'aiInsights.sentTitle': 'Sent with this request',
  'periodSummary.title':
      'Summary for a period',
  'periodSummary.empty':
      'No transactions in this period. Use the arrows to look at an earlier one.',
  'periodSummary.totals':
      'Income {income}, spent {spent}, fees {fees} across {count} transactions.',
  'periodSummary.saved':
      'You kept {amount} after spending and fees.',
  'periodSummary.short':
      'Spending and fees exceeded income by {amount}.',
  'periodSummary.topCategory':
      'Biggest category: {category}, {amount} ({share}% of spending).',
  'periodSummary.topPayee':
      'Most spent with {payee}: {amount}.',
  'periodSummary.versus':
      'Spending {change} against the previous period ({amount}).',
  'periodSummary.ask':
      'Get AI summary',
  'periodSummary.aiLabel':
      'AI-generated summary, not financial advice',
  'periodSummary.period':
      'Period',
  'periodSummary.sent1':
      'Totals, top categories and top payees for this period, plus the previous period\'s totals.',
  'periodSummary.never2':
      'Individual transactions from outside this period.',
  'aiInsights.sentBody':
      'Totals and transactions (date, type, amount, fee, payee, category, bucket) for this month or the period you choose, at most 80 of the largest. A period summary adds the previous period\'s totals.',
  'aiInsights.neverTitle': 'Never sent',
  'aiInsights.neverBody':
      'Transaction codes, balances, raw SMS text, your notes, or individual transactions from other periods.',
  'aiInsights.previewFirst':
      'You always see the exact request first and must tap Send to AI. Turn this off any time.',
  'aiInsights.aiErrorNext':
      'Your local insights are unchanged. Check you are online and the proxy URL and secret in settings below, then tap Retry.',
  'aiInsights.card.aiWording': 'AI-generated wording',
  'aiInsights.card.local': 'Local insight · on device',
  'aiInsights.card.dismiss': 'Dismiss insight',
  'aiInsights.card.helpful': 'Helpful',
  'aiInsights.card.notHelpful': 'Not helpful',
  'aiInsights.card.rate': 'Was this useful?',
  'aiInsights.card.aiCanBeWrong': 'AI answers can be wrong.',
  'aiInsights.card.tuneLocal': 'Local rules can be tuned in Settings.',
  'aiInsights.card.notAdvice': 'AI-generated · not financial advice',
  'aiInsights.card.aiPill': 'AI',
  'aiInsights.sev.danger': 'Action needed',
  'aiInsights.sev.warning': 'Watch',
  'aiInsights.sev.success': 'On track',
  'aiInsights.sev.summary': 'Monthly summary',
  'aiInsights.sev.overspending': 'Budget alert',
  'aiInsights.sev.forecast': 'Forecast',
  'aiInsights.sev.unusual': 'Unusual payment',
  'aiInsights.sev.subscription': 'Subscription',
  'aiInsights.sev.feeTip': 'Fee tip',
  'aiInsights.preview.title': 'What is sent to AI',
  'aiInsights.preview.subtitle':
      'Review the exact request before anything leaves this device',
  'aiInsights.preview.intro':
      'This is the exact JSON body sent when you ask for AI wording. Nothing is sent until you tap Send to AI.',
  'aiInsights.preview.sent1':
      'Current month totals: income, spending, fees and the number of transactions.',
  'aiInsights.preview.sent2':
      'Each transaction listed: date, type, amount, fee, payee, category and bucket. At most 80, the largest.',
  'aiInsights.preview.never1':
      'Transaction codes, balances, raw SMS text and your notes.',
  'aiInsights.preview.never2': 'Any month other than the current one.',
  'aiInsights.preview.endpoint': 'Endpoint',
  'aiInsights.preview.month': 'Month',
  'aiInsights.preview.transactions': 'Transactions',
  'aiInsights.preview.totals': 'Totals',
  'aiInsights.preview.totalsValue':
      'Income {income} · spent {spent} · fees {fees}',
  'aiInsights.preview.body': 'Request body',
  'aiInsights.preview.header':
      'The x-ai-key header is sent with the secret saved on this device; its value is not shown here. No transaction codes, balances, raw SMS text or user notes are included.',
  'aiInsights.preview.advice': 'AI-generated wording is not financial advice.',
  'aiInsights.preview.done': 'Done',
  'aiInsights.preview.send': 'Send to AI',

  // Navigation, checklist, tips and Help.
  'more.sec.money': 'Money',
  'more.sec.moneyDesc': 'Assets, goals, categories and tags',
  'more.sec.insights': 'Insights & analysis',
  'more.sec.insightsDesc': 'Reports, AI categorising and markets',
  'more.sec.data': 'Data & backup',
  'more.sec.dataDesc': 'Messages, backups and alerts',
  'more.sec.privacy': 'Privacy & security',
  'more.sec.privacyDesc': 'App lock and what stays on your phone',
  'more.sec.help': 'Help & about',
  'more.sec.helpDesc': 'Guides, FAQ and sharing',
  'more.backupTitle': 'Backup & restore',
  'more.backupSubtitle': 'Export, encrypted backups and restore',
  'more.lockTitle': 'App lock & security',
  'more.lockSubtitle': 'PIN, biometrics and hidden previews',
  'more.helpTitle': 'Help & FAQ',
  'more.helpSubtitle': 'Getting started, SMS steps and privacy',
  'checklist.title': 'Get set up',
  'checklist.progress': '{done} of {total} done',
  'checklist.dismiss': 'Dismiss checklist',
  'checklist.allDone': 'All set. You can dismiss this checklist.',
  'checklist.optional': 'Optional',
  'checklist.completed': 'Completed',
  'checklist.dataTitle': 'Add your M-Pesa data',
  'checklist.dataHint': 'Allow SMS access or import a statement',
  'checklist.budgetTitle': 'Set a budget',
  'checklist.budgetHint': 'Cap spending in a category',
  'checklist.themeTitle': 'Pick a theme',
  'checklist.themeHint': 'Choose colours and light or dark',
  'checklist.lockTitle': 'Turn on app lock',
  'checklist.lockHint': 'Protect your data with a PIN or fingerprint',
  'tip.gotIt': 'Got it',
  'tip.transactions':
      'Tip: use the checklist icon at the top to select several transactions, then categorise or tag them together.',
  'tip.budgets':
      'Tip: start with two or three categories you tend to overspend on, like Groceries or Transport.',
  'tip.homeEmpty':
      'Tip: no SMS access? Import a statement or add a transaction with the + button.',
  'tx.emptyManual': 'Add one manually',
  'help.title': 'Help',
  'help.startTitle': 'Getting started',
  'help.startBody':
      '1. Allow SMS access or import a statement.\n2. Set a monthly budget.\n3. Pick a theme and, if you like, turn on app lock.\nThe checklist on Home tracks these steps.',
  'help.restrictedTitle': 'SMS blocked on Android 13 and 14?',
  'help.restrictedBody':
      'Apps installed from an APK are blocked from SMS access until you allow it:\n1. Open Settings, then Apps, then Pesa Planner.\n2. Tap the three-dot menu at the top right.\n3. Choose Allow restricted settings and confirm.\n4. Go back to Permissions, tap SMS and choose Allow.\nIf the menu is missing, try to grant SMS once first so Android shows it. You can always import a statement instead.',
  'help.openSms': 'Open SMS permissions',
  'help.faqTitle': 'Frequently asked questions',
  'help.faq1q': 'Does the app need internet?',
  'help.faq1a':
      'No. Parsing, budgets and charts all run on your phone. Internet is only used for optional features such as NSE prices and AI categorising, which you control.',
  'help.faq2q': 'A transaction is in the wrong category. What now?',
  'help.faq2a':
      'Open the transaction and change its category. You can save a rule so the same payee is categorised correctly next time.',
  'help.faq3q': 'Can I use the app without SMS access?',
  'help.faq3a':
      'Yes. Import an M-Pesa statement from Home or Transactions, or add transactions by hand with the + button.',
  'help.faq4q': 'How do I move to a new phone?',
  'help.faq4a':
      'Create an encrypted backup in Settings, copy the file to the new phone and restore it there. Keep your passphrase safe; it cannot be recovered.',
  'help.faq5q': 'Why do budgets show over 100%?',
  'help.faq5a':
      'You have spent more than the limit in that category this month. Raise the limit or review the transactions behind it.',
  'help.privacyTitle': 'Your privacy',
  'help.privacyBody':
      'Your messages and transactions are stored only on this phone. Nothing is uploaded unless you turn on an optional feature, and the AI feature shows exactly what it would send before you agree. Pesa Planner is not affiliated with Safaricom.',
  'help.openPrivacy': 'Open privacy details',
  // Analysis screen.
  'analysis.title': 'Analysis',
  'analysis.loadError':
      'Could not load your analysis. Your data is safe on this device.',
  'analysis.empty': 'Not enough data yet',
  'analysis.emptyHint':
      'Import or add a few transactions and your month-by-month analysis will appear here.',
  'analysis.savingsRate': 'Savings rate',
  'analysis.savingsRateValue': '{pct}% of income kept',
  'analysis.savingsNoIncome': 'No income recorded this month',
  'analysis.savingsLast': 'Last month: {pct}%',
  'analysis.avgDaily': 'Average daily spend',
  'analysis.avgDailyNote': 'Over {n} days so far',
  'analysis.projected': 'Projected month-end spend',
  'analysis.projectedOver': 'About {amount} over your {budget} budget',
  'analysis.projectedUnder': 'About {amount} under your {budget} budget',
  'analysis.projectedNoBudget': 'Set a budget to compare this forecast.',
  'analysis.daysLeft': '{n} days left this month',
  'analysis.mom': 'This month vs last month',
  'analysis.momSubtitle': 'Spending and income by category',
  'analysis.spendByCategory': 'Spending',
  'analysis.incomeByCategory': 'Income',
  'analysis.total': 'Total',
  'analysis.colCategory': 'Category',
  'analysis.colThis': 'This month',
  'analysis.colLast': 'Last month',
  'analysis.colChange': 'Change',
  'analysis.up': 'Up {pct}%',
  'analysis.down': 'Down {pct}%',
  'analysis.upAmount': 'Up {amount}',
  'analysis.downAmount': 'Down {amount}',
  'analysis.flat': 'No change',
  'analysis.fresh': 'New this month',
  'analysis.moversTitle': 'Biggest movers',
  'analysis.moversEmpty': 'No big changes since last month.',
  'analysis.trendsTitle': 'Category trends',
  'analysis.trendsSubtitle': 'Top categories, last {n} months',
  'analysis.trendsEmpty': 'No spending to chart yet.',
  'analysis.trendTooltip': '{category}: {amount}',
  'analysis.feesTitle': 'M-Pesa fees',
  'analysis.feesPaid': 'Fees paid this month',
  'analysis.feesPercent': '{pct}% of your spending',
  'analysis.hintNone': 'No fees this month.',
  'analysis.hintFuliza':
      'Fuliza charges made up a large share of your fees ({amount} on {count} borrowings). Topping up your wallet before paying avoids them.',
  'analysis.hintWithdrawals':
      'Cash withdrawals cost you {amount} across {count} withdrawals. Fewer, larger withdrawals or paying by till cut this.',
  'analysis.hintSmall':
      '{count} person-to-person sends cost {amount}. Combining small sends into fewer larger ones saves fees.',
  'analysis.hintGeneral':
      'Fees are spread across many transaction types. Paying by till or paybill is often cheaper than sending to a person.',
  // Assets gain/loss and allocation text alternative.
  'assets.gain': 'Gain',
  'assets.loss': 'Loss',
  'assets.allocationSummary': 'Asset allocation: {items}',
  'analysis.drillTooltip': 'See details for {category}',
  'analysis.matrixTitle': 'Categories by month',
  'analysis.matrixSubtitle': 'Tap a category for its history and transactions',
  'analysis.detailThisMonth': 'Spent this month',
  'analysis.detailVsLast': 'Compared with last month',
  'analysis.detailFees': 'Fees on these payments: {amount}',
  'analysis.detailTrend': 'Monthly spending',
  'analysis.detailMonthTooltip': '{month}: {amount}',
  'analysis.detailTransactions': 'Transactions',
  'analysis.detailNoTransactions':
      'No spending in this category in the last {n} months.',
  'analysis.detailTotal': '{amount} over {n} months',
  'health.title': 'Data health',
  'health.justNow': 'just now',
  'health.minAgo': '{n} min ago',
  'health.hrAgo': '{n} h ago',
  'health.dayAgo': '{n} d ago',
  'health.syncNone': 'SMS not synced yet',
  'health.sync': 'Synced {when}, {n} new',
  'health.review': '{n} to review',
  'health.backupNever': 'No backup yet',
  'health.backupOld': 'Backup {when}: refresh',
  'health.backupOk': 'Backup {when}',
  'health.lockOn': 'App lock on',
  'health.lockOff': 'App lock off',
  'tx.deleted': 'Transaction deleted',
  'tx.undo': 'Undo',
  'more.analysisSubtitle': 'Category breakdown, trends and comparisons',
};
