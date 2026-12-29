import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';

import '../providers/transaction_provider.dart';
import '../widgets/nested_card.dart';

Color _flameColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFFBBF24)
        : const Color(0xFF92400E);

class _StreakFlame extends StatelessWidget {
  const _StreakFlame(this.size, {this.active = true, this.play = false});

  final double size;
  final bool active;
  final bool play;

  @override
  Widget build(BuildContext context) {
    final flame = Lottie.asset(
      'assets/animations/streak_flame.json',
      width: size,
      height: size,
      animate: play && !MediaQuery.disableAnimationsOf(context),
      repeat: false,
    );
    return ExcludeSemantics(
      child: active
          ? flame
          : ColorFiltered(
              colorFilter: const ColorFilter.matrix([
                .28,
                .52,
                .12,
                0,
                0,
                .28,
                .52,
                .12,
                0,
                0,
                .28,
                .52,
                .12,
                0,
                0,
                0,
                0,
                0,
                .6,
                0,
              ]),
              child: flame,
            ),
    );
  }
}

class RecordingStreakButton extends StatelessWidget {
  const RecordingStreakButton({super.key, required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final active = days > 0;
    return TextButton(
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const RecordingStreakScreen()),
      ),
      style: TextButton.styleFrom(
        foregroundColor: colors.onSurface,
        backgroundColor: colors.onSurface.withAlpha(13),
        minimumSize: const Size(0, 30),
        padding: const EdgeInsetsDirectional.fromSTEB(5, 0, 9, 0),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _StreakFlame(22, active: active),
        const SizedBox(width: 2),
        Text('$days Hari',
            style:
                GoogleFonts.manrope(fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class RecordingStreakScreen extends StatelessWidget {
  const RecordingStreakScreen({super.key});

  static const _targets = [7, 14, 30];
  static const _weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final streak =
        context.watch<TransactionProvider>().recordingStreakDetails(now: now);
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final startedOn = streak.startedOn;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF09101C) : const Color(0xFFF4F5F7),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(children: [
                    SizedBox(
                        width: 48,
                        child: IconButton(
                          tooltip: MaterialLocalizations.of(context)
                              .backButtonTooltip,
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back_ios_new_rounded,
                              size: 17),
                        )),
                    Expanded(
                        child: Semantics(
                      header: true,
                      child: Text('Streak Pencatatan',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.manrope(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface)),
                    )),
                    const SizedBox(width: 48),
                  ]),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
                    children: [
                      Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(colors: [
                              if (streak.current > 0)
                                _flameColor(context).withAlpha(isDark ? 34 : 22)
                              else
                                Colors.transparent,
                              Colors.transparent,
                            ]),
                          ),
                          child: _StreakFlame(140,
                              active: streak.current > 0,
                              play: streak.current > 0),
                        ),
                      ),
                      Text('${streak.current}',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.interTight(
                              fontSize: 64,
                              height: 1,
                              letterSpacing: -2,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurface)),
                      const SizedBox(height: 4),
                      Text('Hari berturut-turut',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.manrope(
                              fontSize: 14, color: colors.onSurfaceVariant)),
                      const SizedBox(height: 10),
                      Text(
                        streak.recordedDays.contains(today)
                            ? 'Sudah mencatat hari ini'
                            : streak.current == 0
                                ? 'Catat transaksi untuk memulai streak'
                                : 'Belum mencatat hari ini',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.manrope(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 22),
                      Divider(height: 1, color: colors.onSurface.withAlpha(22)),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Row(children: [
                          Expanded(
                              child: _stat(
                                  context,
                                  'Dimulai',
                                  startedOn == null
                                      ? '—'
                                      : DateFormat('d MMM yyyy', 'id_ID')
                                          .format(startedOn))),
                          SizedBox(
                              height: 32,
                              child: VerticalDivider(
                                  width: 1,
                                  color: colors.onSurface.withAlpha(22))),
                          Expanded(
                              child: _stat(context, 'Rekor streak',
                                  '${streak.best} Hari')),
                        ]),
                      ),
                      Divider(height: 1, color: colors.onSurface.withAlpha(22)),
                      const SizedBox(height: 18),
                      _weekCard(context, today, streak.recordedDays),
                      const SizedBox(height: 12),
                      _targetCard(context,
                          current: streak.current, best: streak.best),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _weekCard(
      BuildContext context, DateTime today, Set<DateTime> recordedDays) {
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final colors = Theme.of(context).colorScheme;
    final accent = _flameColor(context);

    return NestedCard(
      title: 'Minggu ini',
      actionWidget: Text(
        DateFormat('MMM yyyy', 'id_ID').format(today),
        style:
            GoogleFonts.manrope(fontSize: 12, color: colors.onSurfaceVariant),
      ),
      innerPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Row(
          children: List.generate(7, (index) {
        final date = monday.add(Duration(days: index));
        final recorded = recordedDays.contains(date);
        final isToday = date == today;
        return Expanded(
            child: Semantics(
          label:
              '${DateFormat('EEEE, d MMMM', 'id_ID').format(date)}, ${recorded ? 'ada transaksi' : 'belum ada transaksi'}${isToday ? ', hari ini' : ''}',
          excludeSemantics: true,
          child: Column(children: [
            Text(_weekdays[index],
                style: GoogleFonts.manrope(
                    fontSize: 11, color: colors.onSurfaceVariant)),
            const SizedBox(height: 6),
            SizedBox(
                height: 28,
                child: Center(
                    child: recorded
                        ? const _StreakFlame(23)
                        : Text('${date.day}',
                            style: GoogleFonts.interTight(
                                fontSize: 15,
                                color: date.isAfter(today)
                                    ? colors.onSurfaceVariant
                                    : colors.onSurface)))),
            const SizedBox(height: 4),
            Container(
                width: 12,
                height: 2,
                color: isToday ? accent : Colors.transparent),
          ]),
        ));
      })),
    );
  }

  Widget _targetCard(BuildContext context,
      {required int current, required int best}) {
    final colors = Theme.of(context).colorScheme;
    final targetIndex = _targets.indexWhere((days) => days > current);
    final target = targetIndex < 0 ? _targets.last : _targets[targetIndex];

    return NestedCard(
      title: 'Target streak',
      innerPadding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              targetIndex < 0
                  ? 'Semua target tercapai'
                  : '${target - current} hari lagi menuju $target hari',
              style: GoogleFonts.manrope(color: colors.onSurfaceVariant)),
          const SizedBox(height: 12),
          Row(children: [
            for (var index = 0; index < _targets.length; index++)
              Expanded(
                  child: Padding(
                padding: EdgeInsets.only(left: index == 0 ? 0 : 6),
                child: _milestone(context,
                    start: index == 0 ? 0 : _targets[index - 1],
                    end: _targets[index],
                    current: current,
                    best: best),
              )),
          ]),
        ],
      ),
    );
  }

  Widget _stat(BuildContext context, String label, String value) {
    return Column(
      children: [
        Text(label,
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 3),
        Text(value,
            textAlign: TextAlign.center,
            style: GoogleFonts.interTight(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface)),
      ],
    );
  }

  Widget _milestone(BuildContext context,
      {required int start,
      required int end,
      required int current,
      required int best}) {
    final colors = Theme.of(context).colorScheme;
    final achieved = best >= end;
    return Semantics(
      label: '$end hari, ${achieved ? 'pernah tercapai' : 'belum tercapai'}',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LinearProgressIndicator(
          value: ((current - start) / (end - start)).clamp(0.0, 1.0),
          color: _flameColor(context),
          backgroundColor: colors.onSurface.withAlpha(32),
          minHeight: 4,
          borderRadius: BorderRadius.circular(2),
        ),
        const SizedBox(height: 6),
        Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 3,
            children: [
              Text('$end hari',
                  style: GoogleFonts.manrope(
                      fontSize: 12, color: colors.onSurfaceVariant)),
              if (achieved)
                Icon(Icons.check_rounded,
                    size: 14, color: _flameColor(context)),
            ]),
      ]),
    );
  }
}
