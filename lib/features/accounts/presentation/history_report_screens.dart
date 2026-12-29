import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/motion.dart';
import '../../../core/network_error.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/widgets/widgets.dart';
import '../../mess/domain/mess.dart';
import '../domain/accounts.dart';
import 'accounts_controller.dart';

/// Warning popup before deleting an entry. Returns true only when
/// the user taps the red confirm button.
Future<bool> confirmDeleteEntry(BuildContext context, String detail) {
  return showConfirmDialog(
    context,
    icon: Icons.delete_outline,
    iconColor: AppColors.error,
    iconBackground: AppColors.errorSoft,
    title: 'মুছে ফেলবেন?',
    detail: detail,
    warning: 'মুছে ফেললে এই হিসাব আর থাকবে না।',
    confirmLabel: 'মুছে ফেলুন',
    confirmColor: AppColors.error,
  );
}

/// Entries of the viewed period/month (the dashboard
/// selection, steppable with the month arrows like বিস্তারিত
/// হিসাব); manager can delete (locked month rejects).
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.mess,
    required this.accountsController,
  });

  final Mess mess;
  final AccountsController accountsController;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<AccountEntry>> _future;

  /// Entries hidden while their undo window runs; the real delete
  /// happens after 5 seconds unless undone.
  final Set<String> _hiddenIds = {};
  final Map<String, Timer> _deleteTimers = {};

  @override
  void initState() {
    super.initState();
    _future = widget.accountsController.history(widget.mess.id);
  }

  void _reload() {
    setState(() {
      _future = widget.accountsController.history(widget.mess.id);
    });
  }

  /// Month arrows step the calendar month and clear any picked
  /// period, exactly like the detailed screen; forward from a
  /// closed period in the current month lands on চলমান.
  void _changeMonth(int delta) {
    if (widget.accountsController.changeMonth(delta)) _reload();
  }

  /// Month/period picker, same as the dashboard's: চলমান মাস,
  /// every accounting period (বন্ধ মাস ones included — 2-3
  /// periods can share one calendar month, so the arrows alone
  /// cannot reach each of them), then the previous calendar
  /// months. Picking a period filters history by that
  /// period_id through the shared controller selection.
  Future<void> _showPeriodPicker() async {
    final accounts = widget.accountsController;
    final periodsFuture = accounts.periods(widget.mess.id);
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);

    void pick(VoidCallback select) {
      select();
      Navigator.of(context).pop();
      _reload();
    }

    Widget tile({
      required IconData icon,
      required String title,
      String? subtitle,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: AppColors.primaryDark, size: 21),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textBlack,
          ),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle,
                style: const TextStyle(color: AppColors.textBlack),
              ),
        trailing: selected
            ? const Icon(Icons.check_circle, color: AppColors.primary)
            : null,
        onTap: onTap,
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: instantSheetAnimationStyle(context),
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 18),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
                child: Text(
                  'মাস বেছে নিন',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textBlack,
                  ),
                ),
              ),
              tile(
                icon: Icons.calendar_month,
                title: 'চলমান মাস',
                subtitle: formatBanglaMonth(currentMonth),
                selected:
                    !accounts.hasSelectedPeriod && accounts.isCurrentMonth,
                onTap: () => pick(() => accounts.selectMonth(currentMonth)),
              ),
              FutureBuilder<List<AccountingPeriod>>(
                future: periodsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const ListTile(
                      leading: SizedBox(
                        width: 42,
                        height: 42,
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                      title: Text('বন্ধ মাসের তালিকা আনা হচ্ছে…'),
                    );
                  }
                  if (snapshot.hasError) {
                    return ListTile(
                      leading: const Icon(
                        Icons.error_outline,
                        color: AppColors.error,
                      ),
                      title: const Text('বন্ধ মাসের তালিকা আনা যায়নি'),
                      subtitle: Text(
                        snapshot.error is AccountsFailure
                            ? (snapshot.error! as AccountsFailure).message
                            : 'আবার চেষ্টা করুন।',
                      ),
                    );
                  }
                  final periods = snapshot.data ?? const [];
                  return Column(
                    children: [
                      for (final period in periods)
                        tile(
                          icon: period.isClosed
                              ? Icons.lock_outline
                              : Icons.play_circle_outline,
                          title: AccountsController.periodLabel(period),
                          selected: accounts.selectedPeriod?.id == period.id,
                          onTap: () =>
                              pick(() => accounts.selectPeriod(period)),
                        ),
                    ],
                  );
                },
              ),
              for (var i = 1; i <= 6; i++)
                () {
                  final month = DateTime(now.year, now.month - i);
                  return tile(
                    icon: Icons.history,
                    title: formatBanglaMonth(month),
                    subtitle: 'আগের মাস',
                    selected:
                        !accounts.hasSelectedPeriod &&
                        accounts.selectedMonth == month,
                    onTap: () => pick(() => accounts.selectMonth(month)),
                  );
                }(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    // Leaving the screen commits pending deletes immediately.
    for (final timer in _deleteTimers.values) {
      timer.cancel();
    }
    for (final key in _hiddenIds) {
      final parts = key.split(':');
      widget.accountsController.deleteEntryById(
        widget.mess.id,
        parts[0],
        parts[1],
      );
    }
    super.dispose();
  }

  Future<void> _delete(AccountEntry entry) async {
    final yes = await confirmDeleteEntry(
      context,
      '${entry.title} — ${entry.memberName} — ${formatAmount(entry.amount)}\nতারিখ: ${formatBanglaDateText(entry.date)}',
    );
    if (!yes || !mounted) return;
    final key = '${entry.table}:${entry.id}';
    setState(() => _hiddenIds.add(key));
    _deleteTimers[key]?.cancel();
    _deleteTimers[key] = Timer(const Duration(seconds: 5), () async {
      _deleteTimers.remove(key);
      final ok = await widget.accountsController.deleteEntry(
        widget.mess.id,
        entry,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _hiddenIds.remove(key));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.accountsController.errorMessage ?? 'মোছা যায়নি',
            ),
          ),
        );
      }
    });
    showCompactSnackBar(
      context,
      message: 'হিসাব মুছে ফেলা হয়েছে',
      actionLabel: 'ফিরিয়ে আনুন',
      duration: const Duration(seconds: 5),
      onAction: () {
        _deleteTimers[key]?.cancel();
        _deleteTimers.remove(key);
        if (mounted) setState(() => _hiddenIds.remove(key));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.mess.canAddEntries;
    final accounts = widget.accountsController;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('হিসাবের ইতিহাস'),
            // Tapping the viewed month/period label opens the
            // picker (চলমান + every বন্ধ মাস + আগের মাস).
            InkWell(
              onTap: _showPeriodPicker,
              borderRadius: BorderRadius.circular(8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      accounts.viewFullLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_drop_down,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: 'মাস বেছে নিন',
            onPressed: _showPeriodPicker,
          ),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: 'আগের মাস',
            onPressed: () => _changeMonth(-1),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'পরের মাস',
            onPressed: accounts.isCurrentMonth ? null : () => _changeMonth(1),
          ),
        ],
      ),
      body: FutureBuilder<List<AccountEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: ListSkeleton(),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'হিসাব আনা যায়নি',
                  message: friendlyErrorMessage(snapshot.error!),
                  onRetry: _reload,
                ),
              ),
            );
          }
          final entries = (snapshot.data ?? const [])
              .where((e) => !_hiddenIds.contains('${e.table}:${e.id}'))
              .toList();
          if (entries.isEmpty) {
            return const Center(child: Text('এই মাসে কোনো হিসাব নেই'));
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              final f = widget.accountsController.history(widget.mess.id);
              setState(() => _future = f);
              await f;
            },
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              // Per-view scroll position: stepping months must
              // not inherit the previous view's offset.
              key: PageStorageKey('history-${accounts.viewFullLabel}'),
              padding: const EdgeInsets.all(18),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: ListTile(
                    title: Text(
                      entry.memberName.isEmpty
                          ? entry.title
                          : '${entry.title} — ${entry.memberName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textBlack,
                      ),
                    ),
                    subtitle: Text(
                      formatBanglaDateText(entry.date),
                      style: TextStyle(color: AppColors.textBlack),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formatAmount(entry.amount),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textBlack,
                          ),
                        ),
                        if (isManager)
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: AppColors.error,
                            ),
                            onPressed: () => _delete(entry),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Monthly per-member report with copy-as-text (CSV-style) export.
class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.mess,
    required this.accountsController,
  });

  final Mess mess;
  final AccountsController accountsController;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late Future<List<MemberBalance>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.accountsController.memberBalances(widget.mess.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'মাসিক রিপোর্ট — ${widget.accountsController.viewFullLabel}',
        ),
      ),
      body: FutureBuilder<List<MemberBalance>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: ListSkeleton(),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'রিপোর্ট আনা যায়নি',
                  message: friendlyErrorMessage(snapshot.error!),
                  onRetry: () => setState(() {
                    _future = widget.accountsController.memberBalances(
                      widget.mess.id,
                    );
                  }),
                ),
              ),
            );
          }
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) {
            return const Center(child: Text('এই মাসে কোনো হিসাব নেই'));
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              final f = widget.accountsController.memberBalances(
                widget.mess.id,
              );
              setState(() => _future = f);
              await f;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              key: const PageStorageKey('report'),
              padding: const EdgeInsets.all(18),
              children: [
                for (final row in rows)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                row.name.isEmpty ? 'সদস্য' : row.name,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              row.balance >= 0
                                  ? 'পাওনা ${formatAmount(row.balance)}'
                                  : 'বাকি ${formatAmount(-row.balance)}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: row.balance >= 0
                                    ? AppColors.success
                                    : AppColors.error,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'মিল ${formatAmount(row.meals)}  •  জমা ${formatAmount(row.deposits)}  •  খরচ ${formatAmount(row.cost)}',
                          style: TextStyle(color: AppColors.textBlack),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('PDF রিপোর্ট'),
                  onPressed: () => shareMonthlyPdf(widget.mess, rows),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.copy),
                  label: const Text('রিপোর্ট কপি করুন'),
                  onPressed: () async {
                    final text = [
                      '${widget.mess.name} — মাসিক রিপোর্ট',
                      for (final row in rows)
                        '${row.name}, মিল ${formatAmount(row.meals)}, '
                            'জমা ${formatAmount(row.deposits)}, '
                            'খরচ ${formatAmount(row.cost)}, '
                            'ব্যালান্স ${formatAmount(row.balance)}',
                    ].join('\n');
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('রিপোর্ট কপি হয়েছে')),
                      );
                    }
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Shared by মাসিক রিপোর্ট and বিস্তারিত হিসাব PDF buttons.
///
/// The pdf package cannot shape complex Bengali text (মিল renders
/// as মলি), so each page is drawn with Flutter's Canvas/TextPainter
/// — which shapes Hind Siliguri correctly — rendered to a PNG and
/// embedded into the PDF as a full-page image.
Future<void> shareMonthlyPdf(Mess mess, List<MemberBalance> rows) async {
  final doc = pw.Document();
  for (final pageRows in _reportPages(rows)) {
    final png = await renderMonthlyReportPng(mess, pageRows);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.Image(
          pw.MemoryImage(png),
          fit: pw.BoxFit.fill,
          width: PdfPageFormat.a4.width,
          height: PdfPageFormat.a4.height,
        ),
      ),
    );
  }
  await Printing.sharePdf(
    bytes: await doc.save(),
    filename: 'mil-adda-report.pdf',
  );
}

/// Rows that fit on one A4 page under the header.
const int _rowsPerPage = 17;

List<List<MemberBalance>> _reportPages(List<MemberBalance> rows) {
  if (rows.isEmpty) return [const []];
  return [
    for (var i = 0; i < rows.length; i += _rowsPerPage)
      rows.sublist(
        i,
        i + _rowsPerPage > rows.length ? rows.length : i + _rowsPerPage,
      ),
  ];
}

/// Draws one report page at 3x A4 logical size and returns PNG
/// bytes. Exposed for tests so the shaping can be verified.
Future<Uint8List> renderMonthlyReportPng(
  Mess mess,
  List<MemberBalance> rows,
) async {
  const pageW = 595.0;
  const pageH = 842.0;
  const scale = 3.0;
  const margin = 40.0;
  const contentW = pageW - margin * 2;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.scale(scale);

  // Page background.
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, pageW, pageH),
    Paint()..color = AppColors.card,
  );
  // Orange accent bar at the top.
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, pageW, 8),
    Paint()..color = AppColors.primary,
  );

  void drawText(
    String text, {
    required double x,
    required double y,
    required double width,
    double fontSize = 13,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.textPrimary,
    TextAlign align = TextAlign.left,
    int maxLines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'HindSiliguri',
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          height: 1.35,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: width);
    final dx = switch (align) {
      TextAlign.right => x + width - painter.width,
      TextAlign.center => x + (width - painter.width) / 2,
      _ => x,
    };
    painter.paint(canvas, Offset(dx, y));
  }

  // Logo: chevron symbol, same as the app logo.
  canvas.save();
  canvas.translate(margin, 30);
  const MilAddaChevronPainter().paint(canvas, const Size(52, 52));
  canvas.restore();

  drawText(
    'মিল আড্ডা',
    x: margin + 58,
    y: 38,
    width: contentW - 58,
    fontSize: 30,
    weight: FontWeight.w700,
  );
  drawText(
    '${mess.name} — মাসিক রিপোর্ট',
    x: margin,
    y: 92,
    width: contentW,
    fontSize: 16,
    weight: FontWeight.w600,
    color: AppColors.primaryDark,
  );

  // Table.
  const tableTop = 132.0;
  const headerH = 36.0;
  const rowH = 34.0;
  const colFractions = [0.24, 0.12, 0.18, 0.18, 0.28];
  final colX = <double>[];
  var cx = margin;
  for (final f in colFractions) {
    colX.add(cx);
    cx += contentW * f;
  }
  final tableH = headerH + rowH * (rows.isEmpty ? 1 : rows.length);

  // Header background.
  canvas.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromLTWH(margin, tableTop, contentW, headerH),
      topLeft: const Radius.circular(10),
      topRight: const Radius.circular(10),
    ),
    Paint()..color = const Color(0xFFFFF1E6),
  );
  // Alternating row backgrounds.
  for (var i = 0; i < rows.length; i++) {
    if (i.isOdd) {
      canvas.drawRect(
        Rect.fromLTWH(margin, tableTop + headerH + rowH * i, contentW, rowH),
        Paint()..color = AppColors.background,
      );
    }
  }

  const headers = ['সদস্য', 'মিল', 'জমা', 'খরচ', 'ব্যালান্স'];
  for (var c = 0; c < headers.length; c++) {
    drawText(
      headers[c],
      x: colX[c] + 10,
      y: tableTop + 7,
      width: contentW * colFractions[c] - 20,
      fontSize: 13,
      weight: FontWeight.w700,
      align: c == 0 ? TextAlign.left : TextAlign.right,
    );
  }

  if (rows.isEmpty) {
    drawText(
      'এই মাসে কোনো হিসাব নেই',
      x: margin,
      y: tableTop + headerH + 8,
      width: contentW,
      fontSize: 13,
      align: TextAlign.center,
    );
  }
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    final y = tableTop + headerH + rowH * i + 7;
    final cells = [
      row.name.isEmpty ? 'সদস্য' : row.name,
      formatAmount(row.meals),
      formatAmount(row.deposits),
      formatAmount(row.cost),
      row.balance >= 0
          ? 'পাওনা ${formatAmount(row.balance)}'
          : 'বাকি ${formatAmount(-row.balance)}',
    ];
    for (var c = 0; c < cells.length; c++) {
      drawText(
        cells[c],
        x: colX[c] + 10,
        y: y,
        width: contentW * colFractions[c] - 20,
        fontSize: 13,
        weight: c == 0 || c == 4 ? FontWeight.w600 : FontWeight.w400,
        color: c == 4
            ? (row.balance >= 0 ? AppColors.success : AppColors.error)
            : AppColors.textPrimary,
        align: c == 0 ? TextAlign.left : TextAlign.right,
      );
    }
  }

  // Table border and grid lines.
  final borderPaint = Paint()
    ..color = AppColors.border
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(margin, tableTop, contentW, tableH),
      const Radius.circular(10),
    ),
    borderPaint,
  );
  for (var c = 1; c < colX.length; c++) {
    canvas.drawLine(
      Offset(colX[c], tableTop),
      Offset(colX[c], tableTop + tableH),
      borderPaint,
    );
  }
  final rowCount = rows.isEmpty ? 1 : rows.length;
  for (var i = 0; i <= rowCount; i++) {
    final y = tableTop + headerH + rowH * i;
    canvas.drawLine(
      Offset(margin, y),
      Offset(margin + contentW, y),
      borderPaint,
    );
  }

  drawText(
    'হিসাব সহজ, মেস নিশ্চিন্ত',
    x: margin,
    y: pageH - 56,
    width: contentW,
    fontSize: 12,
    color: AppColors.textSecondary,
    align: TextAlign.center,
  );

  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (pageW * scale).round(),
    (pageH * scale).round(),
  );
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  return byteData!.buffer.asUint8List();
}
