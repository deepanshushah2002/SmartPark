import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

final _weeklyRevenueProvider = FutureProvider.autoDispose<List<RevenueRow>>((ref) {
  ref.watch(dbTickProvider);
  final loc = ref.watch(scopeLocationProvider);
  final now = DateTime.now();
  final from = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
  return ref.watch(repoProvider).revenueRows(from, DateTime(now.year, now.month, now.day).add(const Duration(days: 1)), locationId: loc);
});

final _recentBookingsProvider = FutureProvider.autoDispose<List<Booking>>((ref) {
  ref.watch(dbTickProvider);
  final loc = ref.watch(scopeLocationProvider);
  return ref.watch(repoProvider).adminBookings(locationId: loc, limit: 6);
});

class OverviewPage extends ConsumerWidget {
  const OverviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(adminStatsProvider);
    return AdminPage(
      title: 'Overview',
      subtitle: 'Live numbers. They update as bookings and vehicle movements happen.',
      child: AsyncBody<AdminStats>(
        value: stats,
        onRetry: () => ref.invalidate(adminStatsProvider),
        builder: (s) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ResponsiveGrid(minWidth: 250, children: [
            StatCard(label: 'Total parking slots', value: '${s.totalSlots}', icon: Icons.local_parking, color: C.primary),
            StatCard(label: 'Available slots', value: '${s.available}', icon: Icons.check_circle_outline, color: C.successDot),
            StatCard(label: 'Occupied slots', value: '${s.occupied}', icon: Icons.directions_car_outlined, color: C.errorDot),
            StatCard(label: 'Reserved slots', value: '${s.reserved}', icon: Icons.bookmark_outline, color: C.warningDot),
            StatCard(label: 'Bookings today', value: '${s.bookingsToday}', icon: Icons.confirmation_number_outlined),
            StatCard(label: 'Active parked vehicles', value: '${s.activeVehicles}', icon: Icons.drive_eta_outlined),
            StatCard(label: 'Revenue today', value: inr(s.revenueToday), icon: Icons.currency_rupee, color: C.successDot),
            StatCard(label: 'Revenue this month', value: inr(s.revenueMonth), icon: Icons.calendar_month_outlined, color: C.successDot),
          ]),
          const SizedBox(height: 20),
          LayoutBuilder(builder: (context, c) {
            final occupancy = _OccupancyCard(s);
            final revenue = const _RevenueCard();
            if (c.maxWidth < 900) {
              return Column(children: [occupancy, const SizedBox(height: 16), revenue]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 4, child: occupancy),
              const SizedBox(width: 16),
              Expanded(flex: 6, child: revenue),
            ]);
          }),
          const SizedBox(height: 20),
          const _RecentBookings(),
        ]),
      ),
    );
  }
}

class _OccupancyCard extends StatelessWidget {
  final AdminStats s;
  const _OccupancyCard(this.s);

  @override
  Widget build(BuildContext context) {
    final total = s.totalSlots == 0 ? 1 : s.totalSlots;
    int pct(int v) => (v * 100 / total).round();
    final empty = s.totalSlots == 0;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Parking occupancy', style: T.h3()),
        Text('Right now, including bookings starting within the hour', style: T.small()),
        const SizedBox(height: 16),
        SizedBox(
          height: 190,
          child: Stack(alignment: Alignment.center, children: [
            PieChart(PieChartData(
              sectionsSpace: 3,
              centerSpaceRadius: 62,
              sections: empty
                  ? [PieChartSectionData(value: 1, color: C.greyContainer, title: '', radius: 24)]
                  : [
                      PieChartSectionData(value: s.available.toDouble(), color: C.successDot, title: '', radius: 24),
                      PieChartSectionData(value: s.occupied.toDouble(), color: C.errorDot, title: '', radius: 24),
                      PieChartSectionData(value: s.reserved.toDouble(), color: C.warningDot, title: '', radius: 24),
                      PieChartSectionData(value: s.maintenance.toDouble(), color: C.grey, title: '', radius: 24),
                    ],
            )),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text(empty ? '0%' : '${pct(s.occupied + s.reserved)}%', style: T.h1()),
              Text('in use', style: T.small()),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        _bar('Available', s.available, total, C.successDot, pct(s.available)),
        _bar('Occupied', s.occupied, total, C.errorDot, pct(s.occupied)),
        _bar('Reserved', s.reserved, total, C.warningDot, pct(s.reserved)),
        if (s.maintenance > 0) _bar('Maintenance', s.maintenance, total, C.grey, pct(s.maintenance)),
      ]),
    );
  }

  Widget _bar(String label, int v, int total, Color c, int pct) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(children: [
          Row(children: [
            Text(label, style: T.body()),
            const Spacer(),
            Text('$v  •  $pct%', style: T.label()),
          ]),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: v / total, minHeight: 8, color: c, backgroundColor: C.surfaceMid),
          ),
        ]),
      );
}

class _RevenueCard extends ConsumerWidget {
  const _RevenueCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_weeklyRevenueProvider);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Revenue, last 7 days', style: T.h3()),
        const SizedBox(height: 16),
        SizedBox(
          height: 250,
          child: AsyncBody<List<RevenueRow>>(
            value: async,
            onRetry: () => ref.invalidate(_weeklyRevenueProvider),
            builder: (rows) {
              final today = DateTime.now();
              final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day).subtract(Duration(days: i))];
              final totals = [
                for (final d in days)
                  rows.where((r) => r.at.year == d.year && r.at.month == d.month && r.at.day == d.day).fold<double>(0, (a, r) => a + r.revenue),
              ];
              final maxV = totals.fold<double>(0, (a, b) => b > a ? b : a);
              return BarChart(BarChartData(
                maxY: maxV == 0 ? 100 : maxV * 1.2,
                alignment: BarChartAlignment.spaceAround,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (_) => const FlLine(color: C.surfaceMid, strokeWidth: 1)),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 48,
                      getTitlesWidget: (v, meta) => Text(NumberFormat.compact(locale: 'en_IN').format(v), style: T.small()),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (v, meta) {
                        final i = v.toInt();
                        if (i < 0 || i >= days.length) return const SizedBox.shrink();
                        return Padding(padding: const EdgeInsets.only(top: 8), child: Text(DateFormat('E').format(days[i]), style: T.small()));
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(inr(rod.toY), T.label(Colors.white)),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < totals.length; i++)
                    BarChartGroupData(x: i, barRods: [
                      BarChartRodData(toY: totals[i], width: 22, color: i == totals.length - 1 ? C.secondary : C.primaryContainer, borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
                    ]),
                ],
              ));
            },
          ),
        ),
      ]),
    );
  }
}

class _RecentBookings extends ConsumerWidget {
  const _RecentBookings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_recentBookingsProvider);
    return AppCard(
      padding: const EdgeInsets.all(0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Row(children: [
            Expanded(child: Text('Recent bookings', style: T.h3())),
            TextButton(onPressed: () => ref.read(adminPageProvider.notifier).state = 'bookings', child: const Text('View all')),
          ]),
        ),
        AsyncBody<List<Booking>>(
          value: async,
          builder: (items) {
            if (items.isEmpty) return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No bookings yet')));
            return Column(children: [
              for (final b in items)
                ListTile(
                  title: Row(children: [Text(b.code, style: T.mono()), const SizedBox(width: 10), StatusChip.of(b.displayStatus)]),
                  subtitle: Text('${b.customerName} • ${b.vehicleNumber} • ${b.locationName}', style: T.small(), overflow: TextOverflow.ellipsis),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(inr(b.finalAmount), style: T.label()),
                    Text(fmtDT(b.createdAt), style: T.small()),
                  ]),
                ),
            ]);
          },
        ),
      ]),
    );
  }
}
