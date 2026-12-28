import 'dart:async';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/network_error.dart';
import '../../../core/widgets/widgets.dart';
import '../../mess/domain/mess.dart';
import '../domain/accounts.dart';
import 'accounts_controller.dart';

String fmtBn(double value) {
  const digits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return value.toStringAsFixed(2).split('').map((c) {
    final i = int.tryParse(c);
    return i == null ? c : digits[i];
  }).join();
}

/// Warning popup before deleting an entry. Returns true only when
/// the user taps the red confirm button.
Future<bool> confirmDeleteEntry(BuildContext context, String detail) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      icon: Container(
        width: 56,
        height: 56,
        decoration: const BoxDecoration(
          color: AppColors.errorSoft,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.delete_outline,
          color: AppColors.error,
          size: 28,
        ),
      ),
      title: const Text('মুছে ফেলবেন?', textAlign: TextAlign.center),
      content: Text(
        '$detail\n\nমুছে ফেললে এই হিসাব আর থাকবে না।',
        textAlign: TextAlign.center,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('বাতিল'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('মুছে ফেলুন'),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// All recent entries; manager can delete (locked month rejects).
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
      '${entry.title} — ${fmtBn(entry.amount)}\nতারিখ: ${entry.date}',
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('হিসাব মুছে ফেলা হয়েছে'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'ফিরিয়ে আনুন',
          onPressed: () {
            _deleteTimers[key]?.cancel();
            _deleteTimers.remove(key);
            if (mounted) setState(() => _hiddenIds.remove(key));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.mess.canAddEntries;
    return Scaffold(
      appBar: AppBar(title: const Text('হিসাবের ইতিহাস')),
      body: FutureBuilder<List<AccountEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'হিসাব আনা যায়নি',
                  message: friendlyErrorMessage(snapshot.error!),
                  onRetry: () => setState(() {
                    _future = widget.accountsController.history(widget.mess.id);
                  }),
                ),
              ),
            );
          }
          final entries = (snapshot.data ?? const [])
              .where((e) => !_hiddenIds.contains('${e.table}:${e.id}'))
              .toList();
          if (entries.isEmpty) {
            return const Center(child: Text('এখনো কোনো হিসাব যোগ হয়নি'));
          }
          return ListView.separated(
            key: const PageStorageKey('history'),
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
                    entry.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(entry.date),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        fmtBn(entry.amount),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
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
      appBar: AppBar(title: const Text('মাসিক রিপোর্ট')),
      body: FutureBuilder<List<MemberBalance>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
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
          return ListView(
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
                                ? 'পাওনা ${fmtBn(row.balance)}'
                                : 'বাকি ${fmtBn(-row.balance)}',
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
                        'মিল ${fmtBn(row.meals)}  •  জমা ${fmtBn(row.deposits)}  •  খরচ ${fmtBn(row.cost)}',
                        style: const TextStyle(color: AppColors.textSecondary),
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
                      '${row.name}, মিল ${row.meals}, জমা ${row.deposits}, '
                          'খরচ ${row.cost}, ব্যালান্স ${row.balance}',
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
          );
        },
      ),
    );
  }
}

/// Shared by মাসিক রিপোর্ট and বিস্তারিত হিসাব PDF buttons.
Future<void> shareMonthlyPdf(Mess mess, List<MemberBalance> rows) async {
  final fontData = await rootBundle.load(
    'assets/fonts/HindSiliguri-Regular.ttf',
  );
  final boldData = await rootBundle.load('assets/fonts/HindSiliguri-Bold.ttf');
  final font = pw.Font.ttf(fontData);
  final bold = pw.Font.ttf(boldData);
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('মিল আড্ডা', style: pw.TextStyle(font: bold, fontSize: 26)),
          pw.SizedBox(height: 4),
          pw.Text(
            '${mess.name} — মাসিক রিপোর্ট',
            style: pw.TextStyle(font: font, fontSize: 15),
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: ['সদস্য', 'মিল', 'জমা', 'খরচ', 'ব্যালান্স'],
            data: [
              for (final row in rows)
                [
                  row.name.isEmpty ? 'সদস্য' : row.name,
                  fmtBn(row.meals),
                  fmtBn(row.deposits),
                  fmtBn(row.cost),
                  row.balance >= 0
                      ? 'পাওনা ${fmtBn(row.balance)}'
                      : 'বাকি ${fmtBn(-row.balance)}',
                ],
            ],
            headerStyle: pw.TextStyle(font: bold, fontSize: 12),
            cellStyle: pw.TextStyle(font: font, fontSize: 12),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFFFF3E8),
            ),
            cellPadding: const pw.EdgeInsets.all(8),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'হিসাব সহজ, মেস নিশ্চিন্ত',
            style: pw.TextStyle(font: font, fontSize: 12),
          ),
        ],
      ),
    ),
  );
  await Printing.sharePdf(
    bytes: await doc.save(),
    filename: 'mil-adda-report.pdf',
  );
}
