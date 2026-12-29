import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:money_tracker/models/category_model.dart';
import 'package:money_tracker/models/transaction_model.dart';
import 'package:money_tracker/providers/transaction_provider.dart';
import 'package:money_tracker/screens/settings_screen.dart';
import 'package:money_tracker/screens/recording_streak_screen.dart';
import 'package:money_tracker/screens/dashboard_screen.dart';
import 'package:money_tracker/screens/notifications_center_screen.dart';
import 'package:money_tracker/widgets/nested_card.dart';

Widget buildTestApp(Widget child, TransactionProvider provider) {
  return ChangeNotifierProvider<TransactionProvider>.value(
    value: provider,
    child: MaterialApp(
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() => initializeDateFormatting('id_ID'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Recording Streak Calculation Tests', () {
    test('Zero transactions has 0 streak', () {
      final provider = TransactionProvider();
      expect(provider.recordingStreak, equals(0));
    });

    test('Transaction today gives 1 streak', () async {
      final provider = TransactionProvider();
      await provider.addTransaction(
        title: 'Kopi Pagi',
        amount: 20000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: DateTime.now(),
      );
      expect(provider.recordingStreak, equals(1));
    });

    test('Transaction yesterday only gives 1 active streak', () async {
      final provider = TransactionProvider();
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await provider.addTransaction(
        title: 'Makan Malam Kemarin',
        amount: 35000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: yesterday,
      );
      expect(provider.recordingStreak, equals(1));
    });

    test(
        'Consecutive transactions today, yesterday, and 2 days ago give 3 streak',
        () async {
      final provider = TransactionProvider();
      final now = DateTime.now();

      await provider.addTransaction(
        title: 'Hari Ini',
        amount: 15000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: now,
      );

      await provider.addTransaction(
        title: 'Kemarin',
        amount: 25000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: now.subtract(const Duration(days: 1)),
      );

      await provider.addTransaction(
        title: '2 Hari Lalu',
        amount: 40000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: now.subtract(const Duration(days: 2)),
      );

      expect(provider.recordingStreak, equals(3));
    });

    test('Transaction 2 days ago without yesterday breaks streak to 0',
        () async {
      final provider = TransactionProvider();
      final now = DateTime.now();

      await provider.addTransaction(
        title: '2 Hari Lalu Saja',
        amount: 50000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: now.subtract(const Duration(days: 2)),
      );

      expect(provider.recordingStreak, equals(0));
    });

    test('Multiple transactions on the same day count as single day in streak',
        () async {
      final provider = TransactionProvider();
      final now = DateTime.now();

      await provider.addTransaction(
        title: 'Sarapan',
        amount: 10000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: now,
      );

      await provider.addTransaction(
        title: 'Makan Siang',
        amount: 25000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: now,
      );

      await provider.addTransaction(
        title: 'Makan Malam',
        amount: 30000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: now,
      );

      expect(provider.recordingStreak, equals(1));
    });
  });

  test('Streak details distinguish the current run from the best run',
      () async {
    final provider = TransactionProvider();
    addTearDown(provider.dispose);
    final now = DateTime(2026, 12, 22, 12);
    for (final day in [15, 16, 17, 21, 21, 23]) {
      await provider.addTransaction(
        title: 'Belanja',
        amount: 10000,
        type: TransactionType.expense,
        categoryName: 'Belanja',
        categoryId: 'belanja',
        walletId: 'w_bank',
        date: DateTime(2026, 12, day, 12),
      );
    }

    final streak = provider.recordingStreakDetails(now: now);
    expect(streak.current, 1);
    expect(streak.best, 3);
    expect(streak.startedOn, DateTime.utc(2026, 12, 21));
    expect(streak.recordedDays, hasLength(4));

    for (final transaction in provider.transactions.toList()) {
      if (transaction.timestamp.toLocal().day == 21) {
        await provider.deleteTransaction(transaction.id);
      }
    }
    expect(provider.recordingStreakDetails(now: now).current, 0);
    expect(provider.recordingStreakDetails(now: now).best, 3);
  });

  test('The bundled flame has the supplied two-second composition', () async {
    final data = await rootBundle.load('assets/animations/streak_flame.json');
    final composition = await LottieComposition.fromByteData(data);
    expect(composition.duration, const Duration(seconds: 2));
    expect(composition.warnings, isEmpty);
  });

  testWidgets('Hero plays Lottie once and respects reduced motion',
      (tester) async {
    final provider = TransactionProvider();
    addTearDown(provider.dispose);
    await provider.addTransaction(
      title: 'Kopi',
      amount: 10000,
      type: TransactionType.expense,
      categoryName: 'Belanja',
      categoryId: 'belanja',
      walletId: 'w_bank',
      date: DateTime.now(),
    );
    Widget screen(bool reduceMotion) => buildTestApp(
          MediaQuery(
            data: const MediaQueryData()
                .copyWith(disableAnimations: reduceMotion),
            child: const RecordingStreakScreen(),
          ),
          provider,
        );
    LottieBuilder heroFlame() => tester
        .widgetList<LottieBuilder>(
          find.byType(LottieBuilder),
        )
        .first;

    await tester.pumpWidget(screen(false));
    expect(heroFlame().animate, isTrue);
    expect(heroFlame().repeat, isFalse);
    expect(find.text('Sudah mencatat hari ini'), findsOneWidget);

    await tester.pumpWidget(screen(true));
    expect(heroFlame().animate, isFalse);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'Dashboard streak and notifications open independently in $brightness',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final provider = TransactionProvider();
      addTearDown(provider.dispose);
      await provider.continueAsGuest(
        name: 'Pengguna Yotro dengan Nama Lengkap yang Sangat Panjang',
      );
      await provider.addTransaction(
        title: 'Kopi',
        amount: 10000,
        type: TransactionType.expense,
        categoryName: 'Belanja',
        categoryId: 'belanja',
        walletId: 'w_bank',
        date: DateTime.now(),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<TransactionProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: const DashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final streak = find.text('1 Hari');
      expect(tester.widget<Text>(streak).style?.fontSize, 12);
      final bell = find.byIcon(Icons.notifications_none_rounded);
      expect(tester.getCenter(streak).dx, lessThan(tester.getCenter(bell).dx));
      await tester.tap(streak);
      await tester.pumpAndSettle();
      expect(find.text('Streak Pencatatan'), findsOneWidget);
      expect(tester.getCenter(find.text('Streak Pencatatan')).dx,
          closeTo(160, .1));
      expect(find.text('Minggu ini'), findsOneWidget);
      expect(
          tester
              .widgetList<NestedCard>(find.byType(NestedCard))
              .map((card) => card.title),
          containsAll(['Minggu ini', 'Target streak']));
      expect(find.text('6 hari lagi menuju 7 hari'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(bell);
      await tester.pumpAndSettle();
      expect(find.byType(NotificationsCenterScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('SettingsScreen Profile Streak Widget Tests', () {
    testWidgets('Renders Streak bar with fire emoji and eliminates mini stats',
        (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final provider = TransactionProvider();
      await provider.addTransaction(
        title: 'Makan Siang',
        amount: 20000,
        type: TransactionType.expense,
        categoryName: 'Makanan & Minuman',
        categoryId: 'makanan_minuman',
        walletId: 'w_bank',
        date: DateTime.now(),
      );

      await tester.pumpWidget(buildTestApp(const SettingsScreen(), provider));
      await tester.pumpAndSettle();

      // Verify Anti-Slop Minimal Streak Row with clean vector icon
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
      expect(find.text('Streak Pencatatan'), findsOneWidget);
      expect(find.text('1 Hari'), findsOneWidget);

      // Verify redundant badges and cheerleader text are absent
      expect(find.text('Streak 🔥'), findsNothing);
      expect(find.textContaining('Hebat!'), findsNothing);

      // Verify mini stats are removed
      expect(find.text('catatan'), findsNothing);
      expect(find.text('rekening'), findsNothing);
      expect(find.text('keluar'), findsNothing);
    });
  });
}
