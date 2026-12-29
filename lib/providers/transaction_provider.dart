import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/transaction_model.dart';
import '../models/category_model.dart';
import '../models/wallet_model.dart';
import '../models/budget_model.dart';
import '../models/notification_rule_model.dart';
import '../models/subscription_model.dart';
import '../services/native_notification_service.dart';
import '../services/supabase_auth_service.dart';
import '../services/supabase_sync_service.dart';
import '../config/app_capabilities.dart';

bool get canUseNativePermission {
  if (kIsWeb) return false;
  try {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return Platform.isAndroid || Platform.isIOS;
  } catch (_) {
    return false;
  }
}

enum DashboardViewMode {
  complete,
  incomeExpense,
  expenseOnly;

  String get label {
    switch (this) {
      case DashboardViewMode.complete:
        return 'Complete View';
      case DashboardViewMode.incomeExpense:
        return 'Pemasukan dan Pengeluaran';
      case DashboardViewMode.expenseOnly:
        return 'Pengeluaran Saja';
    }
  }

  String get shortLabel {
    switch (this) {
      case DashboardViewMode.complete:
        return 'Complete';
      case DashboardViewMode.incomeExpense:
        return 'Masuk & Keluar';
      case DashboardViewMode.expenseOnly:
        return 'Pengeluaran';
    }
  }

  String get description {
    switch (this) {
      case DashboardViewMode.complete:
        return 'Tampilan default (saldo saat ini, pemasukan, dan pengeluaran)';
      case DashboardViewMode.incomeExpense:
        return 'Sembunyikan view saldo saat ini di kartu beranda';
      case DashboardViewMode.expenseOnly:
        return 'Fokus pada tampilan pengeluaran saja (tanpa saldo & pemasukan)';
    }
  }
}

enum DashboardBalanceMode {
  monthly,
  total;

  String get label {
    switch (this) {
      case DashboardBalanceMode.monthly:
        return 'Bulanan';
      case DashboardBalanceMode.total:
        return 'Total Saldo';
    }
  }
}

class TransactionProvider with ChangeNotifier {
  static const String _storageKey = 'money_tracker_pro_v2_1';

  List<TransactionModel> _transactions = [];
  List<SubscriptionModel> _subscriptions = [];
  List<WalletModel> _wallets = [
    WalletModel(
        id: 'w_bank',
        name: 'BCA Prioritas',
        type: 'Bank Account',
        balance: 100000.0),
    WalletModel(
        id: 'w_cash', name: 'Dompet Tunai', type: 'Cash', balance: 32400.0),
    WalletModel(id: 'w_ewallet', name: 'GoPay', type: 'E-Wallet', balance: 0.0),
  ];
  List<CategoryModel> _categories = [
    ...CategoryModel.defaultExpenseCategories,
    ...CategoryModel.defaultIncomeCategories,
  ];
  BudgetModel _budget = BudgetModel();
  String _currency = 'IDR';
  String _userName = 'Ian Firdaus';
  String _userPhone = '';
  String _userGender = 'Pria';
  bool _isOnboardingCompleted = false;
  bool _isGuestMode = false;
  String _selectedPeriod = 'this_month';
  DateTime _selectedDashboardMonth =
      DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _isBalanceVisible = true;
  DashboardViewMode _dashboardViewMode = DashboardViewMode.complete;
  DashboardBalanceMode _dashboardBalanceMode = DashboardBalanceMode.monthly;
  ThemeMode _themeMode = ThemeMode.system;
  bool _hasNotificationPermission = false;
  bool _isDailyReminderEnabled = false;
  String _dailyReminderTime = '18:00';
  List<String> _dailyReminderTimes = ['18:00', '21:00'];
  bool _isNotificationReaderEnabled = true;
  List<NotificationRule> _notificationRules = NotificationRule.defaultRules;
  List<PendingNotification> _pendingNotifications = [];
  List<ActivityNotification> _activityNotifications = [];
  bool _syncWalletToTransactions = true;
  Set<String> _manualWalletIds = {};
  int _idSequence = 0;

  String _nextId(String prefix) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_idSequence++}';
  bool _isSyncingWithCloud = false;
  DateTime? _lastCloudSyncTime;
  bool _hasPendingCloudClear = false;
  String? _pendingCloudClearUserId;
  bool _isClearingTransactions = false;
  bool _isLoading = true;
  TransactionType _analyticsTab = TransactionType.expense;
  Timer? _reminderTimer;
  String? _lastReminderDateStr;

  List<TransactionModel> get transactions => _transactions;
  List<WalletModel> get wallets => _wallets;
  List<CategoryModel> get categories => _categories;
  List<SubscriptionModel> get subscriptions => List.unmodifiable(_subscriptions);

  double get totalMonthlySubscriptions {
    return _subscriptions.fold(0.0, (sum, s) {
      switch (s.cycle) {
        case SubscriptionCycle.monthly:
          return sum + s.amount;
        case SubscriptionCycle.yearly:
          return sum + (s.amount / 12);
        case SubscriptionCycle.weekly:
          return sum + (s.amount * 4.33);
      }
    });
  }

  double get totalPaidSubscriptionsThisMonth {
    final now = DateTime.now();
    return _subscriptions
        .where((s) => s.isPaidInMonth(now))
        .fold(0.0, (sum, s) {
      switch (s.cycle) {
        case SubscriptionCycle.monthly:
          return sum + s.amount;
        case SubscriptionCycle.yearly:
          return sum + (s.amount / 12);
        case SubscriptionCycle.weekly:
          return sum + (s.amount * 4.33);
      }
    });
  }

  double get totalUnpaidSubscriptionsThisMonth {
    final diff = totalMonthlySubscriptions - totalPaidSubscriptionsThisMonth;
    return diff < 0 ? 0.0 : diff;
  }

  int get unpaidSubscriptionsCount {
    final now = DateTime.now();
    return _subscriptions.where((s) => !s.isPaidInMonth(now)).length;
  }
  List<CategoryModel> getCategories(TransactionType type) =>
      _categories.where((c) => c.type == type).toList();
  CategoryModel? getCategoryByName(String name) {
    return _categories.cast<CategoryModel?>().firstWhere(
          (c) => c?.name == name,
          orElse: () => null,
        );
  }

  BudgetModel get budget => _budget;
  String get currency => _currency;
  String get userName => _userName;
  String get userPhone => _userPhone;
  String get userGender => _userGender;
  bool get isOnboardingCompleted => _isOnboardingCompleted;
  bool get isGuestMode => _isGuestMode;
  String get selectedPeriod => _selectedPeriod;
  DateTime get selectedDashboardMonth => _selectedDashboardMonth;
  bool get isBalanceVisible => _isBalanceVisible;
  DashboardViewMode get dashboardViewMode => _dashboardViewMode;
  DashboardBalanceMode get dashboardBalanceMode => _dashboardBalanceMode;
  bool get hideBalanceSection =>
      _dashboardViewMode != DashboardViewMode.complete;
  bool get showBalanceSection =>
      _dashboardViewMode == DashboardViewMode.complete;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode {
    if (_themeMode == ThemeMode.system) {
      return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
    }
    return _themeMode == ThemeMode.dark;
  }
  bool get hasNotificationPermission => _hasNotificationPermission;
  bool get isDailyReminderEnabled => _isDailyReminderEnabled;
  String get dailyReminderTime => _dailyReminderTime;
  List<String> get dailyReminderTimes => List.unmodifiable(_dailyReminderTimes);
  bool get hasTransactionToday {
    final now = DateTime.now();
    return _transactions.any((tx) {
      if (tx.title.startsWith('Saldo Awal - ') ||
          tx.title.startsWith('Penyesuaian Saldo - ')) {
        return false;
      }
      final local = tx.timestamp.toLocal();
      return local.year == now.year &&
          local.month == now.month &&
          local.day == now.day;
    });
  }

  int get recordingStreak => recordingStreakDetails().current;

  ({
    int current,
    int best,
    DateTime? startedOn,
    Set<DateTime> recordedDays,
  }) recordingStreakDetails({DateTime? now}) {
    // Use UTC date keys for local calendar dates, so daylight saving changes
    // do not affect the distance between two calendar days.
    final localNow = (now ?? DateTime.now()).toLocal();
    final today = DateTime.utc(localNow.year, localNow.month, localNow.day);
    const day = Duration(days: 1);
    final recordedDays = <DateTime>{};
    for (final transaction in _transactions) {
      final local = transaction.timestamp.toLocal();
      final date = DateTime.utc(local.year, local.month, local.day);
      if (!date.isAfter(today)) recordedDays.add(date);
    }

    final dates = recordedDays.toList()..sort();
    var best = 0;
    var run = 0;
    DateTime? previous;
    DateTime? runStart;
    for (final date in dates) {
      if (previous == date.subtract(day)) {
        run++;
      } else {
        run = 1;
        runStart = date;
      }
      best = math.max(best, run);
      previous = date;
    }

    final isActive = previous == today || previous == today.subtract(day);
    return (
      current: isActive ? run : 0,
      best: best,
      startedOn: isActive ? runStart : null,
      recordedDays: recordedDays,
    );
  }

  bool get shouldShowDailyReminder =>
      _isDailyReminderEnabled && !hasTransactionToday;
  bool get isNotificationReaderEnabled => _isNotificationReaderEnabled;
  bool get syncWalletToTransactions => _syncWalletToTransactions;
  bool get isSyncingWithCloud => _isSyncingWithCloud;
  DateTime? get lastCloudSyncTime => _lastCloudSyncTime;
  bool get hasPendingCloudClear => _hasPendingCloudClear;
  String? get pendingCloudClearUserId => _pendingCloudClearUserId;
  bool get isClearingTransactions => _isClearingTransactions;

  Future<void> markCloudClearCompleted() async {
    if (!_hasPendingCloudClear && _pendingCloudClearUserId == null) return;
    _hasPendingCloudClear = false;
    _pendingCloudClearUserId = null;
    await saveData();
  }
  List<NotificationRule> get notificationRules => _notificationRules;
  List<PendingNotification> get pendingNotifications => _pendingNotifications
      .where((n) => n.status == PendingNotificationStatus.pending)
      .toList();
  List<PendingNotification> get allNotifications => _pendingNotifications;
  int get pendingNotificationsCount => pendingNotifications.length;
  List<ActivityNotification> get activityNotifications =>
      _activityNotifications;

  void addActivityNotification({
    required String title,
    required String message,
    TransactionType? type,
    double? amount,
    DateTime? timestamp,
  }) {
    final item = ActivityNotification(
      id: 'act_${DateTime.now().millisecondsSinceEpoch}_${_activityNotifications.length}',
      title: title,
      message: message,
      timestamp: timestamp ?? DateTime.now(),
      type: type,
      amount: amount,
    );
    _activityNotifications.insert(0, item);
    if (_activityNotifications.length > 100) {
      _activityNotifications.removeRange(100, _activityNotifications.length);
    }
    notifyListeners();
  }

  Future<void> clearActivityNotifications() async {
    _activityNotifications.clear();
    notifyListeners();
    await saveData();
  }

  bool get isLoading => _isLoading;
  TransactionType get analyticsTab => _analyticsTab;

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    notifyListeners();
    saveData();
    applySystemOverlayStyle();
  }

  void applySystemOverlayStyle() {
    final bool isDark;
    if (_themeMode == ThemeMode.dark) {
      isDark = true;
    } else if (_themeMode == ThemeMode.light) {
      isDark = false;
    } else {
      isDark = WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
    }

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor:
          isDark ? const Color(0xFF1C2229) : const Color(0xFFF4F5F7),
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    );
    SystemChrome.setSystemUIOverlayStyle(overlayStyle);
  }

  void toggleThemeMode() {
    setThemeMode(isDarkMode ? ThemeMode.light : ThemeMode.dark);
  }

  void setUserName(String name) {
    _userName = name.trim().isEmpty ? 'Ian Firdaus' : name.trim();
    notifyListeners();
    saveData();
  }

  void setAnalyticsTab(TransactionType tab) {
    _analyticsTab = tab;
    notifyListeners();
  }

  Map<String, double> getCategoryBreakdown({DateTime? month}) {
    final map = <String, double>{};
    final filtered = _transactions.where((t) {
      if (t.type != _analyticsTab) return false;
      if (month != null) {
        final local = t.timestamp.toLocal();
        return local.year == month.year && local.month == month.month;
      }
      return true;
    });
    for (final tx in filtered) {
      map[tx.categoryName] = (map[tx.categoryName] ?? 0.0) + tx.amount;
    }
    return map;
  }

  // 4.1 Dashboard Metrics
  double get totalBalance {
    return _wallets.fold(0.0, (sum, w) => sum + w.balance);
  }

  double get totalIncome {
    return _transactions
        .where((t) => t.type == TransactionType.income)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double get totalExpense {
    return _transactions
        .where((t) => t.type == TransactionType.expense)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  void setSelectedDashboardMonth(DateTime month) {
    _selectedDashboardMonth = DateTime(month.year, month.month, 1);
    // Saat filter bulan dipilih, otomatis aktifkan mode bulanan
    _dashboardBalanceMode = DashboardBalanceMode.monthly;
    notifyListeners();
  }

  void setDashboardBalanceMode(DashboardBalanceMode mode) {
    if (_dashboardBalanceMode != mode) {
      _dashboardBalanceMode = mode;
      notifyListeners();
    }
  }

  void toggleDashboardBalanceMode() {
    _dashboardBalanceMode = _dashboardBalanceMode == DashboardBalanceMode.monthly
        ? DashboardBalanceMode.total
        : DashboardBalanceMode.monthly;
    notifyListeners();
  }

  double get dashboardMonthNetBalance =>
      dashboardMonthIncome - dashboardMonthExpense;

  double get bankWalletsTotalBalance {
    return _wallets
        .where((w) {
          final t = w.type.toLowerCase();
          return t == 'bank account' || t == 'savings' || t == 'bank';
        })
        .fold(0.0, (sum, w) => sum + w.balance);
  }

  double get cashAndDigitalWalletsTotalBalance {
    return _wallets
        .where((w) {
          final t = w.type.toLowerCase();
          return t != 'bank account' && t != 'savings' && t != 'bank';
        })
        .fold(0.0, (sum, w) => sum + w.balance);
  }

  double get heroCardDisplayBalance {
    if (_dashboardViewMode == DashboardViewMode.expenseOnly) {
      return _dashboardBalanceMode == DashboardBalanceMode.total
          ? totalExpense
          : dashboardMonthExpense;
    }
    return _dashboardBalanceMode == DashboardBalanceMode.total
        ? totalBalance
        : dashboardMonthNetBalance;
  }

  double get dashboardMonthIncome {
    return _transactions
        .where((t) =>
            t.type == TransactionType.income &&
            t.timestamp.year == _selectedDashboardMonth.year &&
            t.timestamp.month == _selectedDashboardMonth.month)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double get dashboardMonthExpense {
    return _transactions
        .where((t) =>
            t.type == TransactionType.expense &&
            t.timestamp.year == _selectedDashboardMonth.year &&
            t.timestamp.month == _selectedDashboardMonth.month)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  DateTimeRange getBudgetCycleForDate({DateTime? referenceDate, int? resetDay}) {
    final now = referenceDate ?? DateTime.now();
    final day = (resetDay ?? _budget.monthlyResetDay).clamp(1, 31);

    int daysInMonth(int year, int month) =>
        DateTime(year, month + 1, 0).day;

    DateTime startDate;
    DateTime endDate;

    if (day == 1) {
      final lastDay = daysInMonth(now.year, now.month);
      startDate = DateTime(now.year, now.month, 1, 0, 0, 0);
      endDate = DateTime(now.year, now.month, lastDay, 23, 59, 59, 999);
    } else {
      if (now.day >= day) {
        final startYear = now.year;
        final startMonth = now.month;
        final startDay = math.min(day, daysInMonth(startYear, startMonth));
        startDate = DateTime(startYear, startMonth, startDay, 0, 0, 0);

        final nextYear = startMonth == 12 ? startYear + 1 : startYear;
        final nextMonth = startMonth == 12 ? 1 : startMonth + 1;
        final nextCycleDay = math.min(day, daysInMonth(nextYear, nextMonth));
        endDate = DateTime(nextYear, nextMonth, nextCycleDay, 0, 0, 0)
            .subtract(const Duration(milliseconds: 1));
      } else {
        final prevYear = now.month == 1 ? now.year - 1 : now.year;
        final prevMonth = now.month == 1 ? 12 : now.month - 1;
        final startDay = math.min(day, daysInMonth(prevYear, prevMonth));
        startDate = DateTime(prevYear, prevMonth, startDay, 0, 0, 0);

        final endCycleDay = math.min(day, daysInMonth(now.year, now.month));
        endDate = DateTime(now.year, now.month, endCycleDay, 0, 0, 0)
            .subtract(const Duration(milliseconds: 1));
      }
    }

    return DateTimeRange(start: startDate, end: endDate);
  }

  DateTimeRange get currentBudgetCycle => getBudgetCycleForDate();

  String get currentBudgetCycleLabel {
    final cycle = currentBudgetCycle;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Ags', 'Sep', 'Okt', 'Nov', 'Des'
    ];
    final s = cycle.start;
    final e = cycle.end;
    if (s.year == e.year) {
      if (s.month == e.month) {
        return '${s.day} - ${e.day} ${months[s.month - 1]} ${s.year}';
      }
      return '${s.day} ${months[s.month - 1]} - ${e.day} ${months[e.month - 1]} ${s.year}';
    }
    return '${s.day} ${months[s.month - 1]} ${s.year} - ${e.day} ${months[e.month - 1]} ${e.year}';
  }

  int get currentBudgetDaysRemaining {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cycleEndDay = DateTime(
      currentBudgetCycle.end.year,
      currentBudgetCycle.end.month,
      currentBudgetCycle.end.day,
    );
    final diff = cycleEndDay.difference(today).inDays;
    return math.max(0, diff + 1);
  }

  double get currentCycleExpense {
    final cycle = currentBudgetCycle;
    return _transactions
        .where((t) =>
            t.type == TransactionType.expense &&
            !t.timestamp.isBefore(cycle.start) &&
            !t.timestamp.isAfter(cycle.end))
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double getCategoryCycleExpense(String categoryName) {
    final cycle = currentBudgetCycle;
    final normTarget = CategoryModel.normalizeCategoryName(categoryName);
    return _transactions
        .where((t) =>
            t.type == TransactionType.expense &&
            CategoryModel.normalizeCategoryName(t.categoryName) == normTarget &&
            !t.timestamp.isBefore(cycle.start) &&
            !t.timestamp.isAfter(cycle.end))
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  /// Total nominal batas anggaran dari seluruh kategori yang aktif
  double get totalCategoryBudget =>
      _budget.categoryBudgets.values.fold(0.0, (sum, limit) => sum + limit);

  /// Jumlah kategori yang memiliki batas anggaran aktif
  int get activeCategoryBudgetCount => _budget.categoryBudgets.length;

  /// Total pengeluaran siklus aktif khusus untuk kategori-kategori yang dibudgetkan
  double get totalBudgetedExpense {
    if (_budget.categoryBudgets.isEmpty) return 0.0;
    return _budget.categoryBudgets.keys.fold(0.0, (sum, cat) {
      return sum + getCategoryCycleExpense(cat);
    });
  }

  /// Batas anggaran bulanan efektif: total akumulasi kategori (jika ada), atau fallback ke overall limit
  double get effectiveMonthlyBudget =>
      totalCategoryBudget > 0 ? totalCategoryBudget : _budget.overallMonthlyLimit;

  double get remainingBudget {
    if (totalCategoryBudget > 0) {
      final rem = totalCategoryBudget - totalBudgetedExpense;
      return rem > 0 ? rem : 0.0;
    }
    final rem = _budget.overallMonthlyLimit - currentCycleExpense;
    return rem > 0 ? rem : 0.0;
  }

  double get budgetUsagePercentage {
    if (totalCategoryBudget > 0) {
      final pct = (totalBudgetedExpense / totalCategoryBudget) * 100;
      return pct > 100 ? 100 : pct;
    }
    if (_budget.overallMonthlyLimit <= 0) return 0.0;
    final pct = (currentCycleExpense / _budget.overallMonthlyLimit) * 100;
    return pct > 100 ? 100 : pct;
  }

  TransactionProvider() {
    loadData();
  }

  Future<void> loadData() async {
    _isLoading = true;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> data = jsonDecode(raw);
        _currency = data['currency'] as String? ?? 'IDR';
        _userName = data['userName'] as String? ?? 'Ian Firdaus';
        _userPhone = data['userPhone'] as String? ?? '';
        _userGender = data['userGender'] as String? ?? 'Pria';
        _isOnboardingCompleted = data['isOnboardingCompleted'] as bool? ??
            (data['userName'] != null &&
                (data['userName'] as String).trim().isNotEmpty);
        _isGuestMode = data['isGuestMode'] as bool? ?? false;
        if (data['themeMode'] != null) {
          final m = data['themeMode'].toString();
          if (m == 'system') {
            _themeMode = ThemeMode.system;
          } else if (m == 'light') {
            _themeMode = ThemeMode.light;
          } else {
            _themeMode = ThemeMode.dark;
          }
        }
        _hasNotificationPermission =
            data['hasNotificationPermission'] as bool? ?? false;
        _isDailyReminderEnabled =
            data['isDailyReminderEnabled'] as bool? ?? false;
        if (data['dailyReminderTimes'] != null) {
          _dailyReminderTimes = (data['dailyReminderTimes'] as List<dynamic>)
              .map((e) => e.toString())
              .toList();
        } else if (data['dailyReminderTime'] != null) {
          _dailyReminderTimes = [data['dailyReminderTime'] as String];
        } else {
          _dailyReminderTimes = ['18:00', '21:00'];
        }
        _dailyReminderTime = _dailyReminderTimes.isNotEmpty
            ? _dailyReminderTimes.first
            : '18:00';
        _isNotificationReaderEnabled =
            data['isNotificationReaderEnabled'] as bool? ?? true;
        if (data['notificationRules'] != null) {
          _notificationRules = (data['notificationRules'] as List<dynamic>)
              .map((r) => NotificationRule.fromJson(r as Map<String, dynamic>))
              .toList();
        } else {
          _notificationRules = NotificationRule.defaultRules;
        }
        if (data['pendingNotifications'] != null) {
          _pendingNotifications =
              (data['pendingNotifications'] as List<dynamic>)
                  .map((n) =>
                      PendingNotification.fromJson(n as Map<String, dynamic>))
                  .toList();
        } else {
          _pendingNotifications = [];
        }
        _syncWalletToTransactions =
            data['syncWalletToTransactions'] as bool? ?? true;
        _manualWalletIds = (data['manualWalletIds'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toSet() ??
            {};
        if (data['lastCloudSyncTime'] != null) {
          _lastCloudSyncTime =
              DateTime.tryParse(data['lastCloudSyncTime'] as String);
        }
        _hasPendingCloudClear = data['hasPendingCloudClear'] as bool? ?? false;
        _pendingCloudClearUserId = data['pendingCloudClearUserId'] as String?;
        if (data['dashboardViewMode'] != null) {
          final modeStr = data['dashboardViewMode'] as String;
          _dashboardViewMode = DashboardViewMode.values.firstWhere(
            (m) => m.name == modeStr,
            orElse: () => DashboardViewMode.complete,
          );
        } else {
          final hide = data['hideBalanceSection'] as bool? ??
              (data['showBalanceSection'] != null
                  ? !(data['showBalanceSection'] as bool)
                  : false);
          _dashboardViewMode = hide
              ? DashboardViewMode.incomeExpense
              : DashboardViewMode.complete;
        }
        _budget =
            BudgetModel.fromJson(data['budget'] as Map<String, dynamic>? ?? {});
        _categories = (data['categories'] as List<dynamic>?)
                ?.map((c) => CategoryModel.fromJson(c as Map<String, dynamic>))
                .toList() ??
            [
              ...CategoryModel.defaultExpenseCategories,
              ...CategoryModel.defaultIncomeCategories,
            ];
        _wallets = (data['wallets'] as List<dynamic>?)
                ?.map((w) => WalletModel.fromJson(w as Map<String, dynamic>))
                .toList() ??
            [];
        for (final w in _wallets) {
          if (w.type.isEmpty || w.type.toLowerCase() == 'dompet' || w.type.toLowerCase() == 'tunai') {
            w.type = 'Cash';
          }
        }
        _transactions = (data['transactions'] as List<dynamic>?)
                ?.map(
                    (t) => TransactionModel.fromJson(t as Map<String, dynamic>))
                .toList() ??
            [];
        _subscriptions = (data['subscriptions'] as List<dynamic>?)
                ?.map((s) =>
                    SubscriptionModel.fromJson(s as Map<String, dynamic>))
                .toList() ??
            [];

        // Self-heal: Pastikan seluruh kategori kustom yang pernah digunakan di transaksi tetap hadir
        final existingCatKeys = _categories
            .map((c) => '${c.name.toLowerCase()}_${c.type.name}')
            .toSet();
        final existingCatIds = _categories.map((c) => c.id).toSet();
        bool healedAnyCategory = false;
        for (final t in _transactions) {
          if (t.type != TransactionType.transfer &&
              t.categoryName.trim().isNotEmpty) {
            final key =
                '${t.categoryName.trim().toLowerCase()}_${t.type.name}';
            if (!existingCatKeys.contains(key) &&
                !existingCatIds.contains(t.categoryId)) {
              final recovered = CategoryModel(
                id: t.categoryId.isNotEmpty
                    ? t.categoryId
                    : 'cat_${DateTime.now().millisecondsSinceEpoch}_${_categories.length}',
                name: t.categoryName.trim(),
                type: t.type,
                emoji: CategoryModel.fallbackEmojiFor(t.categoryName.trim()),
                isDefault: false,
              );
              _categories.add(recovered);
              existingCatKeys.add(key);
              existingCatIds.add(recovered.id);
              healedAnyCategory = true;
            }
          }
        }
        if (healedAnyCategory) {
          saveData();
        }

        reconcileWalletBalances(force: _syncWalletToTransactions);
        if (data['activityNotifications'] != null) {
          _activityNotifications =
              (data['activityNotifications'] as List<dynamic>)
                  .map((a) =>
                      ActivityNotification.fromJson(a as Map<String, dynamic>))
                  .toList();
        } else {
          _activityNotifications = [];
          for (final t in _transactions.take(15)) {
            final typeText = t.type == TransactionType.expense
                ? 'Catat Pengeluaran Berhasil'
                : (t.type == TransactionType.income
                    ? 'Catat Pemasukan Berhasil'
                    : 'Transfer Berhasil');
            _activityNotifications.add(
              ActivityNotification(
                id: 'act_${t.id}',
                title: typeText,
                message:
                    '${t.title} senilai ${formatCurrency(t.amount)} dicatat ke ${t.categoryName}.',
                timestamp: t.timestamp,
                type: t.type,
                amount: t.amount,
              ),
            );
          }
        }
      } else {
        final isTest =
            !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
        if (isTest) {
          _seedDefaults();
          reconcileWalletBalances(force: _syncWalletToTransactions);
          _isOnboardingCompleted = true;
        } else {
          _seedEmpty();
          _isOnboardingCompleted = false;
          _userName = '';
          _userPhone = '';
          _userGender = 'Pria';
        }
        await saveData();
      }
    } catch (_) {
      final isTest =
          !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
      if (isTest) {
        _seedDefaults();
        _isOnboardingCompleted = true;
      } else {
        _seedEmpty();
        _isOnboardingCompleted = false;
      }
    }

    if (canUseNativePermission) {
      try {
        final status = await Permission.notification.status.timeout(
          const Duration(milliseconds: 250),
          onTimeout: () => PermissionStatus.denied,
        );
        _hasNotificationPermission = status.isGranted;
      } catch (_) {}
    }

    _isLoading = false;
    notifyListeners();

    if (canUseNativePermission) {
      try {
        await NativeNotificationService.instance.initialize();
        await _rescheduleDailyReminder();
        if (_isNotificationReaderEnabled &&
            AppCapabilities.notificationReaderEnabled) {
          _startNotificationListener();
        }
      } catch (_) {}
    }
    if (canUseNativePermission) {
      _startReminderPeriodicTimer();
    }
  }

  /// Pull-to-refresh: reloads data and pulls cloud snapshot if connected
  Future<void> refreshData() async {
    _isLoading = true;
    notifyListeners();

    try {
      if (SupabaseAuthService.isAuthenticated) {
        await SupabaseSyncService.pullCloudData(this);
      } else {
        await loadData();
      }
      // Brief smooth delay for natural skeleton perception
      await Future.delayed(const Duration(milliseconds: 300));
    } catch (e) {
      debugPrint('[TransactionProvider] Error saat refreshData: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _startReminderPeriodicTimer() {
    _reminderTimer?.cancel();
    // Native mobile uses OS zonedSchedule directly to avoid duplicate foreground notifications.
    if (canUseNativePermission) return;
    _reminderTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (!_isDailyReminderEnabled || hasTransactionToday) return;

      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month}-${now.day}';
      final currentFormatted =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

      if (_dailyReminderTimes.contains(currentFormatted)) {
        final reminderKey = '$todayStr-$currentFormatted';
        if (_lastReminderDateStr == reminderKey) return;
        _lastReminderDateStr = reminderKey;
        notifyListeners();
      }
    });
  }

  Future<void> _rescheduleDailyReminder() async {
    if (!canUseNativePermission) return;
    await NativeNotificationService.instance.replaceDailyReminders(
      times: _isDailyReminderEnabled ? List.of(_dailyReminderTimes) : const [],
      skipDay: hasTransactionToday ? DateTime.now() : null,
    );
  }

  void _startNotificationListener() {
    if (!canUseNativePermission || !AppCapabilities.notificationReaderEnabled) {
      return;
    }
    NativeNotificationService.instance.startListening(
      (
          {required String sourceApp,
          required String message,
          required String packageName}) {
        processIncomingNotification(
          sourceApp: sourceApp,
          message: message,
          packageName: packageName,
        );
      },
    );
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    if (canUseNativePermission) {
      NativeNotificationService.instance.stopListening();
    }
    super.dispose();
  }

  void _seedEmpty() {
    _categories = [
      ...CategoryModel.defaultExpenseCategories,
      ...CategoryModel.defaultIncomeCategories,
    ];
    _wallets = [
      WalletModel(
          id: 'w_default', name: 'Dompet Utama', type: 'Cash', balance: 0.0),
    ];
    _budget = BudgetModel(
      overallMonthlyLimit: 0.0,
      categoryBudgets: {},
    );
    _transactions = [];
    _subscriptions = [];
    _pendingNotifications = [];
  }

  void _seedDefaults() {
    _categories = [
      ...CategoryModel.defaultExpenseCategories,
      ...CategoryModel.defaultIncomeCategories,
    ];
    _wallets = [
      WalletModel(
        id: 'w_bank',
        name: 'BCA Utama',
        type: 'Bank Account',
        balance: 14500000.0,
      ),
      WalletModel(
        id: 'w_cash',
        name: 'Dompet Tunai',
        type: 'Cash',
        balance: 650000.0,
      ),
      WalletModel(
        id: 'w_ewallet',
        name: 'GoPay / OVO',
        type: 'E-Wallet',
        balance: 820000.0,
      ),
      WalletModel(
        id: 'w_mandiri',
        name: 'Bank Mandiri',
        type: 'Bank Account',
        balance: 6200000.0,
      ),
    ];
    _budget = BudgetModel(
      overallMonthlyLimit: 5000000.0,
      categoryBudgets: {
        'Makanan & Minuman': 1500000.0,
        'Transportasi': 800000.0,
        'Belanja': 1200000.0,
        'Tagihan & Utilitas': 750000.0,
        'Hiburan': 500000.0,
      },
    );
    final now = DateTime.now();
    _transactions = [
      TransactionModel(
        id: 'tx_demo_4',
        title: 'Makan Siang Steak & Pasta',
        amount: 135000.0,
        type: TransactionType.expense,
        categoryId: 'food',
        categoryName: 'Makanan & Minuman',
        walletId: 'w_bank',
        note: 'Tenderloin Steak + Iced Tea',
        timestamp: now.subtract(const Duration(hours: 2)),
      ),
      TransactionModel(
        id: 'tx_demo_1',
        title: 'Gaji Pokok Bulanan',
        amount: 14500000.0,
        type: TransactionType.income,
        categoryId: 'salary',
        categoryName: 'Gaji',
        walletId: 'w_bank',
        note: 'Payroll Direct Deposit',
        timestamp: now.subtract(const Duration(days: 6)),
      ),
      TransactionModel(
        id: 'tx_demo_2',
        title: 'Proyek Desain UI Mobile',
        amount: 3500000.0,
        type: TransactionType.income,
        categoryId: 'freelance',
        categoryName: 'Pekerjaan Lepas',
        walletId: 'w_mandiri',
        note: 'Pembayaran Termin 1',
        timestamp: now.subtract(const Duration(days: 4)),
      ),
      TransactionModel(
        id: 'tx_demo_3',
        title: 'Bagi Hasil Usaha',
        amount: 1250000.0,
        type: TransactionType.income,
        categoryId: 'business',
        categoryName: 'Bisnis & Usaha',
        walletId: 'w_bank',
        note: 'Profit Sharing Q3',
        timestamp: now.subtract(const Duration(days: 2)),
      ),
      TransactionModel(
        id: 'tx_demo_5',
        title: 'Kopi Susu Kenangan',
        amount: 28000.0,
        type: TransactionType.expense,
        categoryId: 'food',
        categoryName: 'Makanan & Minuman',
        walletId: 'w_cash',
        note: 'Large, Less Sugar',
        timestamp: now.subtract(const Duration(hours: 5)),
      ),
      TransactionModel(
        id: 'tx_demo_6',
        title: 'MRT Jakarta Bundaran HI',
        amount: 14000.0,
        type: TransactionType.expense,
        categoryId: 'transport',
        categoryName: 'Transportasi',
        walletId: 'w_ewallet',
        note: 'Tiket QR Stasiun MRT',
        timestamp: now.subtract(const Duration(days: 1, hours: 2)),
      ),
      TransactionModel(
        id: 'tx_demo_7',
        title: 'Belanja Mingguan Super Indo',
        amount: 345000.0,
        type: TransactionType.expense,
        categoryId: 'shopping',
        categoryName: 'Belanja',
        walletId: 'w_bank',
        note: 'Daging, Sayuran, dan Buah',
        timestamp: now.subtract(const Duration(days: 1, hours: 5)),
      ),
      TransactionModel(
        id: 'tx_demo_8',
        title: 'Tagihan Listrik PLN',
        amount: 285000.0,
        type: TransactionType.expense,
        categoryId: 'bills',
        categoryName: 'Tagihan & Utilitas',
        walletId: 'w_bank',
        note: 'Token Listrik 2200VA',
        timestamp: now.subtract(const Duration(days: 2)),
      ),
      TransactionModel(
        id: 'tx_demo_9',
        title: 'Bensin Shell V-Power',
        amount: 150000.0,
        type: TransactionType.expense,
        categoryId: 'transport',
        categoryName: 'Transportasi',
        walletId: 'w_cash',
        note: 'Full Tank Ron 95',
        timestamp: now.subtract(const Duration(days: 2, hours: 6)),
      ),
      TransactionModel(
        id: 'tx_demo_10',
        title: 'Nonton Bioskop IMAX XXI',
        amount: 120000.0,
        type: TransactionType.expense,
        categoryId: 'entertainment',
        categoryName: 'Hiburan',
        walletId: 'w_ewallet',
        note: '2 Tiket Studio IMAX',
        timestamp: now.subtract(const Duration(days: 3)),
      ),
      TransactionModel(
        id: 'tx_demo_11',
        title: 'Paket Internet IndiHome',
        amount: 385000.0,
        type: TransactionType.expense,
        categoryId: 'bills',
        categoryName: 'Tagihan & Utilitas',
        walletId: 'w_bank',
        note: 'Tagihan Bulanan 50 Mbps',
        timestamp: now.subtract(const Duration(days: 3, hours: 4)),
      ),
      TransactionModel(
        id: 'tx_demo_12',
        title: 'Makan Malam Sushi Tei',
        amount: 215000.0,
        type: TransactionType.expense,
        categoryId: 'food',
        categoryName: 'Makanan & Minuman',
        walletId: 'w_bank',
        note: 'Salmon Set + Ocha',
        timestamp: now.subtract(const Duration(days: 4, hours: 1)),
      ),
      TransactionModel(
        id: 'tx_demo_13',
        title: 'Beli Kemeja & Celana Uniqlo',
        amount: 499000.0,
        type: TransactionType.expense,
        categoryId: 'shopping',
        categoryName: 'Belanja',
        walletId: 'w_bank',
        note: 'Kemeja Katun & Chino',
        timestamp: now.subtract(const Duration(days: 5)),
      ),
      TransactionModel(
        id: 'tx_demo_14',
        title: 'Vitamin & Suplemen Guardian',
        amount: 78000.0,
        type: TransactionType.expense,
        categoryId: 'health',
        categoryName: 'Kesehatan',
        walletId: 'w_ewallet',
        note: 'Vitamin C & Zinc',
        timestamp: now.subtract(const Duration(days: 5, hours: 4)),
      ),
      TransactionModel(
        id: 'tx_demo_15',
        title: 'Parkir & Saldo E-Toll',
        amount: 50000.0,
        type: TransactionType.expense,
        categoryId: 'transport',
        categoryName: 'Transportasi',
        walletId: 'w_ewallet',
        note: 'Top Up Flazz Mandiri',
        timestamp: now.subtract(const Duration(days: 6, hours: 2)),
      ),
      TransactionModel(
        id: 'tx_demo_16',
        title: 'Buku Pemrograman Flutter',
        amount: 165000.0,
        type: TransactionType.expense,
        categoryId: 'education',
        categoryName: 'Pendidikan',
        walletId: 'w_mandiri',
        note: 'E-Book Gramedia',
        timestamp: now.subtract(const Duration(days: 7)),
      ),
      TransactionModel(
        id: 'tx_demo_17',
        title: 'Nasi Goreng Spesial',
        amount: 32000.0,
        type: TransactionType.expense,
        categoryId: 'food',
        categoryName: 'Makanan & Minuman',
        walletId: 'w_cash',
        note: 'Makan Malam Santai',
        timestamp: now.subtract(const Duration(days: 7, hours: 3)),
      ),
    ];
    _subscriptions = [
      SubscriptionModel(
        id: 'sub_demo_1',
        name: 'Netflix Premium',
        amount: 186000.0,
        billingDay: 25,
        cycle: SubscriptionCycle.monthly,
        categoryId: 'entertainment',
        categoryName: 'Hiburan',
        walletId: 'w_bank',
        reminderEnabled: true,
        reminderDaysBefore: 1,
        createdAt: now.subtract(const Duration(days: 30)),
      ),
      SubscriptionModel(
        id: 'sub_demo_2',
        name: 'WiFi IndiHome',
        amount: 350000.0,
        billingDay: 15,
        cycle: SubscriptionCycle.monthly,
        categoryId: 'bills',
        categoryName: 'Tagihan & Utilitas',
        walletId: 'w_bank',
        reminderEnabled: true,
        reminderDaysBefore: 1,
        lastPaidDate: DateTime(now.year, now.month, 15),
        createdAt: now.subtract(const Duration(days: 60)),
      ),
    ];
  }

  Future<void> saveData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = {
        'version': '2.0.0',
        'currency': _currency,
        'userName': _userName,
        'userPhone': _userPhone,
        'userGender': _userGender,
        'isOnboardingCompleted': _isOnboardingCompleted,
        'isGuestMode': _isGuestMode,
        'dashboardViewMode': _dashboardViewMode.name,
        'hideBalanceSection': hideBalanceSection,
        'showBalanceSection': showBalanceSection,
        'themeMode': _themeMode.name,
        'hasNotificationPermission': _hasNotificationPermission,
        'isDailyReminderEnabled': _isDailyReminderEnabled,
        'dailyReminderTime': _dailyReminderTime,
        'dailyReminderTimes': _dailyReminderTimes,
        'isNotificationReaderEnabled': _isNotificationReaderEnabled,
        'notificationRules': _notificationRules.map((r) => r.toJson()).toList(),
        'pendingNotifications':
            _pendingNotifications.map((n) => n.toJson()).toList(),
        'syncWalletToTransactions': _syncWalletToTransactions,
        'manualWalletIds': _manualWalletIds.toList(),
        'lastCloudSyncTime': _lastCloudSyncTime?.toIso8601String(),
        'hasPendingCloudClear': _hasPendingCloudClear,
        'pendingCloudClearUserId': _pendingCloudClearUserId,
        'activityNotifications':
            _activityNotifications.map((a) => a.toJson()).toList(),
        'budget': _budget.toJson(),
        'categories': _categories.map((c) => c.toJson()).toList(),
        'wallets': _wallets.map((w) => w.toJson()).toList(),
        'transactions': _transactions.map((t) => t.toJson()).toList(),
        'subscriptions': _subscriptions.map((s) => s.toJson()).toList(),
      };
      await prefs.setString(_storageKey, jsonEncode(map));
    } catch (_) {}
  }

  // 4.1.1 Backup & Restore
  String exportDataAsJson() {
    final map = {
      'app': 'Yotro',
      'version': '2.0.0',
      'exportedAt': DateTime.now().toIso8601String(),
      'userName': _userName,
      'currency': _currency,
      'dashboardViewMode': _dashboardViewMode.name,
      'hideBalanceSection': hideBalanceSection,
      'showBalanceSection': showBalanceSection,
      'themeMode': _themeMode.name,
      'hasNotificationPermission': _hasNotificationPermission,
      'isDailyReminderEnabled': _isDailyReminderEnabled,
      'dailyReminderTime': _dailyReminderTime,
      'dailyReminderTimes': _dailyReminderTimes,
      'isNotificationReaderEnabled': _isNotificationReaderEnabled,
      'notificationRules': _notificationRules.map((r) => r.toJson()).toList(),
      'pendingNotifications':
          _pendingNotifications.map((n) => n.toJson()).toList(),
      'budget': _budget.toJson(),
      'categories': _categories.map((c) => c.toJson()).toList(),
      'wallets': _wallets.map((w) => w.toJson()).toList(),
      'transactions': _transactions.map((t) => t.toJson()).toList(),
      'subscriptions': _subscriptions.map((s) => s.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  Map<String, dynamic>? validateBackupJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final txList = decoded['transactions'];
      final walletList = decoded['wallets'];
      if (txList is! List || walletList is! List) return null;
      return {
        'valid': true,
        'txCount': txList.length,
        'walletCount': walletList.length,
        'currency': decoded['currency'] ?? _currency,
        'userName': decoded['userName'] ?? _userName,
        'version': decoded['version'] ?? 'Unknown',
        'exportedAt': decoded['exportedAt'] ?? '',
      };
    } catch (_) {
      return null;
    }
  }

  Future<bool> restoreFromJson(String rawJson, {required bool merge}) async {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return false;

      final newTxs = (decoded['transactions'] as List<dynamic>?)
              ?.map((t) => TransactionModel.fromJson(t as Map<String, dynamic>))
              .toList() ??
          [];
      final newWallets = (decoded['wallets'] as List<dynamic>?)
              ?.map((w) => WalletModel.fromJson(w as Map<String, dynamic>))
              .toList() ??
          [];
      final newCategories = (decoded['categories'] as List<dynamic>?)
              ?.map((c) => CategoryModel.fromJson(c as Map<String, dynamic>))
              .toList() ??
          [
            ...CategoryModel.defaultExpenseCategories,
            ...CategoryModel.defaultIncomeCategories,
          ];
      final newBudget = BudgetModel.fromJson(
          decoded['budget'] as Map<String, dynamic>? ?? {});
      final newCurrency = decoded['currency'] as String? ?? _currency;
      final newName = decoded['userName'] as String?;

      if (merge) {
        // Merge transactions avoiding duplicates
        final existingIds = _transactions.map((t) => t.id).toSet();
        for (final tx in newTxs) {
          if (!existingIds.contains(tx.id)) {
            _transactions.add(tx);
            existingIds.add(tx.id);
          }
        }
        _transactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));

        // Merge wallets
        final existingWalletIds = _wallets.map((w) => w.id).toSet();
        for (final w in newWallets) {
          if (!existingWalletIds.contains(w.id)) {
            _wallets.add(w);
            existingWalletIds.add(w.id);
          }
        }

        // Merge categories
        final existingCatIds = _categories.map((c) => c.id).toSet();
        for (final c in newCategories) {
          if (!existingCatIds.contains(c.id)) {
            _categories.add(c);
            existingCatIds.add(c.id);
          }
        }
      } else {
        // Full replace
        _transactions = newTxs;
        _wallets = newWallets;
        _categories = newCategories;
        _budget = newBudget;
        _currency = newCurrency;
        if (decoded.containsKey('dashboardViewMode')) {
          final modeStr = decoded['dashboardViewMode'] as String;
          _dashboardViewMode = DashboardViewMode.values.firstWhere(
            (m) => m.name == modeStr,
            orElse: () => DashboardViewMode.complete,
          );
        } else if (decoded.containsKey('hideBalanceSection')) {
          final hide = decoded['hideBalanceSection'] as bool? ?? false;
          _dashboardViewMode = hide
              ? DashboardViewMode.incomeExpense
              : DashboardViewMode.complete;
        } else if (decoded.containsKey('showBalanceSection')) {
          final show = decoded['showBalanceSection'] as bool? ?? true;
          _dashboardViewMode = show
              ? DashboardViewMode.complete
              : DashboardViewMode.incomeExpense;
        }
        if (decoded.containsKey('themeMode')) {
          final m = decoded['themeMode'].toString();
          if (m == 'system') {
            _themeMode = ThemeMode.system;
          } else if (m == 'light') {
            _themeMode = ThemeMode.light;
          } else {
            _themeMode = ThemeMode.dark;
          }
        }
        if (decoded.containsKey('dailyReminderTimes')) {
          _dailyReminderTimes = (decoded['dailyReminderTimes'] as List<dynamic>)
              .map((e) => e.toString())
              .toList();
        }
        if (decoded.containsKey('isNotificationReaderEnabled')) {
          _isNotificationReaderEnabled =
              decoded['isNotificationReaderEnabled'] as bool? ?? true;
        }
        if (decoded.containsKey('notificationRules')) {
          _notificationRules = (decoded['notificationRules'] as List<dynamic>)
              .map((r) => NotificationRule.fromJson(r as Map<String, dynamic>))
              .toList();
        }
        if (decoded.containsKey('pendingNotifications')) {
          _pendingNotifications =
              (decoded['pendingNotifications'] as List<dynamic>)
                  .map((n) =>
                      PendingNotification.fromJson(n as Map<String, dynamic>))
                  .toList();
        }
        if (newName != null && newName.isNotEmpty) {
          _userName = newName;
        }
      }

      reconcileWalletBalances(force: _syncWalletToTransactions);
      notifyListeners();
      await saveData();
      await _rescheduleDailyReminder();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> completeOnboarding({
    required String name,
    required String phone,
    String gender = '',
  }) async {
    _userName = name.trim().isEmpty ? 'Pengguna Yotro' : name.trim();
    _userPhone = phone.trim();
    if (gender.trim().isNotEmpty) {
      _userGender = gender.trim();
    }
    _isOnboardingCompleted = true;
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncProfile(
      name: _userName,
      phone: _userPhone,
      currency: _currency,
      syncWalletToTransactions: _syncWalletToTransactions,
    ));
    final granted = await requestNotificationPermission();
    if (granted || _hasNotificationPermission) {
      await toggleDailyReminder(true);
    }
  }

  Future<void> updateProfile({
    required String name,
    required String phone,
    String gender = '',
  }) async {
    _userName = name.trim().isEmpty ? 'Pengguna Yotro' : name.trim();
    _userPhone = phone.trim();
    if (gender.trim().isNotEmpty) {
      _userGender = gender.trim();
    }
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncProfile(
      name: _userName,
      phone: _userPhone,
      currency: _currency,
      syncWalletToTransactions: _syncWalletToTransactions,
    ));
  }

  Future<void> continueAsGuest({String? name}) async {
    _isGuestMode = true;
    if (name != null && name.trim().isNotEmpty) {
      _userName = name.trim();
    } else if (_userName.trim().isEmpty) {
      _userName = 'Pengguna Tamu';
    }
    _isOnboardingCompleted = true;
    notifyListeners();
    await saveData();
  }

  Future<void> handleAuthSuccess({String? fullName}) async {
    _isGuestMode = false;
    final name = fullName?.trim().isNotEmpty == true
        ? fullName!.trim()
        : (SupabaseAuthService.userName ?? _userName);
    if (name.isNotEmpty) {
      _userName = name;
    }
    _isOnboardingCompleted = true;
    notifyListeners();
    await saveData();
  }

  Future<void> _cancelAllAccountNotifications() async {
    await NativeNotificationService.instance.replaceDailyReminders(times: const []);
    for (final s in _subscriptions) {
      await NativeNotificationService.instance.cancelSubscriptionReminders(s.id);
    }
  }

  Future<void> logout() async {
    _isOnboardingCompleted = false;
    _isGuestMode = false;
    unawaited(_cancelAllAccountNotifications());
    notifyListeners();
    await saveData();
  }

  Future<void> deleteAccount() async {
    unawaited(_cancelAllAccountNotifications());
    if (SupabaseAuthService.isAuthenticated) {
      try {
        await SupabaseAuthService.deleteUserAccount();
      } catch (e) {
        debugPrint('[TransactionProvider] Error saat deleteUserAccount di Supabase: $e');
      }
    }
    _transactions.clear();
    for (final w in _wallets) {
      w.balance = 0.0;
    }
    _budget = BudgetModel(overallMonthlyLimit: 0.0, categoryBudgets: {});
    _pendingNotifications.clear();
    _activityNotifications.clear();
    _manualWalletIds.clear();
    _userName = '';
    _userPhone = '';
    _userGender = 'Pria';
    _isOnboardingCompleted = false;
    _isGuestMode = false;
    _hasPendingCloudClear = false;
    _pendingCloudClearUserId = null;
    _lastCloudSyncTime = null;
    notifyListeners();
    await saveData();
  }

  Future<void> resetToDemoData() async {
    _seedDefaults();
    if (_userName.isEmpty) {
      _userName = 'Ian Firdaus';
    }
    _isOnboardingCompleted = true;
    notifyListeners();
    await saveData();
  }

  Future<void> clearAllData() async {
    await _wipeFinancialHistory(resetBudget: true);
  }

  Future<void> resetToDefaults() async {
    unawaited(_cancelAllAccountNotifications());
    _seedDefaults();
    _currency = 'IDR';
    _userName = 'John Doe';
    _dashboardViewMode = DashboardViewMode.complete;
    _themeMode = ThemeMode.system;
    _hasNotificationPermission = false;
    _isDailyReminderEnabled = false;
    _dailyReminderTime = '18:00';
    _dailyReminderTimes = ['18:00', '21:00'];
    _isNotificationReaderEnabled = true;
    _notificationRules = NotificationRule.defaultRules;
    _pendingNotifications = [];
    _activityNotifications.clear();
    _hasPendingCloudClear = false;
    _pendingCloudClearUserId = null;
    _lastCloudSyncTime = null;
    notifyListeners();
    await saveData();
  }

  Future<bool> requestNotificationPermission() async {
    if (!canUseNativePermission) {
      _hasNotificationPermission = true;
      notifyListeners();
      await saveData();
      return true;
    }
    try {
      final status = await Permission.notification.request().timeout(
            const Duration(seconds: 5),
            onTimeout: () => PermissionStatus.denied,
          );
      _hasNotificationPermission = status.isGranted;
      if (_hasNotificationPermission && !_isDailyReminderEnabled) {
        _isDailyReminderEnabled = true;
        if (_dailyReminderTimes.isEmpty) {
          _dailyReminderTimes = ['18:00', '21:00'];
        }
        await _rescheduleDailyReminder();
      }
      notifyListeners();
      await saveData();
      return _hasNotificationPermission;
    } catch (_) {
      _hasNotificationPermission = true;
      if (!_isDailyReminderEnabled) {
        _isDailyReminderEnabled = true;
        if (_dailyReminderTimes.isEmpty) {
          _dailyReminderTimes = ['18:00', '21:00'];
        }
        await _rescheduleDailyReminder();
      }
      notifyListeners();
      await saveData();
      return true;
    }
  }

  Future<bool> checkDeviceNotificationPermission() async {
    if (!canUseNativePermission) {
      return _hasNotificationPermission;
    }
    try {
      final status = await Permission.notification.status.timeout(
        const Duration(milliseconds: 500),
        onTimeout: () => PermissionStatus.denied,
      );
      _hasNotificationPermission = status.isGranted;
      notifyListeners();
      return _hasNotificationPermission;
    } catch (_) {
      return _hasNotificationPermission;
    }
  }

  Future<void> openDeviceSettings() async {
    try {
      await openAppSettings();
    } catch (_) {}
  }

  Future<void> revokeNotificationPermission() async {
    _hasNotificationPermission = false;
    _isDailyReminderEnabled = false;
    _isNotificationReaderEnabled = false;
    await _rescheduleDailyReminder();
    notifyListeners();
    await saveData();
  }

  Future<bool> toggleDailyReminder(bool enabled) async {
    if (enabled && !_hasNotificationPermission) {
      return false;
    }
    _isDailyReminderEnabled = enabled;
    await _rescheduleDailyReminder();
    notifyListeners();
    await saveData();
    return true;
  }

  Future<void> setDailyReminderTime(String time) async {
    _dailyReminderTime = time;
    if (!_dailyReminderTimes.contains(time)) {
      _dailyReminderTimes.add(time);
      _dailyReminderTimes.sort();
    }
    if (_isDailyReminderEnabled) {
      await _rescheduleDailyReminder();
    }
    notifyListeners();
    await saveData();
  }

  Future<void> setDailyReminderTimes(List<String> times) async {
    _dailyReminderTimes = List.from(times);
    if (_dailyReminderTimes.isNotEmpty) {
      _dailyReminderTime = _dailyReminderTimes.first;
    }
    if (_isDailyReminderEnabled) {
      await _rescheduleDailyReminder();
    }
    notifyListeners();
    await saveData();
  }

  Future<void> addDailyReminderTime(String time) async {
    if (!_dailyReminderTimes.contains(time)) {
      _dailyReminderTimes.add(time);
      _dailyReminderTimes.sort();
      _dailyReminderTime = _dailyReminderTimes.first;
      if (_isDailyReminderEnabled) {
        await _rescheduleDailyReminder();
      }
      notifyListeners();
      await saveData();
    }
  }

  Future<void> removeDailyReminderTime(String time) async {
    _dailyReminderTimes.remove(time);
    if (_dailyReminderTimes.isNotEmpty) {
      _dailyReminderTime = _dailyReminderTimes.first;
    }
    if (_isDailyReminderEnabled) {
      await _rescheduleDailyReminder();
    }
    notifyListeners();
    await saveData();
  }

  Future<void> sendTestPushNotification() async {
    await NativeNotificationService.instance.showPushNotification(
      id: 9991,
      title: 'Pengingat Transaksi Yotro (Tes)',
      body:
          'Notifikasi sistem berhasil terhubung dan siap mengingatkan Anda setiap $_dailyReminderTime.',
      isReminder: true,
    );
  }

  Future<bool> toggleNotificationReader(bool enabled) async {
    if (!AppCapabilities.notificationReaderEnabled) {
      _isNotificationReaderEnabled = false;
      notifyListeners();
      await saveData();
      return false;
    }
    _isNotificationReaderEnabled = enabled;
    if (enabled) {
      _startNotificationListener();
    } else {
      NativeNotificationService.instance.stopListening();
    }
    notifyListeners();
    await saveData();
    return true;
  }

  void addNotificationRule(NotificationRule rule) {
    _notificationRules.add(rule);
    notifyListeners();
    saveData();
  }

  void updateNotificationRule(NotificationRule rule) {
    final idx = _notificationRules.indexWhere((r) => r.id == rule.id);
    if (idx != -1) {
      _notificationRules[idx] = rule;
      notifyListeners();
      saveData();
    }
  }

  void deleteNotificationRule(String id) {
    _notificationRules.removeWhere((r) => r.id == id);
    notifyListeners();
    saveData();
  }

  void toggleRule(String id, bool isEnabled) {
    final idx = _notificationRules.indexWhere((r) => r.id == id);
    if (idx != -1) {
      _notificationRules[idx] =
          _notificationRules[idx].copyWith(isEnabled: isEnabled);
      notifyListeners();
      saveData();
    }
  }

  Future<bool> processIncomingNotification({
    required String sourceApp,
    required String message,
    String? packageName,
  }) async {
    if (!_isNotificationReaderEnabled) return false;

    // 1. Find rule for app or matching package name or message
    NotificationRule? rule;
    final lowerPkg = (packageName ?? '').toLowerCase();
    final lowerSrc = sourceApp.toLowerCase();
    final lowerMsg = message.toLowerCase();

    if (lowerPkg.isNotEmpty) {
      rule = _notificationRules.cast<NotificationRule?>().firstWhere(
            (r) =>
                r != null &&
                r.isEnabled &&
                r.packageName != null &&
                (lowerPkg == r.packageName!.toLowerCase() ||
                    lowerPkg.contains(r.packageName!.toLowerCase())),
            orElse: () => null,
          );
    }

    rule ??= _notificationRules.cast<NotificationRule?>().firstWhere(
      (r) {
        if (r == null || !r.isEnabled) return false;
        final appLower = r.appName.toLowerCase();
        return lowerSrc.contains(appLower) ||
            appLower.contains(lowerSrc) ||
            (lowerPkg.isNotEmpty && lowerPkg.contains(appLower));
      },
      orElse: () => null,
    );

    rule ??= _notificationRules.cast<NotificationRule?>().firstWhere(
          (r) =>
              r != null &&
              r.isEnabled &&
              lowerMsg.contains(r.appName.toLowerCase()),
          orElse: () => null,
        );

    // Token intersection matching (e.g., "Livin Mandiri" matches "Livin by Mandiri", "SeaBank" matches "SeaBank App")
    rule ??= _notificationRules.cast<NotificationRule?>().firstWhere(
      (r) {
        if (r == null || !r.isEnabled) return false;
        final tokens = r.appName
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]'), ' ')
            .split(' ')
            .where(
                (t) => t.length > 2 && t != 'the' && t != 'app' && t != 'dan');
        return tokens.any((t) =>
            lowerSrc.contains(t) ||
            lowerPkg.contains(t) ||
            lowerMsg.contains(t));
      },
      orElse: () => null,
    );

    // Fallback checks for major banks if rule is present
    if (rule == null) {
      if (lowerPkg.contains('bca') ||
          lowerSrc.contains('bca') ||
          lowerMsg.contains('bca')) {
        rule = _notificationRules.cast<NotificationRule?>().firstWhere(
              (r) => r != null && r.isEnabled && r.id == 'rule_bca',
              orElse: () => null,
            );
      } else if (lowerPkg.contains('seabank') ||
          lowerSrc.contains('seabank') ||
          lowerMsg.contains('seabank')) {
        rule = _notificationRules.cast<NotificationRule?>().firstWhere(
              (r) => r != null && r.isEnabled && r.id == 'rule_seabank',
              orElse: () => null,
            );
      } else if (lowerPkg.contains('gojek') ||
          lowerPkg.contains('gopay') ||
          lowerSrc.contains('gopay')) {
        rule = _notificationRules.cast<NotificationRule?>().firstWhere(
              (r) => r != null && r.isEnabled && r.id == 'rule_gopay',
              orElse: () => null,
            );
      }
    }

    // Dynamic Fallback: if message contains monetary signs (Rp/IDR) from any bank/e-wallet
    if (rule == null && (lowerMsg.contains('rp') || lowerMsg.contains('idr'))) {
      rule = NotificationRule(
        id: 'dynamic_${DateTime.now().millisecondsSinceEpoch}',
        appName: sourceApp.isNotEmpty ? sourceApp : 'Bank / E-Wallet',
        packageName: packageName,
        icon: Icons.notifications_active_rounded,
        triggerKeywords: const ['berhasil', 'sukses', 'transfer', 'pembayaran', 'qris', 'debit', 'kredit', 'top up', 'masuk', 'keluar', 'terima'],
        ignoreKeywords: const ['promo', 'diskon', 'cashback', 'voucher', 'penawaran'],
        defaultWalletName: _wallets.isNotEmpty ? _wallets.first.name : 'Dompet Utama',
        defaultCategoryName: 'Makanan & Minuman',
        isEnabled: true,
      );
    }

    if (rule == null) return false;

    // 2. Anti-Promo filter: check ignore keywords
    final ignoreKeywords = rule.ignoreKeywords;
    for (final kw in ignoreKeywords) {
      if (kw.trim().isNotEmpty && lowerMsg.contains(kw.toLowerCase().trim())) {
        return false; // Ignored promo message
      }
    }

    // 3. Trigger keywords check
    final triggerKeywords = rule.triggerKeywords;
    bool hasTrigger = false;
    for (final kw in triggerKeywords) {
      if (kw.trim().isNotEmpty && lowerMsg.contains(kw.toLowerCase().trim())) {
        hasTrigger = true;
        break;
      }
    }
    if (!hasTrigger) return false;

    // 4. Extract amount
    double? amount;
    final regexRp =
        RegExp(r'(?:rp\.?|idr)\s*([0-9][0-9\.,]*)', caseSensitive: false);
    final match = regexRp.firstMatch(message);
    if (match != null) {
      String rawNum = match.group(1) ?? '';
      while (rawNum.endsWith('.') || rawNum.endsWith(',')) {
        rawNum = rawNum.substring(0, rawNum.length - 1);
      }
      if (rawNum.contains(',') && rawNum.split(',').last.length == 2) {
        rawNum = rawNum.replaceAll('.', '').replaceAll(',', '.');
      } else {
        rawNum = rawNum.replaceAll('.', '').replaceAll(',', '');
      }
      amount = double.tryParse(rawNum);
    } else {
      final numRegex = RegExp(r'\b\d{1,3}(?:\.\d{3})+\b');
      final numMatch = numRegex.firstMatch(message);
      if (numMatch != null) {
        amount = double.tryParse(numMatch.group(0)!.replaceAll('.', ''));
      }
    }

    if (amount == null || amount <= 0) return false;

    // 5. Extract merchant/recipient note
    String title = 'Transaksi ${rule.appName}';
    final toMatch = RegExp(
      r'(?:ke|untuk|di)\s+([A-Za-z0-9\s]+?)(?:\s+(?:telah|berhasil|sukses|pada|sebesar|\.|$))',
      caseSensitive: false,
    ).firstMatch(message);
    if (toMatch != null && toMatch.group(1) != null) {
      String matchedStr = toMatch.group(1)!.trim();
      matchedStr = matchedStr
          .replaceAll(RegExp(r'\s+telah$', caseSensitive: false), '')
          .trim();
      if (matchedStr.isNotEmpty && matchedStr.length < 40) {
        title = matchedStr;
      }
    }

    // Detect Fund Flow: Income vs Expense vs Transfer
    TransactionType detectedType = TransactionType.expense;
    final incomeKeywords = [
      'masuk',
      'uang masuk',
      'saldo masuk',
      'diterima',
      'terima dari',
      'transfer dari',
      'kiriman dari',
      'top up berhasil',
      'topup berhasil',
      'top up sukses',
      'topup sukses',
      'kredit',
      'cr ',
      'setoran',
      'cashback',
      'bunga'
    ];
    final transferKeywords = [
      'transfer ke',
      'kirim ke',
      'trsf ke',
      'pindah dana',
      'transfer antar'
    ];

    if (incomeKeywords.any((k) => lowerMsg.contains(k))) {
      detectedType = TransactionType.income;
    } else if (transferKeywords.any((k) => lowerMsg.contains(k))) {
      detectedType = TransactionType.transfer;
    } else {
      detectedType = TransactionType.expense;
    }

    final targetWallet = rule.defaultWalletName.isNotEmpty
        ? rule.defaultWalletName
        : (_wallets.isNotEmpty ? _wallets.first.name : 'Dompet Utama');

    String targetCategory;
    if (detectedType == TransactionType.income) {
      targetCategory = _categories
          .firstWhere(
            (c) => c.type == TransactionType.income,
            orElse: () => CategoryModel.defaultIncomeCategories.first,
          )
          .name;
    } else {
      targetCategory = rule.defaultCategoryName.isNotEmpty
          ? rule.defaultCategoryName
          : 'Makanan & Minuman';
    }

    final pending = PendingNotification(
      id: 'notif_${DateTime.now().millisecondsSinceEpoch}',
      sourceApp: rule.appName,
      title: title,
      rawMessage: message,
      amount: amount,
      walletName: targetWallet,
      categoryName: targetCategory,
      timestamp: DateTime.now(),
      status: PendingNotificationStatus.pending,
      type: detectedType,
    );

    _pendingNotifications.insert(0, pending);
    notifyListeners();
    await saveData();

    // Trigger local push notification alert so user sees banner in OS status bar
    final formattedAmount =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0)
            .format(amount);
    final typeLabel = detectedType == TransactionType.income
        ? 'Uang Masuk'
        : detectedType == TransactionType.transfer
            ? 'Transfer'
            : 'Pengeluaran';
    NativeNotificationService.instance.showPushNotification(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: '$typeLabel Terdeteksi: ${rule.appName}',
      body: '$formattedAmount untuk $title. Ketuk untuk menyetujui.',
      payload: pending.id,
    );

    return true;
  }

  Future<void> approveNotification(String id) async {
    final idx = _pendingNotifications.indexWhere((n) => n.id == id);
    if (idx == -1) return;

    final notif = _pendingNotifications[idx];

    final wallet = _wallets.firstWhere(
      (w) => w.name.toLowerCase() == notif.walletName.toLowerCase(),
      orElse: () => _wallets.isNotEmpty
          ? _wallets.first
          : WalletModel(
              id: 'w_default',
              name: 'Dompet Utama',
              type: 'Cash',
              balance: 0.0),
    );

    final category = _categories.firstWhere(
      (c) =>
          c.name.toLowerCase() == notif.categoryName.toLowerCase() &&
          c.type == notif.type,
      orElse: () => _categories.firstWhere(
        (c) => c.type == notif.type,
        orElse: () => _categories.first,
      ),
    );

    await addTransaction(
      title: notif.title,
      amount: notif.amount,
      type: notif.type,
      categoryId: category.id,
      categoryName: category.name,
      walletId: wallet.id,
      note: '${notif.sourceApp}: ${notif.rawMessage}',
    );

    _pendingNotifications.removeAt(idx);
    notifyListeners();
    await saveData();
  }

  Future<void> rejectNotification(String id) async {
    final idx = _pendingNotifications.indexWhere((n) => n.id == id);
    if (idx == -1) return;

    _pendingNotifications[idx] = _pendingNotifications[idx]
        .copyWith(status: PendingNotificationStatus.rejected);
    notifyListeners();
    await saveData();
  }

  Future<void> clearAllTransactions() async {
    await _wipeFinancialHistory(resetBudget: false);
  }

  /// Clears transaction history, zeroes wallet balances, clears notification
  /// logs, resets subscription paid status, and deletes corresponding Supabase
  /// records (while preserving user profile, wallets, categories, and prefs).
  Future<void> _wipeFinancialHistory({required bool resetBudget}) async {
    if (_isClearingTransactions) return;
    _isClearingTransactions = true;

    try {
      _transactions.clear();
      for (final w in _wallets) {
        w.balance = 0.0;
      }
      _manualWalletIds.clear();
      _pendingNotifications.clear();
      _activityNotifications.clear();
      if (resetBudget) {
        _budget = BudgetModel(overallMonthlyLimit: 0.0, categoryBudgets: {});
      }
      for (var i = 0; i < _subscriptions.length; i++) {
        if (_subscriptions[i].lastPaidDate != null) {
          _subscriptions[i] = _subscriptions[i].copyWith(clearLastPaidDate: true);
        }
      }

      final shouldSyncCloud = SupabaseSyncService.canSync;
      if (shouldSyncCloud) {
        _hasPendingCloudClear = true;
        _pendingCloudClearUserId = SupabaseAuthService.currentUser?.id;
      } else {
        _hasPendingCloudClear = false;
        _pendingCloudClearUserId = null;
      }

      notifyListeners();
      await saveData();
      await _rescheduleDailyReminder();
      for (final s in _subscriptions) {
        unawaited(NativeNotificationService.instance.scheduleSubscriptionReminders(s));
      }

      if (shouldSyncCloud) {
        final cleared = await SupabaseSyncService.clearCloudTransactionsAndResetWallets(
          wallets: _wallets,
          resetSubscriptionPaidDates: true,
          resetBudget: resetBudget,
        );
        if (cleared) {
          _hasPendingCloudClear = false;
          _pendingCloudClearUserId = null;
          _lastCloudSyncTime = DateTime.now();
          await saveData();
        }
      }
    } finally {
      _isClearingTransactions = false;
      notifyListeners();
    }
  }

  void toggleBalanceVisibility() {
    _isBalanceVisible = !_isBalanceVisible;
    notifyListeners();
  }

  void setDashboardViewMode(DashboardViewMode mode) {
    _dashboardViewMode = mode;
    notifyListeners();
    saveData();
  }

  void setHideBalanceSection(bool value) {
    setDashboardViewMode(
        value ? DashboardViewMode.incomeExpense : DashboardViewMode.complete);
  }

  // Category Management CRUD
  Future<void> setSelectedCategories(List<CategoryModel> selectedCategories) async {
    _categories = List.from(selectedCategories);
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncCategories(selectedCategories));
  }

  Future<CategoryModel> addCategory({
    required String name,
    required TransactionType type,
    IconData? icon,
    String? emoji,
    String? iconName,
    int? colorValue,
  }) async {
    final effectiveEmoji = (emoji != null && emoji.trim().isNotEmpty)
        ? emoji.trim()
        : CategoryModel.fallbackEmojiFor(name);

    final cat = CategoryModel(
      id: 'cat_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      type: type,
      icon: icon,
      emoji: effectiveEmoji,
      iconName: iconName,
      colorValue: colorValue,
      isDefault: false,
    );
    _categories.add(cat);
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncCategory(cat));
    return cat;
  }

  Future<void> updateCategory({
    required String id,
    required String name,
    required TransactionType type,
    IconData? icon,
    String? emoji,
    String? iconName,
    int? colorValue,
  }) async {
    final idx = _categories.indexWhere((c) => c.id == id);
    if (idx == -1) return;
    final old = _categories[idx];
    final newName = name.trim().isEmpty ? old.name : name.trim();
    final effectiveEmoji = (emoji != null && emoji.trim().isNotEmpty)
        ? emoji.trim()
        : (old.emoji ?? CategoryModel.fallbackEmojiFor(newName));

    final updated = CategoryModel(
      id: id,
      name: newName,
      type: type,
      icon: icon ?? old.icon,
      emoji: effectiveEmoji,
      iconName: iconName ?? old.iconName,
      colorValue: colorValue ?? old.colorValue,
      isDefault: old.isDefault,
    );
    _categories[idx] = updated;

    if (old.name != newName) {
      _transactions = _transactions.map((tx) {
        if (tx.categoryId == id ||
            (tx.categoryName == old.name && tx.type == type)) {
          return TransactionModel(
            id: tx.id,
            title: tx.title == old.name ? newName : tx.title,
            amount: tx.amount,
            type: tx.type,
            categoryId: id,
            categoryName: newName,
            walletId: tx.walletId,
            fromWalletId: tx.fromWalletId,
            toWalletId: tx.toWalletId,
            note: tx.note,
            timestamp: tx.timestamp,
          );
        }
        return tx;
      }).toList();
    }

    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncCategory(updated));
  }

  Future<void> deleteCategory(String id) async {
    final idx = _categories.indexWhere((c) => c.id == id);
    if (idx == -1) return;
    final cat = _categories[idx];

    // Reassign existing transactions to 'Others' or fallback of matching type
    final fallbackCat = _categories.firstWhere(
      (c) =>
          c.type == cat.type &&
          (c.id.startsWith('other_') ||
              c.name.toLowerCase() == 'others' ||
              c.name.toLowerCase() == 'lainnya'),
      orElse: () => _categories.firstWhere(
          (c) => c.type == cat.type && c.id != id,
          orElse: () => cat),
    );

    _transactions = _transactions.map((tx) {
      if (tx.categoryId == id ||
          (tx.categoryName == cat.name && tx.type == cat.type)) {
        return TransactionModel(
          id: tx.id,
          title: tx.title == cat.name ? fallbackCat.name : tx.title,
          amount: tx.amount,
          type: tx.type,
          categoryId: fallbackCat.id,
          categoryName: fallbackCat.name,
          walletId: tx.walletId,
          fromWalletId: tx.fromWalletId,
          toWalletId: tx.toWalletId,
          note: tx.note,
          timestamp: tx.timestamp,
        );
      }
      return tx;
    }).toList();

    _categories.removeAt(idx);
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.deleteCategoryFromCloud(id));
  }

  void toggleHideBalanceSection() {
    setDashboardViewMode(
      _dashboardViewMode == DashboardViewMode.complete
          ? DashboardViewMode.incomeExpense
          : DashboardViewMode.complete,
    );
  }

  void setShowBalanceSection(bool value) => setHideBalanceSection(!value);
  void toggleShowBalanceSection() => toggleHideBalanceSection();

  void setPeriod(String period) {
    _selectedPeriod = period;
    notifyListeners();
  }

  void setCurrency(String cur) {
    _currency = cur;
    notifyListeners();
    saveData();
  }

  Future<void> setSyncWalletToTransactions(bool value) async {
    if (_syncWalletToTransactions != value) {
      _syncWalletToTransactions = value;
      notifyListeners();
      await saveData();
    }
  }

  /// Returns all transactions affecting [walletId], sorted newest first.
  List<TransactionModel> getTransactionsForWallet(String walletId) {
    final list = _transactions.where((tx) {
      if (tx.type == TransactionType.transfer) {
        return tx.fromWalletId == walletId || tx.toWalletId == walletId;
      }
      return tx.walletId == walletId ||
          (_wallets.length == 1 && tx.walletId.isEmpty);
    }).toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  /// Calculates the net balance of a wallet from all recorded transactions.
  double calculateWalletNetBalance(String walletId) {
    double net = 0.0;
    for (final tx in _transactions) {
      if (tx.type == TransactionType.transfer) {
        if (tx.toWalletId == walletId) net += tx.amount;
        if (tx.fromWalletId == walletId) net -= tx.amount;
      } else {
        final isMatched = tx.walletId == walletId ||
            (_wallets.length == 1 && tx.walletId.isEmpty);
        if (isMatched) {
          if (tx.type == TransactionType.income) {
            net += tx.amount;
          } else if (tx.type == TransactionType.expense) {
            net -= tx.amount;
          }
        }
      }
    }
    return net;
  }

  bool _walletHasTransactions(String walletId) {
    return _transactions.any((tx) => tx.type == TransactionType.transfer
        ? (tx.toWalletId == walletId || tx.fromWalletId == walletId)
        : (tx.walletId == walletId ||
            (_wallets.length == 1 && tx.walletId.isEmpty)));
  }

  /// True when any wallet's stored balance differs from its transaction net sum.
  bool get hasWalletBalanceDrift {
    for (final w in _wallets) {
      if (_walletHasTransactions(w.id) &&
          (w.balance - calculateWalletNetBalance(w.id)).abs() > 0.001) {
        return true;
      }
    }
    return false;
  }

  /// Reconciles wallet balances with historical transaction records.
  /// If a wallet balance is Rp 0 (or force is true) while its net calculated transactions != 0,
  /// this restores the wallet's true balance and syncs it with Supabase.
  bool reconcileWalletBalances({bool force = false}) {
    if (_wallets.isEmpty) return false;
    bool anyRepaired = false;

    for (final wallet in _wallets) {
      if (!_walletHasTransactions(wallet.id)) continue;
      final netFromTransactions = calculateWalletNetBalance(wallet.id);
      final currentBal = wallet.balance;
      final isManualOverride = _manualWalletIds.contains(wallet.id);
      final needsRepair = (currentBal == 0.0 && netFromTransactions != 0.0) ||
          (force && !isManualOverride && (currentBal - netFromTransactions).abs() > 0.001);

      if (needsRepair) {
        debugPrint('[TransactionProvider] Reconciled wallet "${wallet.name}" balance: '
            'from $currentBal to $netFromTransactions');
        wallet.balance = netFromTransactions;
        anyRepaired = true;
        unawaited(SupabaseSyncService.syncWallet(wallet));
      }
    }

    if (anyRepaired) {
      saveData();
      notifyListeners();
    }
    return anyRepaired;
  }

  void applyCloudSnapshot({
    List<WalletModel>? wallets,
    List<CategoryModel>? categories,
    List<TransactionModel>? transactions,
    BudgetModel? budget,
    List<SubscriptionModel>? subscriptions,
    String? userName,
    String? userPhone,
    String? userGender,
  }) {
    if (userName != null && userName.trim().isNotEmpty) _userName = userName.trim();
    if (userPhone != null && userPhone.trim().isNotEmpty) _userPhone = userPhone.trim();
    if (userGender != null && userGender.trim().isNotEmpty) _userGender = userGender.trim();

    if (transactions != null) _transactions = transactions;

    if (wallets != null && wallets.isNotEmpty) {
      // Protect against cloud zero-overwrite when local wallet has a valid balance
      for (final cloudW in wallets) {
        if (cloudW.type.isEmpty || cloudW.type.toLowerCase() == 'dompet' || cloudW.type.toLowerCase() == 'tunai') {
          cloudW.type = 'Cash';
        }
        final localW = _wallets.cast<WalletModel?>().firstWhere(
          (w) => w?.id == cloudW.id,
          orElse: () => null,
        );
        final expectedNet = calculateWalletNetBalance(cloudW.id);
        final localMatchesNet = localW != null &&
            _walletHasTransactions(cloudW.id) &&
            (localW.balance - expectedNet).abs() <= 0.001;
        final cloudDiffersFromNet = (cloudW.balance - expectedNet).abs() > 0.001;

        if (transactions == null &&
            cloudW.balance == 0.0 &&
            localW != null &&
            localW.balance != 0.0) {
          cloudW.balance = localW.balance;
        } else if (localMatchesNet && cloudDiffersFromNet) {
          // Local balance matches transaction history while cloud wallet is stale
          cloudW.balance = localW.balance;
          unawaited(SupabaseSyncService.syncWallet(cloudW));
        }
      }
      _wallets = wallets;
    }

    if (categories != null && categories.isNotEmpty) {
      final Map<String, CategoryModel> mergedMap = {};

      // 1. Masukkan semua kategori dari cloud
      for (final cloudCat in categories) {
        mergedMap[cloudCat.id] = cloudCat;
      }

      // 2. Pertahankan kategori kustom lokal yang belum ada di cloud
      for (final localCat in _categories) {
        if (!localCat.isDefault && !mergedMap.containsKey(localCat.id)) {
          final nameMatch = mergedMap.values.any((c) =>
              c.name.toLowerCase() == localCat.name.toLowerCase() &&
              c.type == localCat.type);
          if (!nameMatch) {
            mergedMap[localCat.id] = localCat;
            unawaited(SupabaseSyncService.syncCategory(localCat));
          }
        }
      }

      // 3. Self-healing: Pulihkan kategori transaksi jika ada mutasi yang mereferensikannya
      final allTxs = transactions ?? _transactions;
      for (final tx in allTxs) {
        if (tx.type != TransactionType.transfer &&
            tx.categoryName.trim().isNotEmpty) {
          final nameMatch = mergedMap.values.any((c) =>
              c.name.toLowerCase() == tx.categoryName.trim().toLowerCase() &&
              c.type == tx.type);
          if (!nameMatch) {
            final catId = tx.categoryId.isNotEmpty
                ? tx.categoryId
                : 'cat_${DateTime.now().millisecondsSinceEpoch}_${mergedMap.length}';
            final recovered = CategoryModel(
              id: catId,
              name: tx.categoryName.trim(),
              type: tx.type,
              emoji: CategoryModel.fallbackEmojiFor(tx.categoryName.trim()),
              isDefault: false,
            );
            mergedMap[catId] = recovered;
            unawaited(SupabaseSyncService.syncCategory(recovered));
          }
        }
      }

      _categories = mergedMap.values.toList();
    } else {
      // Jika cloud belum memiliki kategori sama sekali, unggah kategori lokal ke cloud
      unawaited(SupabaseSyncService.syncCategories(_categories));
    }
    if (budget != null) _budget = budget;

    if (subscriptions != null && subscriptions.isNotEmpty) {
      final Map<String, SubscriptionModel> mergedSubMap = {};
      for (final cloudSub in subscriptions) {
        mergedSubMap[cloudSub.id] = cloudSub;
      }
      for (final localSub in _subscriptions) {
        final existing = mergedSubMap[localSub.id];
        if (existing == null) {
          mergedSubMap[localSub.id] = localSub;
          unawaited(SupabaseSyncService.syncSubscription(localSub));
        } else if (localSub.lastPaidDate != null &&
            (existing.lastPaidDate == null ||
                localSub.lastPaidDate!.isAfter(existing.lastPaidDate!))) {
          mergedSubMap[localSub.id] =
              existing.copyWith(lastPaidDate: localSub.lastPaidDate);
          unawaited(SupabaseSyncService.syncSubscription(mergedSubMap[localSub.id]!));
        }
      }
      _subscriptions = mergedSubMap.values.toList();
    } else if (_subscriptions.isNotEmpty) {
      unawaited(SupabaseSyncService.syncSubscriptions(_subscriptions));
    }

    _lastCloudSyncTime = DateTime.now();

    // Auto-reconcile wallet balances from transaction history when syncWalletToTransactions is enabled
    reconcileWalletBalances(force: _syncWalletToTransactions);

    // Sync OS reminder schedules with cloud transactions & subscriptions
    unawaited(_rescheduleDailyReminder());
    for (final s in _subscriptions) {
      unawaited(NativeNotificationService.instance.scheduleSubscriptionReminders(s));
    }

    notifyListeners();
    saveData();
  }

  Future<bool> syncWithCloud({bool forceUpload = false}) async {
    if (!SupabaseSyncService.canSync) return false;
    _isSyncingWithCloud = true;
    notifyListeners();

    bool success = false;
    try {
      if (forceUpload) {
        success = await SupabaseSyncService.uploadAllLocalData(this);
      } else {
        success = await SupabaseSyncService.pullCloudData(this);
        if (success && _transactions.isEmpty) {
          await SupabaseSyncService.uploadAllLocalData(this);
        }
      }
      if (success) {
        _lastCloudSyncTime = DateTime.now();
        await saveData();
      }
    } catch (_) {
      success = false;
    } finally {
      _isSyncingWithCloud = false;
      notifyListeners();
    }
    return success;
  }

  // 4.2 Business Rules Execution
  Future<TransactionModel> addTransaction({
    required String title,
    required double amount,
    required TransactionType type,
    required String categoryName,
    required String categoryId,
    required String walletId,
    String? fromWalletId,
    String? toWalletId,
    String note = '',
    DateTime? date,
  }) async {
    String effectiveWalletId = walletId;
    String? effectiveFromId = fromWalletId;
    String? effectiveToId = toWalletId;
    WalletModel? resolvedFromWallet;
    WalletModel? resolvedToWallet;
    WalletModel? resolvedTargetWallet;

    if (type == TransactionType.transfer &&
        fromWalletId != null &&
        toWalletId != null) {
      resolvedFromWallet = _wallets.cast<WalletModel?>().firstWhere(
          (w) => w?.id == fromWalletId,
          orElse: () => _wallets.isNotEmpty ? _wallets.first : null);
      resolvedToWallet = _wallets.cast<WalletModel?>().firstWhere(
          (w) => w?.id == toWalletId,
          orElse: () => _wallets.isNotEmpty ? _wallets.first : null);
      effectiveFromId = resolvedFromWallet?.id ?? fromWalletId;
      effectiveToId = resolvedToWallet?.id ?? toWalletId;
      if (effectiveFromId == effectiveToId) {
        throw ArgumentError('Dompet asal dan tujuan transfer tidak boleh sama.');
      }
      effectiveWalletId = effectiveFromId;
    } else if (type != TransactionType.transfer) {
      resolvedTargetWallet = _wallets.cast<WalletModel?>().firstWhere(
          (w) => w?.id == walletId,
          orElse: () => _wallets.isNotEmpty ? _wallets.first : null);
      effectiveWalletId = resolvedTargetWallet?.id ?? walletId;
    }

    final tx = TransactionModel(
      id: _nextId('tx'),
      title: title.trim().isEmpty ? categoryName : title.trim(),
      amount: amount,
      type: type,
      categoryId: categoryId,
      categoryName: categoryName,
      walletId: effectiveWalletId,
      fromWalletId: effectiveFromId,
      toWalletId: effectiveToId,
      note: note.trim(),
      timestamp: date ?? DateTime.now(),
    );

    // Business Rules:
    if (type == TransactionType.transfer &&
        resolvedFromWallet != null &&
        resolvedToWallet != null) {
      resolvedFromWallet.balance -= amount;
      resolvedToWallet.balance += amount;
    } else if (resolvedTargetWallet != null) {
      if (type == TransactionType.income) {
        resolvedTargetWallet.balance += amount;
      } else if (type == TransactionType.expense) {
        resolvedTargetWallet.balance -= amount;
      }
    }

    _transactions.insert(0, tx);

    final typeText = type == TransactionType.expense
        ? 'Catat Pengeluaran Berhasil'
        : (type == TransactionType.income
            ? 'Catat Pemasukan Berhasil'
            : 'Catat Transfer Berhasil');
    final wName = (resolvedTargetWallet ?? resolvedFromWallet)?.name ?? 'Dompet';
    final desc = type == TransactionType.transfer
        ? 'Transfer ${formatCurrency(amount)} berhasil dicatat.'
        : '${tx.title} sebesar ${formatCurrency(amount)} dicatat ke $wName.';
    addActivityNotification(
      title: typeText,
      message: desc,
      type: type,
      amount: amount,
      timestamp: date ?? DateTime.now(),
    );

    final reminderUpdate = _rescheduleDailyReminder();
    notifyListeners();
    await saveData();
    await reminderUpdate;
    unawaited(() async {
      await SupabaseSyncService.syncSingleTransaction(tx);
      if (type == TransactionType.transfer &&
          fromWalletId != null &&
          toWalletId != null) {
        final fromW = _wallets.cast<WalletModel?>().firstWhere(
            (w) => w?.id == fromWalletId,
            orElse: () => null);
        final toW = _wallets.cast<WalletModel?>().firstWhere(
            (w) => w?.id == toWalletId,
            orElse: () => null);
        if (fromW != null) await SupabaseSyncService.syncWallet(fromW);
        if (toW != null) await SupabaseSyncService.syncWallet(toW);
      } else {
        final w = _wallets.cast<WalletModel?>().firstWhere(
            (w) => w?.id == walletId,
            orElse: () => null);
        if (w != null) {
          await SupabaseSyncService.syncWallet(w);
        }
      }
    }());
    return tx;
  }

  Future<void> deleteTransaction(String txId) async {
    final idx = _transactions.indexWhere((t) => t.id == txId);
    if (idx == -1) return;
    final tx = _transactions[idx];

    // Revert wallet impact
    if (tx.type == TransactionType.transfer &&
        tx.fromWalletId != null &&
        tx.toWalletId != null) {
      final fromW = _wallets
          .cast<WalletModel?>()
          .firstWhere((w) => w?.id == tx.fromWalletId, orElse: () => null);
      final toW = _wallets
          .cast<WalletModel?>()
          .firstWhere((w) => w?.id == tx.toWalletId, orElse: () => null);
      if (fromW != null) fromW.balance += tx.amount;
      if (toW != null) toW.balance -= tx.amount;
    } else {
      final w = _wallets
          .cast<WalletModel?>()
          .firstWhere((w) => w?.id == tx.walletId, orElse: () => null);
      if (w != null) {
        if (tx.type == TransactionType.income) {
          w.balance -= tx.amount;
        } else if (tx.type == TransactionType.expense) {
          w.balance += tx.amount;
        }
      }
    }

    _transactions.removeAt(idx);

    addActivityNotification(
      title: 'Transaksi Dihapus',
      message:
          '${tx.title} sebesar ${formatCurrency(tx.amount)} telah dihapus dari riwayat.',
      type: tx.type,
      amount: tx.amount,
      timestamp: DateTime.now(),
    );

    final reminderUpdate = _rescheduleDailyReminder();
    notifyListeners();
    await saveData();
    await reminderUpdate;
    unawaited(() async {
      await SupabaseSyncService.syncSingleTransaction(tx, isDelete: true);
      if (tx.type == TransactionType.transfer &&
          tx.fromWalletId != null &&
          tx.toWalletId != null) {
        final fromW = _wallets.cast<WalletModel?>().firstWhere(
            (w) => w?.id == tx.fromWalletId,
            orElse: () => null);
        final toW = _wallets.cast<WalletModel?>().firstWhere(
            (w) => w?.id == tx.toWalletId,
            orElse: () => null);
        if (fromW != null) await SupabaseSyncService.syncWallet(fromW);
        if (toW != null) await SupabaseSyncService.syncWallet(toW);
      } else {
        final w = _wallets.cast<WalletModel?>().firstWhere(
            (w) => w?.id == tx.walletId,
            orElse: () => null);
        if (w != null) {
          await SupabaseSyncService.syncWallet(w);
        }
      }
    }());
  }

  Future<void> addWallet({
    required String name,
    required String type,
    double initialBalance = 0.0,
    bool? syncToTransaction,
  }) async {
    final shouldSync =
        (syncToTransaction ?? _syncWalletToTransactions) && initialBalance > 0;
    final wallet = WalletModel(
      id: _nextId('w'),
      name: name.trim(),
      type: type,
      balance: shouldSync ? 0.0 : initialBalance,
    );
    _wallets.add(wallet);
    if (!shouldSync && initialBalance != 0) {
      _manualWalletIds.add(wallet.id);
    }

    if (shouldSync) {
      unawaited(SupabaseSyncService.syncWallet(wallet));
      await addTransaction(
        title: 'Saldo Awal - ${wallet.name}',
        amount: initialBalance,
        type: TransactionType.income,
        categoryName: 'Lainnya',
        categoryId: 'other_inc',
        walletId: wallet.id,
        note: 'Saldo awal akun ${wallet.name}',
        date: DateTime.now(),
      );
    } else {
      notifyListeners();
      await saveData();
      unawaited(SupabaseSyncService.syncWallet(wallet));
    }
  }

  Future<void> updateWallet({
    required String id,
    required String name,
    required String type,
    double? balance,
    bool? syncToTransaction,
  }) async {
    final idx = _wallets.indexWhere((w) => w.id == id);
    if (idx == -1) return;
    _wallets[idx].name = name.trim();
    _wallets[idx].type = type;

    if (balance != null) {
      final oldBal = _wallets[idx].balance;
      final diff = balance - oldBal;
      final shouldSync =
          (syncToTransaction ?? _syncWalletToTransactions) && (diff.abs() > 0.001);

      if (shouldSync) {
        _manualWalletIds.remove(id);
        if (diff > 0) {
          await addTransaction(
            title: 'Penyesuaian Saldo - ${_wallets[idx].name}',
            amount: diff,
            type: TransactionType.income,
            categoryName: 'Lainnya',
            categoryId: 'other_inc',
            walletId: id,
            note:
                'Penyesuaian saldo ${_wallets[idx].name} (+${formatCurrency(diff)})',
            date: DateTime.now(),
          );
        } else {
          await addTransaction(
            title: 'Penyesuaian Saldo - ${_wallets[idx].name}',
            amount: diff.abs(),
            type: TransactionType.expense,
            categoryName: 'Lainnya',
            categoryId: 'other_exp',
            walletId: id,
            note:
                'Penyesuaian saldo ${_wallets[idx].name} (-${formatCurrency(diff.abs())})',
            date: DateTime.now(),
          );
        }
      } else {
        if (diff.abs() > 0.001) {
          _manualWalletIds.add(id);
        }
        _wallets[idx].balance = balance;
        notifyListeners();
        await saveData();
        unawaited(SupabaseSyncService.syncWallet(_wallets[idx]));
      }
    } else {
      notifyListeners();
      await saveData();
      unawaited(SupabaseSyncService.syncWallet(_wallets[idx]));
    }
  }

  Future<void> deleteWallet(String id) async {
    if (_wallets.length <= 1) {
      // Must keep at least 1 wallet
      return;
    }
    final fallbackWallet = _wallets.firstWhere((w) => w.id != id);
    final List<TransactionModel> reassignedTxs = [];

    // Reassign transactions of deleted wallet to fallback wallet
    _transactions = _transactions.map((tx) {
      final changed =
          tx.walletId == id || tx.fromWalletId == id || tx.toWalletId == id;
      if (!changed) return tx;

      final updatedTx = TransactionModel(
        id: tx.id,
        title: tx.title,
        amount: tx.amount,
        type: tx.type,
        categoryId: tx.categoryId,
        categoryName: tx.categoryName,
        walletId: tx.walletId == id ? fallbackWallet.id : tx.walletId,
        fromWalletId: tx.fromWalletId == id ? fallbackWallet.id : tx.fromWalletId,
        toWalletId: tx.toWalletId == id ? fallbackWallet.id : tx.toWalletId,
        note: tx.note,
        timestamp: tx.timestamp,
      );
      reassignedTxs.add(updatedTx);
      return updatedTx;
    }).toList();

    _wallets.removeWhere((w) => w.id == id);
    _manualWalletIds.remove(id);
    reconcileWalletBalances(force: true);
    notifyListeners();
    await saveData();
    unawaited(() async {
      if (reassignedTxs.isNotEmpty) {
        await SupabaseSyncService.syncTransactions(reassignedTxs);
      }
      await SupabaseSyncService.deleteWalletFromCloud(id);
      await SupabaseSyncService.syncWallet(fallbackWallet);
    }());
  }

  // 4.4 Budgeting Updates
  Future<void> updateOverallBudget(double newLimit) async {
    _budget.overallMonthlyLimit = newLimit;
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncBudget(_budget));
  }

  Future<void> deleteOverallBudget() async {
    _budget.overallMonthlyLimit = 0.0;
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncBudget(_budget));
  }

  Future<void> updateCategoryBudget(String category, double limit) async {
    _budget.categoryBudgets[category] = limit;
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncBudget(_budget));
  }

  Future<void> deleteCategoryBudget(String category) async {
    _budget.categoryBudgets.remove(category);
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncBudget(_budget));
  }

  Future<void> updateBudgetResetDay(int day) async {
    _budget.monthlyResetDay = day.clamp(1, 31);
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncBudget(_budget));
  }

  // 4.6 Subscriptions & Recurring Bills
  Future<void> addSubscription({
    required String name,
    required double amount,
    required int billingDay,
    SubscriptionCycle cycle = SubscriptionCycle.monthly,
    required String categoryId,
    required String categoryName,
    required String walletId,
    bool reminderEnabled = true,
    int reminderDaysBefore = 1,
  }) async {
    final sub = SubscriptionModel(
      id: 'sub_${DateTime.now().microsecondsSinceEpoch}_${_subscriptions.length}',
      name: name.trim(),
      amount: amount,
      billingDay: billingDay.clamp(1, 31),
      cycle: cycle,
      categoryId: categoryId,
      categoryName: categoryName,
      walletId: walletId,
      reminderEnabled: reminderEnabled,
      reminderDaysBefore: reminderDaysBefore,
      createdAt: DateTime.now(),
    );
    _subscriptions.add(sub);
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncSubscription(sub));
    unawaited(NativeNotificationService.instance.scheduleSubscriptionReminders(sub));
  }

  Future<void> updateSubscription(SubscriptionModel sub) async {
    final idx = _subscriptions.indexWhere((s) => s.id == sub.id);
    if (idx != -1) {
      _subscriptions[idx] = sub;
      notifyListeners();
      await saveData();
      unawaited(SupabaseSyncService.syncSubscription(sub));
      unawaited(NativeNotificationService.instance.scheduleSubscriptionReminders(sub));
    }
  }

  Future<void> deleteSubscription(String id) async {
    _subscriptions.removeWhere((s) => s.id == id);
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.deleteSubscriptionFromCloud(id));
    unawaited(NativeNotificationService.instance.cancelSubscriptionReminders(id));
  }

  Future<void> paySubscription(
    String id, {
    required String walletId,
    DateTime? date,
  }) async {
    final idx = _subscriptions.indexWhere((s) => s.id == id);
    if (idx == -1) return;
    final sub = _subscriptions[idx];
    final payDate = date ?? DateTime.now();
    if (sub.isPaidInMonth(payDate)) return;

    await addTransaction(
      title: 'Tagihan ${sub.name}',
      amount: sub.amount,
      type: TransactionType.expense,
      categoryName: sub.categoryName,
      categoryId: sub.categoryId,
      walletId: walletId,
      date: payDate,
      note: 'Pembayaran tagihan rutin ${sub.cycle.label.toLowerCase()}',
    );

    final updated = sub.copyWith(lastPaidDate: payDate);
    _subscriptions[idx] = updated;
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncSubscription(updated));
    unawaited(NativeNotificationService.instance.scheduleSubscriptionReminders(updated));
  }

  Future<void> unpaySubscription(String id) async {
    final idx = _subscriptions.indexWhere((s) => s.id == id);
    if (idx == -1) return;
    final sub = _subscriptions[idx];

    // Rollback the recorded expense transaction & wallet deduction if present
    final expectedTitle = 'Tagihan ${sub.name}';
    final paidDate = sub.lastPaidDate;
    final matchingTx = _transactions.cast<TransactionModel?>().firstWhere(
      (tx) {
        if (tx == null ||
            tx.type != TransactionType.expense ||
            tx.title != expectedTitle ||
            (tx.amount - sub.amount).abs() > 0.01) {
          return false;
        }
        if (paidDate != null) {
          final l1 = tx.timestamp.toLocal();
          final l2 = paidDate.toLocal();
          return l1.year == l2.year && l1.month == l2.month && l1.day == l2.day;
        }
        return true;
      },
      orElse: () => null,
    );
    if (matchingTx != null) {
      await deleteTransaction(matchingTx.id);
    }

    final updated = sub.copyWith(clearLastPaidDate: true);
    _subscriptions[idx] = updated;
    notifyListeners();
    await saveData();
    unawaited(SupabaseSyncService.syncSubscription(updated));
    unawaited(NativeNotificationService.instance.scheduleSubscriptionReminders(updated));
  }

  // Formatting helpers
  static String formatRupiah(num amount) {
    final formatter =
        NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    return formatter.format(amount.round());
  }

  String formatCurrency(double amount) {
    if (_currency == 'IDR') {
      final formatter = NumberFormat.currency(
          locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
      return formatter.format(amount.round());
    }
    final formatter =
        NumberFormat.currency(locale: 'en_US', symbol: '\$', decimalDigits: 2);
    return formatter.format(amount);
  }
}
