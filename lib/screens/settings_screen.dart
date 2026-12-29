import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/transaction_provider.dart';
import '../config/app_capabilities.dart';
import '../services/supabase_auth_service.dart';
import '../services/backup_storage_service.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/nested_card.dart';
import '../widgets/modal_card_sheet.dart';
import '../widgets/notification_permission_sheet.dart';
import '../widgets/ambient_top_glow.dart';
import 'manage_categories_screen.dart';
import 'display_preferences_screen.dart';
import 'onboarding_profile_screen.dart';
import 'auth_screen.dart';
import '../models/changelog_model.dart';
import '../services/app_update_service.dart';

class SettingsScreen extends StatelessWidget {
  final ScrollController? scrollController;

  const SettingsScreen({super.key, this.scrollController});

  static const _background = Color(0xFF1C2229);
  static const _cyan = Color(0xFF55C7FF);
  static const _danger = Color(0xFFE05362);
  static const _warning = Color(0xFFE58B29);

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? _background : const Color(0xFFF4F5F7);

    return Scaffold(
      backgroundColor: backgroundColor,
      body: Stack(
        children: [
          if (isDark) const AmbientTopGlow(),
          SafeArea(
            bottom: false,
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 124),
              children: [
                _buildHeader(isDark),
                const SizedBox(height: 14),
                NestedCard(
                  title: 'Profil Pengguna',
                  action: 'Ubah Profil',
                  onActionTap: () => _showEditProfileSheet(context, provider),
                  innerPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: _buildProfileCard(context, provider, isDark),
                ),
                const SizedBox(height: 12),
                NestedCard(
                  title: 'Preferensi Finansial & Tampilan',
                  innerPadding: const EdgeInsets.symmetric(vertical: 2),
                  child: _buildFinancialPreferences(context, provider, isDark),
                ),
                const SizedBox(height: 12),
                NestedCard(
                  title: 'Notifikasi & Pengingat',
                  innerPadding: const EdgeInsets.symmetric(vertical: 2),
                  child: _buildNotificationsAndReminders(context, provider, isDark),
                ),
                const SizedBox(height: 12),
                NestedCard(
                  title: 'Sinkronisasi Cloud',
                  action: SupabaseAuthService.isAuthenticated ? 'Terhubung' : 'Offline',
                  innerPadding: const EdgeInsets.symmetric(vertical: 2),
                  child: _buildSupabaseCloudCard(context, provider, isDark),
                ),
                const SizedBox(height: 12),
                NestedCard(
                  title: 'Cadangan & Pemulihan Data',
                  action: 'JSON Backup',
                  innerPadding: const EdgeInsets.symmetric(vertical: 2),
                  child: _buildBackupRestore(context, provider, isDark),
                ),
                const SizedBox(height: 12),
                NestedCard(
                  title: 'Zona Bahaya',
                  innerPadding: const EdgeInsets.symmetric(vertical: 2),
                  child: _buildDangerZone(context, provider, isDark),
                ),
                const SizedBox(height: 12),
                NestedCard(
                  title: 'Tentang Aplikasi',
                  innerPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: _buildAboutSystem(context, isDark),
                ),
                const SizedBox(height: 18),
                _buildLogoutSection(context, provider, isDark),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    return Text(
      'Profil & Pengaturan',
      style: GoogleFonts.interTight(
        color: isDark ? Colors.white : const Color(0xFF0F172A),
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
    );
  }

  Widget _buildProfileCard(
      BuildContext context, TransactionProvider provider, bool isDark) {
    final initials = provider.userName.trim().isNotEmpty
        ? provider.userName
            .trim()
            .split(' ')
            .map((e) => e.isNotEmpty ? e[0] : '')
            .take(2)
            .join()
            .toUpperCase()
        : 'MT';
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final dividerColor =
        isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFE2E8F0);

    return Column(
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF02539A), Color(0xFF01417A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                    color: Colors.white.withOpacity(0.12), width: 1.5),
              ),
              alignment: Alignment.center,
              child: Text(
                initials,
                style: GoogleFonts.interTight(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    provider.userName,
                    style: GoogleFonts.interTight(
                      color: textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Builder(
                    builder: (_) {
                      final cloudEmail = SupabaseAuthService.userEmail;
                      final subtitleItems = [
                        if (cloudEmail != null && cloudEmail.trim().isNotEmpty) cloudEmail.trim(),
                        if (provider.userPhone.trim().isNotEmpty) provider.userPhone.trim(),
                      ];
                      final subtitle = subtitleItems.isNotEmpty
                          ? subtitleItems.join(' · ')
                          : (provider.isGuestMode ? 'Mode Tamu (100% Lokal)' : 'Personal Account');
                      return Text(
                        subtitle,
                        style: GoogleFonts.manrope(
                          color: mutedColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            if (kIsWeb)
              InkWell(
                onTap: () => _confirmWebLogout(context, provider),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE05362).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFFE05362).withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.logout_rounded, size: 14, color: Color(0xFFE05362)),
                      const SizedBox(width: 4),
                      Text(
                        'Keluar',
                        style: GoogleFonts.manrope(
                          color: const Color(0xFFE05362),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Container(
            height: 1,
            color: dividerColor,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 16,
                color: isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706),
              ),
              const SizedBox(width: 8),
              Text(
                'Streak Pencatatan',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Text(
                '${provider.recordingStreak} Hari',
                style: GoogleFonts.interTight(
                  color: textColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getThemeLabel(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return 'Sistem';
      case ThemeMode.light:
        return 'Light Mode';
      case ThemeMode.dark:
        return 'Dark Mode';
    }
  }

  IconData _getThemeIcon(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.system:
        return Icons.brightness_auto_rounded;
      case ThemeMode.light:
        return Icons.light_mode_rounded;
      case ThemeMode.dark:
        return Icons.dark_mode_rounded;
    }
  }

  void _showThemeModeSheet(BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor =
        isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A);

    _showModalCardSheet(
      context: context,
      title: 'Mode Tampilan',
      titleIcon: Icons.palette_outlined,
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          Widget buildOption({
            required ThemeMode mode,
            required String title,
            required IconData icon,
          }) {
            final isSelected = provider.themeMode == mode;

            return InkWell(
              onTap: () {
                provider.setThemeMode(mode);
                Navigator.pop(ctx);
              },
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                          ? const Color(0xFF55C7FF).withOpacity(0.08)
                          : const Color(0xFF02539A).withOpacity(0.06))
                      : (isDark
                          ? Colors.white.withOpacity(0.03)
                          : const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? accentColor
                        : (isDark
                            ? Colors.white.withOpacity(0.06)
                            : const Color(0xFFE2E8F0)),
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? accentColor.withOpacity(0.18)
                            : (isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        icon,
                        size: 18,
                        color: isSelected
                            ? accentColor
                            : (isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B)),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.interTight(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? accentColor : Colors.transparent,
                        border: Border.all(
                          color: isSelected
                              ? accentColor
                              : (isDark ? const Color(0xFF677B92) : const Color(0xFF94A3B8)),
                          width: 1.5,
                        ),
                      ),
                      child: isSelected
                          ? const Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            );
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              buildOption(
                mode: ThemeMode.system,
                title: 'Sistem',
                icon: Icons.brightness_auto_rounded,
              ),
              buildOption(
                mode: ThemeMode.light,
                title: 'Light Mode',
                icon: Icons.light_mode_rounded,
              ),
              buildOption(
                mode: ThemeMode.dark,
                title: 'Dark Mode',
                icon: Icons.dark_mode_rounded,
              ),
              const SizedBox(height: 6),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFinancialPreferences(
      BuildContext context, TransactionProvider provider, bool isDark) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFCBD5E1);
    final chipBg =
        isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFF1F5F9);

    return Column(
      children: [
        _buildSettingRow(
          context: context,
          icon: _getThemeIcon(provider.themeMode),
          title: 'Mode Tampilan',
          subtitle: _getThemeLabel(provider.themeMode),
          onTap: () => _showThemeModeSheet(context, provider),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _getThemeLabel(provider.themeMode),
                style: GoogleFonts.manrope(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: mutedColor,
              ),
            ],
          ),
        ),
        _buildDivider(context),
        _buildSettingRow(
          context: context,
          icon: Icons.currency_exchange_rounded,
          title: 'Mata Uang',
          subtitle: 'Format penulisan angka finansial',
          onTap: () => _showCurrencyPickerSheet(context, provider),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: chipBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: borderColor),
                ),
                child: Center(
                  child: Text(
                    provider.currency == 'IDR' ? '🇮🇩 IDR' : '🇺🇸 USD',
                    style: GoogleFonts.interTight(
                      color: textColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
            ],
          ),
        ),
        _buildDivider(context),
        _buildSettingRow(
          context: context,
          icon: Icons.dashboard_customize_outlined,
          title: 'Preferensi Tampilan',
          subtitle: provider.dashboardViewMode.label,
          onTap: () => _showDisplayPreferencesSheet(context, provider),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: chipBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: borderColor),
                ),
                child: Center(
                  child: Text(
                    provider.dashboardViewMode.shortLabel,
                    style: GoogleFonts.interTight(
                      color: textColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
            ],
          ),
        ),
        _buildDivider(context),
        _buildSettingRow(
          context: context,
          icon: Icons.event_repeat_rounded,
          title: 'Siklus Reset Anggaran',
          subtitle: 'Tiap tgl ${provider.budget.monthlyResetDay} · Periode ${provider.currentBudgetCycleLabel}',
          onTap: () => _showBudgetResetDaySheet(context, provider),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: chipBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: borderColor),
                ),
                child: Center(
                  child: Text(
                    'Tgl ${provider.budget.monthlyResetDay}',
                    style: GoogleFonts.interTight(
                      color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
            ],
          ),
        ),
        _buildDivider(context),
        _buildSettingRow(
          context: context,
          icon: Icons.category_outlined,
          title: 'Kelola Kategori',
          subtitle: 'Atur kategori pengeluaran dan pemasukan',
          onTap: () => Navigator.push(
            context,
            ManageCategoriesScreen.route(),
          ).then((_) {
            if (scrollController?.hasClients ?? false) {
              scrollController!.jumpTo(0.0);
            }
          }),
          trailing:
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
        ),
      ],
    );
  }

  Widget _buildNotificationsAndReminders(
      BuildContext context, TransactionProvider provider, bool isDark) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFCBD5E1);
    final chipBg =
        isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFF1F5F9);

    return Column(
      children: [
        _buildSettingRow(
          context: context,
          icon: Icons.shield_outlined,
          title: 'Izin Notifikasi Sistem',
          subtitle: provider.hasNotificationPermission
              ? 'Diizinkan · Notifikasi lokal aktif'
              : 'Belum diizinkan · Ketuk untuk aktivasi',
          onTap: () {
            if (!provider.hasNotificationPermission) {
              showNotificationPermissionSheet(
                context: context,
                featureTitle: 'Layanan Notifikasi',
                onGranted: () {},
              );
            }
          },
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: provider.hasNotificationPermission
                  ? const Color(0xFF39D98A).withOpacity(0.14)
                  : const Color(0xFFE58B29).withOpacity(0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: provider.hasNotificationPermission
                    ? const Color(0xFF39D98A).withOpacity(0.3)
                    : const Color(0xFFE58B29).withOpacity(0.3),
              ),
            ),
            child: Text(
              provider.hasNotificationPermission ? 'Diizinkan' : 'Belum Aktif',
              style: GoogleFonts.interTight(
                color: provider.hasNotificationPermission
                    ? const Color(0xFF39D98A)
                    : const Color(0xFFE58B29),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        _buildDivider(context),
        _buildSettingRow(
          context: context,
          icon: Icons.alarm_rounded,
          title: 'Pengingat Transaksi Harian',
          subtitle: provider.isDailyReminderEnabled
              ? 'Aktif · ${provider.dailyReminderTimes.join(", ")}'
              : 'Ingatkan jika belum ada transaksi hari ini',
          trailing: Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: isDark ? const Color(0xFF8CA7C5) : const Color(0xFF64748B),
          ),
          onTap: () => _showDailyReminderSheet(context, provider),
        ),
        if (kIsWeb) ...[
          _buildDivider(context),
          _buildSettingRow(
            context: context,
            icon: Icons.notifications_active_outlined,
            title: 'Tes Notifikasi HP',
            subtitle: 'Kirim notifikasi uji coba langsung ke status bar HP Anda',
            onTap: () async {
              await provider.sendTestPushNotification();
              if (context.mounted) {
                AppSnackBar.show(
                  context,
                  'Notifikasi tes berhasil dikirim ke status bar HP.',
                  type: SnackBarType.success,
                );
              }
            },
            trailing: Icon(Icons.send_rounded,
                size: 16, color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A)),
          ),
        ],
      ],
    );
  }

  void _showDailyReminderSheet(
      BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final itemBg = isDark ? const Color(0xFF131A26) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0);

    bool isEnabled = provider.isDailyReminderEnabled;
    final List<String> alarms = List<String>.from(
      provider.dailyReminderTimes.isNotEmpty
          ? provider.dailyReminderTimes
          : ['18:00', '21:00'],
    );

    _showModalCardSheet(
      context: context,
      title: 'Pengingat Transaksi Harian',
      titleIcon: Icons.alarm_rounded,
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Atur jam notifikasi otomatis untuk mengingatkan Anda mencatat transaksi harian.',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 14),
              // Master Switch Card
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: itemBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Status Pengingat',
                            style: GoogleFonts.interTight(
                              color: textColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isEnabled
                                ? 'Notifikasi aktif pada jam yang ditentukan'
                                : 'Pengingat nonaktif',
                            style: GoogleFonts.manrope(
                              color: isEnabled
                                  ? const Color(0xFF39D98A)
                                  : mutedColor,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: isEnabled,
                      activeThumbColor: Colors.white,
                      activeTrackColor: const Color(0xFF02539A),
                      inactiveThumbColor: isDark ? const Color(0xFF8EA4BE) : const Color(0xFF94A3B8),
                      inactiveTrackColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                      onChanged: (val) {
                        setSheetState(() {
                          isEnabled = val;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (isEnabled) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Daftar Waktu Alarm (${alarms.length})',
                        style: GoogleFonts.manrope(
                          color: mutedColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () async {
                        final picked = await showTimePicker(
                           context: context,
                          initialTime: const TimeOfDay(hour: 20, minute: 0),
                        );
                        if (picked != null) {
                          final h = picked.hour.toString().padLeft(2, '0');
                          final m = picked.minute.toString().padLeft(2, '0');
                          final timeStr = '$h:$m';
                          if (!alarms.contains(timeStr)) {
                            alarms.add(timeStr);
                            alarms.sort();
                            setSheetState(() {});
                          }
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_rounded,
                                size: 14, color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A)),
                            const SizedBox(width: 2),
                            Text(
                              'Tambah Jam',
                              style: GoogleFonts.manrope(
                                color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Column(
                  children: alarms.map((time) {
                    final parts = time.split(':');
                    final initH = int.tryParse(parts[0]) ?? 18;
                    final initM = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: itemBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: InkWell(
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(hour: initH, minute: initM),
                          );
                          if (picked != null) {
                            final h = picked.hour.toString().padLeft(2, '0');
                            final m = picked.minute.toString().padLeft(2, '0');
                            final newTime = '$h:$m';
                            final idx = alarms.indexOf(time);
                            if (idx != -1) {
                              alarms[idx] = newTime;
                              alarms.sort();
                              setSheetState(() {});
                            }
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: (isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A)).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.schedule_rounded,
                                  size: 15,
                                  color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          time,
                                          style: GoogleFonts.interTight(
                                            color: textColor,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.edit_outlined,
                                          size: 13,
                                          color: mutedColor.withOpacity(0.6),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      'Ketuk untuk ubah jam pengingat',
                                      style: GoogleFonts.manrope(
                                        color: mutedColor,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (alarms.length > 1)
                                IconButton(
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: const Color(0xFFFF6B7A).withOpacity(0.8),
                                  ),
                                  onPressed: () {
                                    alarms.remove(time);
                                    setSheetState(() {});
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 6),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF02539A),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    if (isEnabled && !provider.hasNotificationPermission) {
                      showNotificationPermissionSheet(
                        context: context,
                        featureTitle: 'Pengingat Transaksi Harian',
                        onGranted: () {
                          provider.setDailyReminderTimes(alarms);
                          provider.toggleDailyReminder(true);
                        },
                      );
                    } else {
                      provider.setDailyReminderTimes(alarms);
                      provider.toggleDailyReminder(isEnabled);
                    }
                    Navigator.pop(ctx);
                    AppSnackBar.show(
                      context,
                      'Pengaturan pengingat harian berhasil disimpan.',
                      type: SnackBarType.success,
                    );
                  },
                  child: Text(
                    'Simpan Pengingat',
                    style: GoogleFonts.manrope(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBackupRestore(
      BuildContext context, TransactionProvider provider, bool isDark) {
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);

    return Column(
      children: [
        _buildSettingRow(
          context: context,
          icon: Icons.file_download_outlined,
          title: 'Ekspor Cadangan (Backup JSON)',
          subtitle: 'Unduh berkas cadangan data keuangan (.json)',
          onTap: () => _showExportSheet(context, provider),
          trailing:
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
        ),
        _buildDivider(context),
        _buildSettingRow(
          context: context,
          icon: Icons.settings_backup_restore_rounded,
          title: 'Pulihkan Data (Restore JSON)',
          subtitle: 'Unggah berkas atau tempel JSON untuk pemulihan',
          onTap: () => _showRestoreSheet(context, provider),
          trailing:
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
        ),
      ],
    );
  }

  Widget _buildDangerZone(
      BuildContext context, TransactionProvider provider, bool isDark) {
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);

    return Column(
      children: [
        _buildSettingRow(
          context: context,
          icon: Icons.delete_sweep_rounded,
          iconColor: _danger,
          iconBg: _danger.withOpacity(0.14),
          title: 'Kosongkan Riwayat Transaksi',
          subtitle: 'Hapus seluruh catatan mutasi dan reset saldo ke nol',
          onTap: () => _showClearTransactionsSheet(context, provider),
          trailing:
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
        ),
        _buildDivider(context),
        _buildSettingRow(
          context: context,
          icon: Icons.person_remove_rounded,
          iconColor: _danger,
          iconBg: _danger.withOpacity(0.14),
          title: 'Hapus Akun Pengguna',
          subtitle: 'Hapus akun Yotro dan bersihkan seluruh data lokal secara permanen',
          onTap: () => _showDeleteAccountSheet(context, provider),
          trailing:
              Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
        ),
        if (kIsWeb) ...[
          _buildDivider(context),
          _buildSettingRow(
            context: context,
            icon: Icons.restart_alt_rounded,
            iconColor: _warning,
            iconBg: _warning.withOpacity(0.14),
            title: 'Reset ke Data Bawaan',
            subtitle: 'Kembalikan saldo dan transaksi simulasi awal',
            onTap: () => _showResetDefaultSheet(context, provider),
            trailing:
                Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
          ),
          _buildDivider(context),
          _buildSettingRow(
            context: context,
            icon: Icons.logout_rounded,
            iconColor: _danger,
            iconBg: _danger.withOpacity(0.14),
            title: 'Keluar & Uji Onboarding (Mode Web)',
            subtitle: 'Reset status onboarding untuk mencoba alur multi-step baru',
            onTap: () => _confirmWebLogout(context, provider),
            trailing: Icon(Icons.chevron_right_rounded, color: mutedColor, size: 20),
          ),
        ],
      ],
    );
  }

  void _confirmWebLogout(BuildContext context, TransactionProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131A26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Uji Alur Onboarding',
          style: GoogleFonts.interTight(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Keluar dari sesi saat ini untuk mencoba 4 tahapan onboarding baru (Profil, Tema & Tampilan, Dompet, dan Kategori)?',
          style: GoogleFonts.manrope(color: const Color(0xFF8EA4BE), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: GoogleFonts.manrope(color: const Color(0xFF8EA4BE))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE05362),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await provider.logout();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const OnboardingProfileScreen()),
                  (route) => false,
                );
              }
            },
            child: Text('Keluar & Uji', style: GoogleFonts.manrope(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutSystem(BuildContext context, bool isDark) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final iconBg = isDark ? const Color(0xFF16202D) : const Color(0xFFE2E8F0);
    final cardBg =
        isDark ? Colors.white.withOpacity(0.03) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFE2E8F0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.asset(
                'assets/images/logo.png',
                width: 38,
                height: 38,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Yotro',
                    style: GoogleFonts.interTight(
                      color: textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  FutureBuilder<String>(
                    future: AppUpdateService.getCurrentVersion(),
                    initialData: ChangelogData.currentVersion,
                    builder: (context, snapshot) {
                      final version = snapshot.data ?? ChangelogData.currentVersion;
                      return Text(
                        'Versi $version',
                        style: GoogleFonts.manrope(
                          color: mutedColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? Colors.white.withOpacity(0.07) : const Color(0xFFE2E8F0),
            ),
          ),
          child: Column(
            children: [
              InkWell(
                onTap: () => AppUpdateService.checkForUpdate(context, manualTrigger: true),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(
                    children: [
                      Icon(
                        Icons.system_update_rounded,
                        size: 18,
                        color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Periksa Pembaruan',
                              style: GoogleFonts.manrope(
                                color: textColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            FutureBuilder<String>(
                              future: AppUpdateService.getCurrentVersion(),
                              initialData: ChangelogData.currentVersion,
                              builder: (context, snapshot) {
                                final version = snapshot.data ?? ChangelogData.currentVersion;
                                return Text(
                                  'Versi terpasang v$version',
                                  style: GoogleFonts.manrope(
                                    color: mutedColor,
                                    fontSize: 11,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: mutedColor,
                      ),
                    ],
                  ),
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFE2E8F0),
              ),
              InkWell(
                onTap: () => _showChangelogSheet(context),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 18,
                        color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Catatan Rilis (Changelog)',
                              style: GoogleFonts.manrope(
                                color: textColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Riwayat pembaruan dan catatan tiap versi',
                              style: GoogleFonts.manrope(
                                color: mutedColor,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: mutedColor,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (kIsWeb) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: () {
                BackupStorageService.downloadApk();
                AppSnackBar.show(
                  context,
                  'Mengunduh berkas yotro-app.apk...',
                  type: SnackBarType.info,
                );
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                'Unduh APK Android (v${ChangelogData.currentVersion})',
                style: GoogleFonts.manrope(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF02539A),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showChangelogSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor = isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF131A26) : const Color(0xFFF8FAFC);
    final borderColor = isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFCBD5E1);

    _showModalCardSheet(
      context: context,
      title: 'Catatan Rilis (Changelog)',
      titleIcon: Icons.history_rounded,
      titleIconColor: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Riwayat fitur baru, perbaikan, dan pembaruan sistem aplikasi Yotro.',
            style: GoogleFonts.manrope(
              color: mutedColor,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const BouncingScrollPhysics(),
              itemCount: ChangelogData.history.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (ctx, index) {
                final item = ChangelogData.history[index];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: item.isCurrent
                          ? (isDark ? const Color(0xFF55C7FF).withOpacity(0.3) : const Color(0xFF02539A).withOpacity(0.3))
                          : borderColor,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'v${item.version}',
                                  style: GoogleFonts.interTight(
                                    color: textColor,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (item.isCurrent)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withOpacity(0.14),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: const Color(0xFF10B981).withOpacity(0.3),
                                      ),
                                    ),
                                    child: Text(
                                      'Versi Terpasang',
                                      style: GoogleFonts.manrope(
                                        color: const Color(0xFF10B981),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.date,
                            style: GoogleFonts.manrope(
                              color: mutedColor,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        style: GoogleFonts.manrope(
                          color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...item.features.map(
                        (f) => Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 5,
                                height: 5,
                                margin: const EdgeInsets.only(top: 6, right: 8),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  f,
                                  style: GoogleFonts.manrope(
                                    color: textColor.withOpacity(0.9),
                                    fontSize: 11.5,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupabaseCloudCard(
      BuildContext context, TransactionProvider provider, bool isDark) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final isAuthenticated = SupabaseAuthService.isAuthenticated;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark ? const Color(0xFF131A26) : const Color(0xFFF1F5F9),
                  border: Border.all(
                    color: isAuthenticated
                        ? const Color(0xFF10B981).withOpacity(0.4)
                        : (isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFCBD5E1)),
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  isAuthenticated ? Icons.cloud_done_rounded : Icons.cloud_outlined,
                  color: isAuthenticated
                      ? const Color(0xFF10B981)
                      : (isDark ? _cyan : const Color(0xFF0284C7)),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAuthenticated
                          ? (SupabaseAuthService.userEmail ?? 'Akun Cloud Terhubung')
                          : 'Mode Offline (Lokal)',
                      style: GoogleFonts.manrope(
                        color: textColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isAuthenticated
                          ? (provider.lastCloudSyncTime != null
                              ? 'Sinkron: ${DateFormat('d MMM, HH:mm').format(provider.lastCloudSyncTime!)}'
                              : 'Terhubung ke cloud')
                          : 'Data tersimpan di perangkat ini',
                      style: GoogleFonts.manrope(
                        color: mutedColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!isAuthenticated) ...[
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () async {
                  final result = await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AuthScreen(fromSettings: true),
                    ),
                  );
                  if (result == true && context.mounted) {
                    AppSnackBar.show(
                      context,
                      'Berhasil terhubung ke Akun Cloud!',
                      type: SnackBarType.success,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                  foregroundColor: isDark ? const Color(0xFF09101C) : Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.cloud_sync_outlined, size: 18),
                label: Text(
                  'Masuk / Hubungkan Akun',
                  style: GoogleFonts.manrope(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 42,
              child: OutlinedButton(
                onPressed: () async {
                  try {
                    await SupabaseAuthService.signInWithGoogle();
                  } catch (e) {
                    if (context.mounted) {
                      AppSnackBar.show(
                        context,
                        'Gagal login Google: $e',
                        type: SnackBarType.danger,
                      );
                    }
                  }
                },
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: isDark ? Colors.white.withOpacity(0.12) : const Color(0xFFCBD5E1),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/google_logo.png',
                      width: 18,
                      height: 18,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Masuk dengan Google',
                      style: GoogleFonts.manrope(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            SizedBox(
              height: 44,
              child: ElevatedButton.icon(
                onPressed: provider.isSyncingWithCloud
                    ? null
                    : () async {
                        final ok = await provider.syncWithCloud();
                        if (context.mounted) {
                          AppSnackBar.show(
                            context,
                            ok
                                ? 'Data berhasil disinkronkan ke Cloud'
                                : 'Gagal sinkronisasi data cloud',
                            type: ok
                                ? SnackBarType.success
                                : SnackBarType.danger,
                          );
                        }
                      },
                icon: provider.isSyncingWithCloud
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.sync_rounded, size: 16),
                label: Text(
                  provider.isSyncingWithCloud
                      ? 'Menyinkronkan...'
                      : 'Sinkronkan Sekarang',
                  style: GoogleFonts.manrope(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF02539A),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white.withOpacity(0.07) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                children: [
                  InkWell(
                    onTap: () => _showChangePasswordSheet(context),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ganti Kata Sandi',
                                  style: GoogleFonts.manrope(
                                    color: textColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Perbarui kata sandi akun cloud Anda',
                                  style: GoogleFonts.manrope(
                                    color: mutedColor,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: mutedColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFE2E8F0),
                  ),
                  InkWell(
                    onTap: () => _showForgotPasswordSheet(
                      context,
                      initialEmail: SupabaseAuthService.userEmail,
                    ),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lock_reset_rounded,
                            size: 18,
                            color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Lupa Kata Sandi',
                                  style: GoogleFonts.manrope(
                                    color: textColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Kirim tautan pemulihan ke email terdaftar',
                                  style: GoogleFonts.manrope(
                                    color: mutedColor,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: mutedColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showChangePasswordSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final passwordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    bool obscurePassword = true;
    bool obscureConfirm = true;
    bool isLoading = false;

    _showModalCardSheet(
      context: context,
      title: 'Ganti Kata Sandi',
      titleIcon: Icons.lock_outline_rounded,
      titleIconColor: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final mutedColor = isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
          final fieldBg = isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFF8FAFC);
          final fieldBorder = isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFCBD5E1);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Perbarui kata sandi untuk akun cloud Anda (${SupabaseAuthService.userEmail ?? ''}).',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Kata Sandi Baru',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 46,
                child: TextField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  style: GoogleFonts.manrope(color: textColor, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Minimal 6 karakter',
                    hintStyle: GoogleFonts.manrope(
                      color: isDark ? const Color(0xFF6C7D93) : const Color(0xFF94A3B8),
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: fieldBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    prefixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: mutedColor),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        size: 18,
                        color: mutedColor,
                      ),
                      onPressed: () => setSheetState(() => obscurePassword = !obscurePassword),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: fieldBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: fieldBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Ulangi Kata Sandi Baru',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 46,
                child: TextField(
                  controller: confirmPasswordController,
                  obscureText: obscureConfirm,
                  style: GoogleFonts.manrope(color: textColor, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Masukkan ulang kata sandi baru',
                    hintStyle: GoogleFonts.manrope(
                      color: isDark ? const Color(0xFF6C7D93) : const Color(0xFF94A3B8),
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: fieldBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    prefixIcon: Icon(Icons.lock_reset_rounded, size: 18, color: mutedColor),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureConfirm ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        size: 18,
                        color: mutedColor,
                      ),
                      onPressed: () => setSheetState(() => obscureConfirm = !obscureConfirm),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: fieldBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: fieldBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          final p1 = passwordController.text;
                          final p2 = confirmPasswordController.text;
                          if (p1.isEmpty || p1.length < 6) {
                            AppSnackBar.show(
                              context,
                              'Kata sandi minimal 6 karakter.',
                              type: SnackBarType.danger,
                            );
                            return;
                          }
                          if (p1 != p2) {
                            AppSnackBar.show(
                              context,
                              'Konfirmasi kata sandi tidak cocok.',
                              type: SnackBarType.danger,
                            );
                            return;
                          }

                          setSheetState(() => isLoading = true);
                          try {
                            await SupabaseAuthService.updatePassword(p1);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              AppSnackBar.show(
                                context,
                                'Kata sandi berhasil diperbarui!',
                                type: SnackBarType.success,
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isLoading = false);
                            if (context.mounted) {
                              AppSnackBar.show(
                                context,
                                SupabaseAuthService.formatAuthException(e),
                                type: SnackBarType.danger,
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF02539A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Simpan Kata Sandi Baru',
                          style: GoogleFonts.manrope(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showForgotPasswordSheet(BuildContext context, {String? initialEmail}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emailController = TextEditingController(text: initialEmail ?? SupabaseAuthService.userEmail ?? '');
    bool isLoading = false;

    _showModalCardSheet(
      context: context,
      title: 'Lupa Kata Sandi',
      titleIcon: Icons.lock_reset_rounded,
      titleIconColor: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final mutedColor = isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
          final inputBg = isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFF8FAFC);
          final inputBorder = isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFCBD5E1);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Kami akan mengirimkan tautan pemulihan kata sandi ke alamat email akun cloud Anda.',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Alamat Email',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 46,
                child: TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  style: GoogleFonts.manrope(color: textColor, fontSize: 13.5),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: inputBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    prefixIcon: Icon(Icons.mail_outline_rounded, size: 18, color: mutedColor),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: inputBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: inputBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                        width: 1.5,
                      ),
                    ),
                    hintText: 'nama@email.com',
                    hintStyle: GoogleFonts.manrope(
                      color: isDark ? const Color(0xFF6C7D93) : const Color(0xFF94A3B8),
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          final email = emailController.text.trim();
                          if (email.isEmpty || !email.contains('@')) {
                            AppSnackBar.show(
                              context,
                              'Masukkan alamat email yang valid.',
                              type: SnackBarType.danger,
                            );
                            return;
                          }
                          setSheetState(() => isLoading = true);
                          try {
                            await SupabaseAuthService.resetPassword(email);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              AppSnackBar.show(
                                context,
                                'Tautan reset kata sandi telah dikirim ke $email',
                                type: SnackBarType.success,
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isLoading = false);
                            if (context.mounted) {
                              AppSnackBar.show(
                                context,
                                SupabaseAuthService.formatAuthException(e),
                                type: SnackBarType.danger,
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF02539A),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Kirim Tautan Reset',
                          style: GoogleFonts.manrope(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLogoutSection(
      BuildContext context, TransactionProvider provider, bool isDark) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: () => _showLogoutConfirmSheet(context, provider),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFEF4444),
          side: BorderSide(
            color: const Color(0xFFEF4444).withOpacity(isDark ? 0.35 : 0.5),
            width: 1.2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          backgroundColor: isDark
              ? const Color(0xFFEF4444).withOpacity(0.06)
              : const Color(0xFFFEF2F2),
        ),
        icon: const Icon(Icons.logout_rounded, size: 20),
        label: Text(
          'Keluar dari Akun',
          style: GoogleFonts.manrope(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ),
    );
  }

  void _showLogoutConfirmSheet(
      BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _showModalCardSheet(
      context: context,
      title: 'Keluar dari Akun?',
      titleIcon: Icons.logout_rounded,
      titleIconColor: const Color(0xFFEF4444),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Apakah Anda yakin ingin keluar dari akun ini?\nAnda akan kembali ke halaman awal/login.',
            style: GoogleFonts.manrope(
              color: isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B),
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Batal',
                      style: GoogleFonts.manrope(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      if (SupabaseAuthService.isAuthenticated) {
                        try {
                          await SupabaseAuthService.signOut();
                        } catch (e) {
                          debugPrint('[SettingsScreen] Sign out error: $e');
                        }
                      }
                      await provider.logout();
                      if (context.mounted) {
                        Navigator.of(context).pushAndRemoveUntil(
                          PageRouteBuilder(
                            pageBuilder: (_, __, ___) => const OnboardingProfileScreen(),
                            transitionsBuilder: (_, animation, __, child) =>
                                FadeTransition(opacity: animation, child: child),
                            transitionDuration: const Duration(milliseconds: 300),
                          ),
                          (route) => false,
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      'Ya, Keluar',
                      style: GoogleFonts.manrope(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showModalCardSheet({
    required BuildContext context,
    required String title,
    IconData? titleIcon,
    Color? titleIconColor,
    required Widget child,
  }) {
    showModalCardSheet(
      context: context,
      title: title,
      titleIcon: titleIcon,
      titleIconColor: titleIconColor,
      child: child,
    );
  }

  void _showCurrencyPickerSheet(
      BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final accentColor =
        isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A);

    _showModalCardSheet(
      context: context,
      title: 'Mata Uang',
      titleIcon: Icons.currency_exchange_rounded,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Pilih mata uang acuan untuk penulisan format nominal transaksi.',
            style: GoogleFonts.manrope(
              color: mutedColor,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 14),
          _buildCurrencyOption(
            context: context,
            provider: provider,
            currencyCode: 'IDR',
            flag: '🇮🇩',
            name: 'IDR - Rupiah Indonesia',
            symbol: 'Rp',
            example: 'Contoh: Rp 50.000',
            isDark: isDark,
            textColor: textColor,
            mutedColor: mutedColor,
            accentColor: accentColor,
          ),
          const SizedBox(height: 10),
          _buildCurrencyOption(
            context: context,
            provider: provider,
            currencyCode: 'USD',
            flag: '🇺🇸',
            name: 'USD - US Dollar',
            symbol: '\$',
            example: 'Contoh: \$50.00',
            isDark: isDark,
            textColor: textColor,
            mutedColor: mutedColor,
            accentColor: accentColor,
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildCurrencyOption({
    required BuildContext context,
    required TransactionProvider provider,
    required String currencyCode,
    required String flag,
    required String name,
    required String symbol,
    required String example,
    required bool isDark,
    required Color textColor,
    required Color mutedColor,
    required Color accentColor,
  }) {
    final isSelected = provider.currency == currencyCode;

    return InkWell(
      onTap: () {
        provider.setCurrency(currencyCode);
        Navigator.pop(context);
        AppSnackBar.show(
          context,
          'Mata uang diubah ke $currencyCode ($symbol).',
          type: SnackBarType.success,
        );
      },
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                  ? const Color(0xFF55C7FF).withOpacity(0.08)
                  : const Color(0xFF02539A).withOpacity(0.06))
              : (isDark
                  ? Colors.white.withOpacity(0.03)
                  : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? accentColor
                : (isDark
                    ? Colors.white.withOpacity(0.06)
                    : const Color(0xFFE2E8F0)),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Text(
              flag,
              style: const TextStyle(fontSize: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        name,
                        style: GoogleFonts.interTight(
                          color: isSelected ? accentColor : textColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withOpacity(0.08)
                              : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          symbol,
                          style: GoogleFonts.interTight(
                            color: textColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    example,
                    style: GoogleFonts.manrope(
                      color: mutedColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? accentColor : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? accentColor
                      : (isDark
                          ? const Color(0xFF677B92)
                          : const Color(0xFF94A3B8)),
                  width: 1.5,
                ),
              ),
              child: isSelected
                  ? Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: isDark ? Colors.black : Colors.white,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  void _showDisplayPreferencesSheet(
      BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final accentColor =
        isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A);

    DashboardViewMode selectedMode = provider.dashboardViewMode;

    _showModalCardSheet(
      context: context,
      title: 'Preferensi Tampilan Beranda',
      titleIcon: Icons.dashboard_customize_outlined,
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          Widget buildOption({
            required DashboardViewMode mode,
            required String title,
            String? badge,
            required String description,
          }) {
            final isSelected = selectedMode == mode;

            return InkWell(
              onTap: () {
                setSheetState(() {
                  selectedMode = mode;
                });
              },
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                          ? const Color(0xFF55C7FF).withOpacity(0.08)
                          : const Color(0xFF02539A).withOpacity(0.06))
                      : (isDark
                          ? Colors.white.withOpacity(0.03)
                          : const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? (isDark
                            ? const Color(0xFF55C7FF)
                            : const Color(0xFF02539A))
                        : (isDark
                            ? Colors.white.withOpacity(0.06)
                            : const Color(0xFFE2E8F0)),
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      margin: const EdgeInsets.only(top: 2, right: 10),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? accentColor : Colors.transparent,
                        border: Border.all(
                          color: isSelected
                              ? accentColor
                              : (isDark
                                  ? const Color(0xFF677B92)
                                  : const Color(0xFF94A3B8)),
                          width: 1.5,
                        ),
                      ),
                      child: isSelected
                          ? Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: isDark ? Colors.black : Colors.white,
                            )
                          : null,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  style: GoogleFonts.interTight(
                                    color: isSelected
                                        ? (isDark
                                            ? const Color(0xFF55C7FF)
                                            : const Color(0xFF02539A))
                                        : textColor,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (badge != null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withOpacity(0.08)
                                        : const Color(0xFFE2E8F0),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    badge,
                                    style: GoogleFonts.manrope(
                                      color: isDark
                                          ? const Color(0xFF8EA4BE)
                                          : const Color(0xFF475569),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            description,
                            style: GoogleFonts.manrope(
                              color: mutedColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w400,
                              height: 1.35,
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

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pilih format tampilan kartu saldo dan ringkasan finansial di Beranda.',
                style: GoogleFonts.manrope(
                  color: mutedColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 14),
              buildOption(
                mode: DashboardViewMode.complete,
                title: 'Complete View',
                badge: 'Bawaan',
                description:
                    'Tampilkan total saldo saat ini serta sub-kartu pemasukan dan pengeluaran.',
              ),
              buildOption(
                mode: DashboardViewMode.incomeExpense,
                title: 'Pemasukan dan Pengeluaran',
                description:
                    'Sembunyikan total saldo. Tampilkan sub-kartu pemasukan dan pengeluaran berdampingan.',
              ),
              buildOption(
                mode: DashboardViewMode.expenseOnly,
                title: 'Pengeluaran saja',
                description:
                    'Kartu utama menampilkan Total Pengeluaran, tanpa kartu saldo saat ini dan sub-kartu pemasukan/pengeluaran.',
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF02539A),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    provider.setDashboardViewMode(selectedMode);
                    Navigator.pop(ctx);
                    AppSnackBar.show(
                      context,
                      'Preferensi tampilan beranda berhasil disimpan.',
                      type: SnackBarType.success,
                    );
                  },
                  child: Text(
                    'Simpan Preferensi',
                    style: GoogleFonts.manrope(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showBudgetResetDaySheet(BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    int selectedDay = provider.budget.monthlyResetDay;
    const cyan = Color(0xFF55C7FF);

    _showModalCardSheet(
      context: context,
      title: 'Tanggal Reset Bulanan',
      titleIcon: Icons.event_repeat_rounded,
      titleIconColor: isDark ? cyan : const Color(0xFF02539A),
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final previewCycle = provider.getBudgetCycleForDate(resetDay: selectedDay);
          const months = [
            'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
            'Jul', 'Ags', 'Sep', 'Okt', 'Nov', 'Des'
          ];
          final s = previewCycle.start;
          final e = previewCycle.end;
          final cycleLabel = '${s.day} ${months[s.month - 1]} - ${e.day} ${months[e.month - 1]} ${e.year}';
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final cycleEndDay = DateTime(e.year, e.month, e.day);
          final daysRemaining = math.max(0, cycleEndDay.difference(today).inDays + 1);

          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final labelColor = isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Hero Preview Header (Clean & Focused)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0C131D) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFCBD5E1),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF02539A).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? const Color(0xFF55C7FF).withOpacity(0.3) : const Color(0xFF02539A).withOpacity(0.3),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$selectedDay',
                        style: GoogleFonts.interTight(
                          color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tanggal $selectedDay Setiap Bulan',
                            style: GoogleFonts.interTight(
                              color: textColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Periode: $cycleLabel · Sisa $daysRemaining hari',
                            style: GoogleFonts.manrope(
                              color: labelColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Presets Segmented Row
              Container(
                height: 38,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFE2E8F0).withOpacity(0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    _buildPresetResetChip(
                      label: 'Tgl 1 (Awal)',
                      day: 1,
                      isSelected: selectedDay == 1,
                      isDark: isDark,
                      onTap: () => setModalState(() => selectedDay = 1),
                    ),
                    const SizedBox(width: 4),
                    _buildPresetResetChip(
                      label: 'Tgl 25 (Gajian)',
                      day: 25,
                      isSelected: selectedDay == 25,
                      isDark: isDark,
                      onTap: () => setModalState(() => selectedDay = 25),
                    ),
                    const SizedBox(width: 4),
                    _buildPresetResetChip(
                      label: 'Tgl 28 (Akhir)',
                      day: 28,
                      isSelected: selectedDay == 28,
                      isDark: isDark,
                      onTap: () => setModalState(() => selectedDay = 28),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 7-Column Calendar Grid (No Nested Scroll View!)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.0,
                ),
                itemCount: 31,
                itemBuilder: (context, index) {
                  final day = index + 1;
                  final isSelected = selectedDay == day;
                  return InkWell(
                    onTap: () => setModalState(() => selectedDay = day),
                    borderRadius: BorderRadius.circular(9),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF02539A)
                            : (isDark ? Colors.white.withOpacity(0.04) : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: isSelected
                              ? (isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A))
                              : (isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFCBD5E1)),
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$day',
                        style: GoogleFonts.interTight(
                          color: isSelected
                              ? Colors.white
                              : (isDark ? Colors.white : const Color(0xFF0F172A)),
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),

              // Save Button (Standard 48px height)
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await provider.updateBudgetResetDay(selectedDay);
                    AppSnackBar.show(
                      context,
                      'Siklus reset anggaran diperbarui ke tanggal $selectedDay.',
                      type: SnackBarType.success,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF02539A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    'Simpan Tanggal Reset',
                    style: GoogleFonts.manrope(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPresetResetChip({
    required String label,
    required int day,
    required bool isSelected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF02539A) : Colors.white)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected && !isDark
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.manrope(
              color: isSelected
                  ? (isDark ? Colors.white : const Color(0xFF0F172A))
                  : (isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B)),
              fontSize: 11.5,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  void _showEditProfileSheet(
      BuildContext context, TransactionProvider provider) {
    final nameController = TextEditingController(text: provider.userName);
    final phoneController = TextEditingController(text: provider.userPhone);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final fieldBg =
        isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFCBD5E1);

    _showModalCardSheet(
      context: context,
      title: 'Ubah Profil Pengguna',
      titleIcon: Icons.badge_outlined,
      child: StatefulBuilder(
        builder: (ctx, setState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Perbarui data identitas Anda untuk personalisasi akun.',
                style: GoogleFonts.manrope(color: mutedColor, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Text(
                'Nama Lengkap',
                style: GoogleFonts.manrope(
                    color: mutedColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: nameController,
                style: GoogleFonts.manrope(color: textColor, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Nama lengkap...',
                  hintStyle: GoogleFonts.manrope(
                      color: isDark
                          ? const Color(0xFF6C7D93)
                          : const Color(0xFF94A3B8)),
                  filled: true,
                  fillColor: fieldBg,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: fieldBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: fieldBorder),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    borderSide: BorderSide(color: _cyan),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Nomor Telepon',
                style: GoogleFonts.manrope(
                    color: mutedColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                style: GoogleFonts.manrope(color: textColor, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: '08xxxxxxxxxx',
                  hintStyle: GoogleFonts.manrope(
                      color: isDark
                          ? const Color(0xFF6C7D93)
                          : const Color(0xFF94A3B8)),
                  filled: true,
                  fillColor: fieldBg,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: fieldBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: fieldBorder),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    borderSide: BorderSide(color: _cyan),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                              color: isDark
                                  ? Colors.white.withOpacity(0.12)
                                  : const Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('Batal',
                            style: GoogleFonts.manrope(
                                color: mutedColor,
                                fontSize: 14,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF02539A),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          final newName = nameController.text.trim();
                          final newPhone = phoneController.text.trim();
                          if (newName.isNotEmpty) {
                            await provider.updateProfile(
                              name: newName,
                              phone: newPhone,
                            );
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: Text('Simpan',
                            style: GoogleFonts.manrope(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  void _showExportSheet(BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF131A26) : const Color(0xFFF8FAFC);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0);

    final jsonStr = provider.exportDataAsJson();
    final now = DateTime.now();
    final dateTag =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final fileName = 'yotro_backup_$dateTag.json';

    _showModalCardSheet(
      context: context,
      title: 'Cadangkan Data Keuangan',
      titleIcon: Icons.cloud_download_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Apakah Anda yakin ingin membuat berkas cadangan data keuangan saat ini?',
            style: GoogleFonts.manrope(
              color: textColor,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Berkas .json ini mencakup seluruh catatan transaksi, dompet, anggaran, dan kategori Anda yang siap disimpan ke perangkat.',
            style: GoogleFonts.manrope(
              color: mutedColor,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          // Summary Pod
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${provider.transactions.length}',
                        style: GoogleFonts.interTight(
                          color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text('Transaksi',
                          style: GoogleFonts.manrope(
                              color: mutedColor, fontSize: 10.5)),
                    ],
                  ),
                ),
                Container(width: 1, height: 28, color: borderColor),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${provider.wallets.length}',
                        style: GoogleFonts.interTight(
                          color: const Color(0xFF39D98A),
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text('Dompet',
                          style: GoogleFonts.manrope(
                              color: mutedColor, fontSize: 10.5)),
                    ],
                  ),
                ),
                Container(width: 1, height: 28, color: borderColor),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${provider.categories.length}',
                        style: GoogleFonts.interTight(
                          color: const Color(0xFFFFC857),
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text('Kategori',
                          style: GoogleFonts.manrope(
                              color: mutedColor, fontSize: 10.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Batal',
                      style: GoogleFonts.manrope(
                          color: mutedColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF02539A),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.download_rounded,
                        color: Colors.white, size: 16),
                    label: Text(
                      'Unduh Berkas JSON',
                      style: GoogleFonts.manrope(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13),
                    ),
                    onPressed: () async {
                    Navigator.pop(context);
                    final success = await BackupStorageService.exportJsonFile(
                      jsonContent: jsonStr,
                      fileName: fileName,
                    );
                    if (context.mounted) {
                      AppSnackBar.show(
                        context,
                        success
                            ? 'Berkas cadangan ($fileName) berhasil diekspor.'
                            : 'Gagal mengunduh berkas cadangan.',
                        type: success
                            ? SnackBarType.success
                            : SnackBarType.danger,
                      );
                    }
                  },
                ),
              ),
            ),
          ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (context.mounted) {
                Navigator.pop(context);
                AppSnackBar.show(
                  context,
                  'Teks JSON cadangan berhasil disalin ke clipboard.',
                  type: SnackBarType.success,
                );
              }
            },
            icon: Icon(Icons.copy_rounded, size: 13, color: mutedColor),
            label: Text(
              'Atau salin teks JSON ke clipboard',
              style: GoogleFonts.manrope(color: mutedColor, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  void _showRestoreSheet(BuildContext context, TransactionProvider provider) {
    final controller = TextEditingController();
    Map<String, dynamic>? validationResult;
    String? pickedFileName;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final borderColor =
        isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFE2E8F0);

    _showModalCardSheet(
      context: context,
      title: 'Pulihkan Data (JSON)',
      titleIcon: Icons.settings_backup_restore_rounded,
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          Future<void> pickJsonFile() async {
            try {
              final files = await FilePicker.pickFiles(
                type: FileType.custom,
                allowedExtensions: ['json'],
              );
              if (files.isNotEmpty) {
                final file = files.first;
                final content = await file.xFile.readAsString();
                if (content.isNotEmpty) {
                  controller.text = content;
                  final res = provider.validateBackupJson(content.trim());
                  setSheetState(() {
                    pickedFileName = file.name;
                    validationResult = res;
                  });
                }
              }
            } catch (e) {
              if (ctx.mounted) {
                AppSnackBar.show(
                  context,
                  'Gagal membaca berkas: $e',
                  type: SnackBarType.danger,
                );
              }
            }
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pilih berkas cadangan .json atau tempel teks JSON untuk memulihkan data Anda.',
                style: GoogleFonts.manrope(color: mutedColor, fontSize: 12),
              ),
              const SizedBox(height: 12),
              // File Picker Upload Button
              InkWell(
                onTap: pickJsonFile,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.04)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: pickedFileName != null
                          ? (isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A))
                          : borderColor,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: (isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A)).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.upload_file_rounded,
                          size: 16,
                          color: isDark ? const Color(0xFF55C7FF) : const Color(0xFF02539A),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pickedFileName ?? 'Unggah Berkas .json',
                              style: GoogleFonts.interTight(
                                color: textColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              pickedFileName != null
                                  ? 'Berkas siap dipulihkan'
                                  : 'Klik untuk memilih berkas dari penyimpanan',
                              style: GoogleFonts.manrope(
                                color: pickedFileName != null
                                    ? const Color(0xFF39D98A)
                                    : mutedColor,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.folder_open_rounded,
                        size: 18,
                        color: mutedColor,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Divider(color: borderColor)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'atau tempel teks JSON',
                      style: GoogleFonts.manrope(
                          color: mutedColor, fontSize: 10.5),
                    ),
                  ),
                  Expanded(child: Divider(color: borderColor)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 4,
                style: GoogleFonts.firaCode(color: textColor, fontSize: 11),
                decoration: InputDecoration(
                  hintText:
                      '{\n  "version": "2.0.0",\n  "transactions": [...]\n}',
                  hintStyle: GoogleFonts.firaCode(
                      color: mutedColor.withOpacity(0.6), fontSize: 11),
                  filled: true,
                  fillColor: isDark
                      ? Colors.black.withOpacity(0.35)
                      : const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    borderSide: BorderSide(color: _cyan),
                  ),
                ),
                onChanged: (text) {
                  final res = provider.validateBackupJson(text.trim());
                  setSheetState(() {
                    validationResult = res;
                  });
                },
              ),
              const SizedBox(height: 12),
              if (validationResult != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF103328),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF1E6F56)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded,
                          color: Color(0xFF39D98A), size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Valid: ${validationResult!['txCount']} transaksi dan ${validationResult!['walletCount']} dompet ditemukan.',
                          style: GoogleFonts.manrope(
                            color: const Color(0xFF39D98A),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (validationResult == null)
                SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: borderColor),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('Tutup',
                        style: GoogleFonts.manrope(
                            color: mutedColor,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: _cyan),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () async {
                            final success = await provider.restoreFromJson(
                                controller.text.trim(),
                                merge: true);
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              AppSnackBar.show(
                                context,
                                success
                                    ? 'Data berhasil digabungkan (Merge).'
                                    : 'Gagal memulihkan data.',
                                type: success
                                    ? SnackBarType.success
                                    : SnackBarType.danger,
                              );
                            }
                          },
                          child: Text('Merge Data',
                              style: GoogleFonts.manrope(
                                  color: _cyan,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF02539A),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () async {
                            final success = await provider.restoreFromJson(
                                controller.text.trim(),
                                merge: false);
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              AppSnackBar.show(
                                context,
                                success
                                    ? 'Data berhasil ditimpa penuh (Replace).'
                                    : 'Gagal memulihkan data.',
                                type: success
                                    ? SnackBarType.success
                                    : SnackBarType.danger,
                              );
                            }
                          },
                          child: Text('Replace Data',
                              style: GoogleFonts.manrope(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }

  void _showClearTransactionsSheet(
      BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _showModalCardSheet(
      context: context,
      title: 'Kosongkan Riwayat Transaksi?',
      titleIcon: Icons.warning_amber_rounded,
      titleIconColor: _danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? _danger.withOpacity(0.12) : const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? _danger.withOpacity(0.3) : const Color(0xFFFCA5A5),
              ),
            ),
            child: Text(
              'Seluruh catatan transaksi (${provider.transactions.length} item) dan riwayat aktivitas di perangkat & cloud akan dihapus permanen serta saldo dompet dinolkan. Profil akun, daftar dompet, dan kategori tetap tersimpan.',
              style: GoogleFonts.manrope(
                color: isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B),
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white.withOpacity(0.15) : const Color(0xFFCBD5E1),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Batalkan',
                      style: GoogleFonts.manrope(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _danger,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      if (provider.isClearingTransactions) return;
                      await provider.clearAllTransactions();
                      if (context.mounted) {
                        Navigator.pop(context);
                        final queuedOffline = provider.hasPendingCloudClear;
                        AppSnackBar.show(
                          context,
                          queuedOffline
                              ? 'Riwayat lokal dikosongkan. Cloud akan disinkronkan saat online.'
                              : 'Seluruh transaksi berhasil dikosongkan.',
                          type: queuedOffline
                              ? SnackBarType.warning
                              : SnackBarType.danger,
                        );
                      }
                    },
                    child: Text(
                      'Hapus Semua',
                      style: GoogleFonts.manrope(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountSheet(
      BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _showModalCardSheet(
      context: context,
      title: 'Hapus Akun Yotro?',
      titleIcon: Icons.person_remove_rounded,
      titleIconColor: _danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? _danger.withOpacity(0.12) : const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? _danger.withOpacity(0.3) : const Color(0xFFFCA5A5),
              ),
            ),
            child: Text(
              'Tindakan ini permanen. Akun Yotro Anda beserta seluruh data transaksi, dompet, kategori, anggaran, dan penyimpanan lokal akan dihapus secara total.',
              style: GoogleFonts.manrope(
                color: isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B),
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white.withOpacity(0.15) : const Color(0xFFCBD5E1),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Batalkan',
                      style: GoogleFonts.manrope(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _danger,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      Navigator.pop(context);
                      try {
                        await provider.deleteAccount();
                        if (context.mounted) {
                          Navigator.pushAndRemoveUntil(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const OnboardingProfileScreen(),
                            ),
                            (route) => false,
                          );
                          AppSnackBar.show(
                            context,
                            'Akun dan seluruh data berhasil dihapus permanen.',
                            type: SnackBarType.danger,
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          AppSnackBar.show(
                            context,
                            'Gagal menghapus akun: $e',
                            type: SnackBarType.danger,
                          );
                        }
                      }
                    },
                    child: Text(
                      'Hapus Akun',
                      style: GoogleFonts.manrope(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showResetDefaultSheet(
      BuildContext context, TransactionProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _showModalCardSheet(
      context: context,
      title: 'Reset ke Data Bawaan?',
      titleIcon: Icons.restart_alt_rounded,
      titleIconColor: _warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? _warning.withOpacity(0.12) : const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? _warning.withOpacity(0.3) : const Color(0xFFFCD34D),
              ),
            ),
            child: Text(
              'Database akan dikembalikan ke data simulasi bawaan awal (17 transaksi demo John Doe, 4 dompet, dan target budget).',
              style: GoogleFonts.manrope(
                color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white.withOpacity(0.15) : const Color(0xFFCBD5E1),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Batalkan',
                      style: GoogleFonts.manrope(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF02539A),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () async {
                      await provider.resetToDefaults();
                      if (context.mounted) {
                        Navigator.pop(context);
                        AppSnackBar.show(
                          context,
                          'Aplikasi berhasil direset ke data bawaan.',
                          type: SnackBarType.success,
                        );
                      }
                    },
                    child: Text(
                      'Reset Bawaan',
                      style: GoogleFonts.manrope(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSettingRow({
    required BuildContext context,
    required IconData icon,
    Color? iconColor,
    Color? iconBg,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtitleColor =
        isDark ? const Color(0xFF8EA4BE) : const Color(0xFF64748B);
    final defaultIconBg =
        iconBg ?? (isDark ? const Color(0xFF182230) : const Color(0xFFE2E8F0));
    final defaultIconColor = iconColor ??
        (isDark ? const Color(0xFF8CA7C5) : const Color(0xFF475569));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: defaultIconBg,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: defaultIconColor, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.manrope(
                      color: titleColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.manrope(
                        color: subtitleColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildDivider(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Container(
        height: 1,
        color:
            isDark ? Colors.white.withOpacity(0.06) : const Color(0xFFE2E8F0),
      ),
    );
  }
}
