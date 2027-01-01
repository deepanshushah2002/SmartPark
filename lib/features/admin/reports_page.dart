import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xl;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_common.dart';

class _ReportData {
  final List<RevenueRow> yearRevenue;
  final List<Booking> bookings;
  _ReportData(this.yearRevenue, this.bookings);
}

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});
  @override
  ConsumerState<ReportsPage> createState() => _ReportsState();
}

class _ReportsState extends ConsumerState<ReportsPage> {
  String _range = '30d'; // 7d | 30d | month | year
  late Future<_ReportData> _future;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  DateTime get _from {
    final t = _today;
    switch (_range) {
      case '7d':
        return t.subtract(const Duration(days: 6));
      case 'month':
        return DateTime(t.year, t.month, 1);
      case 'year':
        return DateTime(t.year, 1, 1);
      default:
        return t.subtract(const Duration(days: 29));
    }
  }

  Future<_ReportData> _load() async {
    final repo = ref.read(repoProvider);
    final loc = ref.read(scopeLocationProvider);
    final tomorrow = _today.add(const Duration(days: 1));
    final yearStart = DateTime(_today.year, 1, 1);
    final rev = await repo.revenueRows(yearStart, tomorrow, locationId: loc);
    final bk = await repo.adminBookings(locationId: loc, from: _from, limit: 5000);
    return _ReportData(rev, bk);
  }

  void _reload() => setState(() => _future = _load());

  String get _rangeLabel => switch (_range) {
        '7d' => 'Last 7 days',
        'month' => 'This month',
        'year' => 'This year',
        _ => 'Last 30 days',
      };

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(scopeLocationProvider, (_, __) => _reload());
    return AdminPage(
      title: 'Revenue & reports',
      subtitle: 'Revenue counts bookings with confirmed payments. Unpaid bookings are not included.',
      actions: [
        ChipFilter<String>(
          options: const [('7d', '7 days'), ('30d', '30 days'), ('month', 'This month'), ('year', 'This year')],
          value: _range,
          onChanged: (v) {
            if (v == _range) return;
            setState(() {
              _range = v;
              _future = _load();
            });
          },
        ),
      ],
      child: FutureBuilder<_ReportData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) return ErrorView(snap.error!, onRetry: _reload);
          return _content(snap.data!);
        },
      ),
    );
  }

  double _sum(Iterable<RevenueRow> r) => r.fold<double>(0, (a, b) => a + b.revenue);

  Widget _content(_ReportData d) {
    final t = _today;
    final weekStart = t.subtract(const Duration(days: 6));
    final monthStart = DateTime(t.year, t.month, 1);
    final inRange = d.yearRevenue.where((r) => !r.at.isBefore(_from)).toList();

    final daily = _sum(d.yearRevenue.where((r) => !r.at.isBefore(t)));
    final weekly = _sum(d.yearRevenue.where((r) => !r.at.isBefore(weekStart)));
    final monthly = _sum(d.yearRevenue.where((r) => !r.at.isBefore(monthStart)));
    final yearly = _sum(d.yearRevenue);

    final online = inRange.where((r) => r.bookingType == 'online');
    final offline = inRange.where((r) => r.bookingType == 'offline');
    final two = inRange.where((r) => r.vehicleType == 'two_wheeler');
    final four = inRange.where((r) => r.vehicleType == 'four_wheeler');

    // revenue and booking buckets (days, or months for the yearly view)
    final monthly_ = _range == 'year';
    final buckets = <DateTime>[];
    if (monthly_) {
      for (var m = 1; m <= t.month; m++) {
        buckets.add(DateTime(t.year, m, 1));
      }
    } else {
      for (var d0 = _from; !d0.isAfter(t); d0 = d0.add(const Duration(days: 1))) {
        buckets.add(d0);
      }
    }
    bool same(DateTime a, DateTime b) => monthly_ ? (a.year == b.year && a.month == b.month) : (a.year == b.year && a.month == b.month && a.day == b.day);
    final revSeries = [for (final b in buckets) _sum(inRange.where((r) => same(r.at, b)))];
    final bookSeries = [for (final b in buckets) d.bookings.where((x) => same(x.createdAt, b)).length.toDouble()];
    final label = monthly_ ? DateFormat('MMM') : DateFormat('d MMM');

    // location-wise revenue
    final byLoc = <String, double>{};
    for (final r in inRange) {
      byLoc[r.locationName] = (byLoc[r.locationName] ?? 0) + r.revenue;
    }
    final locEntries = byLoc.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    // busiest entry hours
    final hours = List<double>.filled(24, 0);
    for (final b in d.bookings.where((b) => b.status != 'cancelled')) {
      hours[b.startTime.hour] += 1;
    }

    final twoCount = d.bookings.where((b) => b.vehicleType == 'two_wheeler').length;
    final fourCount = d.bookings.where((b) => b.vehicleType == 'four_wheeler').length;

    final rangeRevenue = _sum(inRange);
    final rangeBookings = d.bookings.length;
    final avg = inRange.isEmpty ? 0.0 : rangeRevenue / inRange.length;
    final fromLabel = DateFormat('d MMM y').format(_from);
    final toLabel = DateFormat('d MMM y').format(t);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // These three follow the filter on the top right.
      Text('$_rangeLabel  ($fromLabel to $toLabel)', style: T.h3()),
      const SizedBox(height: 10),
      ResponsiveGrid(minWidth: 230, children: [
        StatCard(label: 'Revenue • $_rangeLabel', value: inr(rangeRevenue), icon: Icons.account_balance_wallet_outlined, color: C.secondary, sub: '${inRange.length} paid bookings'),
        StatCard(label: 'Bookings made • $_rangeLabel', value: '$rangeBookings', icon: Icons.confirmation_number_outlined, color: C.primary),
        StatCard(label: 'Average per paid booking', value: inr(avg), icon: Icons.trending_up, color: C.secondary),
      ]),
      const SizedBox(height: 20),
      Text('Quick totals (always the same, not affected by the filter)', style: T.small(C.onSurfaceVariant)),
      const SizedBox(height: 8),
      ResponsiveGrid(minWidth: 230, children: [
        StatCard(label: 'Revenue today', value: inr(daily), icon: Icons.today_outlined, color: C.successDot),
        StatCard(label: 'Last 7 days', value: inr(weekly), icon: Icons.date_range_outlined, color: C.successDot),
        StatCard(label: 'This month', value: inr(monthly), icon: Icons.calendar_month_outlined, color: C.successDot),
        StatCard(label: 'This year', value: inr(yearly), icon: Icons.event_note_outlined, color: C.successDot),
      ]),
      const SizedBox(height: 16),
      ResponsiveGrid(minWidth: 230, children: [
        StatCard(label: 'Online revenue • $_rangeLabel', value: inr(_sum(online)), icon: Icons.phone_iphone, color: C.secondary, sub: '${online.length} bookings'),
        StatCard(label: 'Walk-in revenue • $_rangeLabel', value: inr(_sum(offline)), icon: Icons.directions_walk, color: C.secondary, sub: '${offline.length} bookings'),
        StatCard(label: 'Two wheeler revenue', value: inr(_sum(two)), icon: Icons.two_wheeler, color: C.warningDot, sub: '${two.length} bookings'),
        StatCard(label: 'Four wheeler revenue', value: inr(_sum(four)), icon: Icons.directions_car, color: C.warningDot, sub: '${four.length} bookings'),
      ]),
      const SizedBox(height: 16),
      ResponsiveGrid(minWidth: 480, children: [
        _chartCard('Revenue • $_rangeLabel', _lineChart(buckets, revSeries, label, C.secondary, money: true)),
        _chartCard('Booking trends • $_rangeLabel', _barChart(buckets, bookSeries, label, C.primaryContainer)),
        _chartCard('Two wheeler vs four wheeler', _vehiclePie(twoCount, fourCount)),
        _chartCard('Busiest entry hours', _hoursChart(hours)),
      ]),
      const SizedBox(height: 16),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Revenue by parking location • $_rangeLabel', style: T.h3()),
          const SizedBox(height: 12),
          if (locEntries.isEmpty)
            Text('No revenue in this period.', style: T.body(C.onSurfaceVariant))
          else
            for (final e in locEntries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(children: [
                  Row(children: [Expanded(child: Text(e.key, style: T.body(), overflow: TextOverflow.ellipsis)), Text(inr(e.value), style: T.label())]),
                  const SizedBox(height: 4),
                  ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: locEntries.first.value == 0 ? 0 : e.value / locEntries.first.value, minHeight: 8, color: C.secondary, backgroundColor: C.surfaceMid)),
                ]),
              ),
        ]),
      ),
      const SizedBox(height: 16),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Export bookings • $_rangeLabel', style: T.h3()),
          const SizedBox(height: 4),
          Text('${d.bookings.length} bookings, with amounts and payment status.', style: T.body(C.onSurfaceVariant)),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            AppButton('PDF', icon: Icons.picture_as_pdf_outlined, expand: false, loading: _exporting, onPressed: d.bookings.isEmpty ? null : () => _export('pdf', d.bookings)),
            AppButton('Excel', icon: Icons.table_chart_outlined, expand: false, outlined: true, onPressed: d.bookings.isEmpty || _exporting ? null : () => _export('xlsx', d.bookings)),
            AppButton('CSV', icon: Icons.description_outlined, expand: false, outlined: true, onPressed: d.bookings.isEmpty || _exporting ? null : () => _export('csv', d.bookings)),
          ]),
        ]),
      ),
    ]);
  }

  // ------------------------------------------------------------- charts
  Widget _chartCard(String title, Widget chart) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: T.h3()),
          const SizedBox(height: 16),
          SizedBox(height: 240, child: chart),
        ]),
      );

  FlTitlesData _titles(int n, String Function(int) bottom) {
    final step = (n / 6).ceil().clamp(1, 1000).toDouble();
    return FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 44,
          getTitlesWidget: (v, m) => Text(NumberFormat.compact(locale: 'en_IN').format(v), style: T.small()),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 28,
          interval: step,
          getTitlesWidget: (v, m) {
            final i = v.toInt();
            if (i < 0 || i >= n || v != i.toDouble()) return const SizedBox.shrink();
            return Padding(padding: const EdgeInsets.only(top: 8), child: Text(bottom(i), style: T.small()));
          },
        ),
      ),
    );
  }

  Widget _lineChart(List<DateTime> b, List<double> v, DateFormat f, Color c, {bool money = false}) {
    final maxV = v.fold<double>(0, (a, x) => x > a ? x : a);
    return LineChart(LineChartData(
      minY: 0,
      maxY: maxV == 0 ? 100 : maxV * 1.2,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => const FlLine(color: C.surfaceMid, strokeWidth: 1)),
      titlesData: _titles(b.length, (i) => f.format(b[i])),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipItems: (spots) => [for (final s in spots) LineTooltipItem('${f.format(b[s.x.toInt()])}\n${money ? inr(s.y) : s.y.toStringAsFixed(0)}', T.labelSm(Colors.white))],
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: [for (var i = 0; i < v.length; i++) FlSpot(i.toDouble(), v[i])],
          isCurved: true,
          color: c,
          barWidth: 3,
          dotData: FlDotData(show: v.length <= 14),
          belowBarData: BarAreaData(show: true, color: c.withValues(alpha: 0.12)),
        ),
      ],
    ));
  }

  Widget _barChart(List<DateTime> b, List<double> v, DateFormat f, Color c) {
    final maxV = v.fold<double>(0, (a, x) => x > a ? x : a);
    return BarChart(BarChartData(
      maxY: maxV == 0 ? 5 : maxV * 1.2,
      alignment: BarChartAlignment.spaceAround,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => const FlLine(color: C.surfaceMid, strokeWidth: 1)),
      titlesData: _titles(b.length, (i) => f.format(b[i])),
      barTouchData: BarTouchData(touchTooltipData: BarTouchTooltipData(getTooltipItem: (g, gi, r, ri) => BarTooltipItem('${f.format(b[g.x])}\n${r.toY.toStringAsFixed(0)} bookings', T.labelSm(Colors.white)))),
      barGroups: [
        for (var i = 0; i < v.length; i++)
          BarChartGroupData(x: i, barRods: [BarChartRodData(toY: v[i], width: b.length > 20 ? 6 : 14, color: c, borderRadius: const BorderRadius.vertical(top: Radius.circular(4)))]),
      ],
    ));
  }

  Widget _hoursChart(List<double> h) {
    final maxV = h.fold<double>(0, (a, x) => x > a ? x : a);
    return BarChart(BarChartData(
      maxY: maxV == 0 ? 5 : maxV * 1.2,
      alignment: BarChartAlignment.spaceAround,
      borderData: FlBorderData(show: false),
      gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => const FlLine(color: C.surfaceMid, strokeWidth: 1)),
      titlesData: _titles(24, (i) => i == 0 ? '12a' : (i == 12 ? '12p' : (i < 12 ? '${i}a' : '${i - 12}p'))),
      barTouchData: BarTouchData(touchTooltipData: BarTouchTooltipData(getTooltipItem: (g, gi, r, ri) => BarTooltipItem('${g.x}:00\n${r.toY.toStringAsFixed(0)} entries', T.labelSm(Colors.white)))),
      barGroups: [
        for (var i = 0; i < 24; i++) BarChartGroupData(x: i, barRods: [BarChartRodData(toY: h[i], width: 8, color: C.warningDot, borderRadius: const BorderRadius.vertical(top: Radius.circular(3)))]),
      ],
    ));
  }

  Widget _vehiclePie(int two, int four) {
    final total = two + four;
    if (total == 0) return const Center(child: Text('No bookings in this period'));
    return Row(children: [
      Expanded(
        child: PieChart(PieChartData(sectionsSpace: 3, centerSpaceRadius: 46, sections: [
          PieChartSectionData(value: two.toDouble(), color: C.warningDot, title: '${(two * 100 / total).round()}%', radius: 38, titleStyle: T.labelSm(Colors.white)),
          PieChartSectionData(value: four.toDouble(), color: C.secondary, title: '${(four * 100 / total).round()}%', radius: 38, titleStyle: T.labelSm(Colors.white)),
        ])),
      ),
      Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        _legend('Two wheeler', '$two', C.warningDot),
        const SizedBox(height: 10),
        _legend('Four wheeler', '$four', C.secondary),
      ]),
      const SizedBox(width: 12),
    ]);
  }

  Widget _legend(String l, String v, Color c) => Row(children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Text('$l  ', style: T.body()),
        Text(v, style: T.label()),
      ]);

  // ------------------------------------------------------------- exports
  static const _headers = [
    'Booking ID', 'Customer', 'Mobile', 'Vehicle number', 'Vehicle type', 'Slot', 'Booking type', 'Location',
    'Booked on', 'Entry', 'Expected exit', 'Amount (INR)', 'Payment status', 'Booking status',
  ];

  List<List<String>> _rows(List<Booking> bs) => [
        for (final b in bs)
          [
            b.code, b.customerName, b.customerMobile, b.vehicleNumber, vehicleLabel(b.vehicleType), b.slotCode,
            b.isOnline ? 'Online' : 'Walk-in', b.locationName, fmtDT(b.createdAt), fmtDT(b.startTime), fmtDT(b.endTime),
            b.finalAmount.toStringAsFixed(2), statusLabel(b.paymentStatus), statusLabel(b.displayStatus),
          ],
      ];

  Future<void> _export(String kind, List<Booking> bs) async {
    setState(() => _exporting = true);
    final stamp = DateFormat('yyyyMMdd-HHmm').format(DateTime.now());
    final base = 'smartpark-bookings-$stamp';
    try {
      final rows = _rows(bs);
      if (kind == 'csv') {
        final csv = const ListToCsvConverter().convert([_headers, ...rows]);
        final bytes = Uint8List.fromList(utf8.encode('﻿$csv'));
        await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'text/csv', name: '$base.csv')], fileNameOverrides: ['$base.csv']);
      } else if (kind == 'xlsx') {
        final book = xl.Excel.createExcel();
        book.rename('Sheet1', 'Bookings');
        final sheet = book['Bookings'];
        sheet.appendRow([for (final h in _headers) xl.TextCellValue(h)]);
        for (var i = 0; i < rows.length; i++) {
          final r = rows[i];
          sheet.appendRow([
            for (var c = 0; c < r.length; c++) c == 11 ? xl.DoubleCellValue(bs[i].finalAmount) : xl.TextCellValue(r[c]),
          ]);
        }
        final out = book.encode();
        if (out == null) throw Exception('Could not build the Excel file');
        await Share.shareXFiles(
          [XFile.fromData(Uint8List.fromList(out), mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', name: '$base.xlsx')],
          fileNameOverrides: ['$base.xlsx'],
        );
      } else {
        final doc = pw.Document(title: 'SmartPark bookings report');
        final total = bs.fold<double>(0, (a, b) => a + b.finalAmount);
        final cols = [0, 1, 3, 5, 6, 9, 11, 12, 13];
        doc.addPage(pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(28),
          build: (ctx) => [
            pw.Text('SmartPark bookings report', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text('$_rangeLabel  |  ${bs.length} bookings  |  Total Rs. ${total.toStringAsFixed(2)}  |  Generated ${fmtDT(DateTime.now())}', style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: [for (final c in cols) _headers[c]],
              data: [for (final r in rows) [for (final c in cols) r[c]]],
              headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF001428)),
              cellStyle: const pw.TextStyle(fontSize: 7.5),
              cellAlignment: pw.Alignment.centerLeft,
              rowDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5))),
            ),
          ],
        ));
        await Printing.sharePdf(bytes: await doc.save(), filename: '$base.pdf');
      }
    } catch (e) {
      if (mounted) toast(context, 'Export failed: ${errMsg(e)}', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}
