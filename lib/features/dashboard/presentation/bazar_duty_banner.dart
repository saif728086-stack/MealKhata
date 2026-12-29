import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/network_error.dart';
import '../../../core/widgets/widgets.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../accounts/data/supabase_accounts_repository.dart';
import '../../accounts/domain/accounts.dart';

/// Home dashboard bazar-duty banner for today.
///
/// The assignee gets a big orange/peach card
/// (`আজ আপনার বাজার আছে` + date + টাকা নিয়ে যাবে amount when
/// the manager set one) with a `বাজার হয়েছে` button that
/// sends a confirm request to the manager; once asked it shows
/// অপেক্ষমাণ, and সম্পন্ন/বাতিল after the manager decides.
/// Everyone else sees one small line
/// (`আজ বাজার: <name>` + status). No duty today = no banner.
///
/// A completed banner can be swiped away (left or right); the
/// dismissed duty ids persist in SharedPreferences, so it
/// stays gone on reopen. A pending/rejected banner never
/// swipes away — the duty still needs action.
///
/// [onConfirm] lets the dashboard route the request through
/// its controller (and refresh); when omitted the banner
/// calls the repository itself so it works unwired. Either
/// way a missing status column degrades to a plain
/// "database update হয়নি" snackbar, never a crash.
class BazarDutyBanner extends StatefulWidget {
  const BazarDutyBanner({
    super.key,
    required this.duties,
    required this.currentUserId,
    this.onTap,
    this.onConfirm,
  });

  final List<BazarDuty> duties;
  final String? currentUserId;
  final VoidCallback? onTap;

  /// Sends the confirm request for [duty]; returns true on
  /// success. The dashboard can pass
  /// `accountsController.requestBazarDutyConfirm` here.
  final Future<bool> Function(BazarDuty duty)? onConfirm;

  @override
  State<BazarDutyBanner> createState() => _BazarDutyBannerState();
}

class _BazarDutyBannerState extends State<BazarDutyBanner> {
  bool _sending = false;

  /// Completed duty ids this phone swiped away.
  final Set<String> _dismissedIds = {};

  static const String _dismissedKey = 'dismissed_completed_bazar_duties';

  @override
  void initState() {
    super.initState();
    _loadDismissed();
  }

  Future<void> _loadDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_dismissedKey) ?? const [];
      if (saved.isEmpty || !mounted) return;
      setState(() => _dismissedIds.addAll(saved));
    } catch (_) {
      // Storage unavailable; dismissal stays session-only.
    }
  }

  Future<void> _dismiss(Iterable<String> dutyIds) async {
    setState(() => _dismissedIds.addAll(dutyIds));
    try {
      final prefs = await SharedPreferences.getInstance();
      // Keep only the latest ids so the list cannot grow
      // forever; old duties never render again anyway.
      final kept = _dismissedIds.toList();
      await prefs.setStringList(
        _dismissedKey,
        kept.length > 60 ? kept.sublist(kept.length - 60) : kept,
      );
    } catch (_) {
      // Session-only dismissal still applies above.
    }
  }

  /// Swipe-away wrapper for a completed banner. The child must
  /// leave the tree on dismiss, which [_dismiss] guarantees by
  /// filtering the duty out of the next build.
  Widget _swipeAway({
    required String keyId,
    required Iterable<String> dutyIds,
    required double radius,
    required Widget child,
  }) {
    Widget background(Alignment alignment) => Container(
      decoration: BoxDecoration(
        color: const Color(0xFFDCFCE7),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: const Icon(Icons.check_circle, color: AppColors.success),
    );
    return Dismissible(
      key: ValueKey('bazar-duty-completed-$keyId'),
      direction: DismissDirection.horizontal,
      background: background(Alignment.centerLeft),
      secondaryBackground: background(Alignment.centerRight),
      onDismissed: (_) => _dismiss(dutyIds),
      child: child,
    );
  }

  /// Local status after a successful request, until the
  /// dashboard reloads today's duties with the real one.
  String? _localStatus;
  String? _localStatusDutyId;

  String _statusOf(BazarDuty duty) =>
      _localStatusDutyId == duty.id && _localStatus != null
      ? _localStatus!
      : duty.status;

  Future<void> _confirm(BazarDuty duty) async {
    if (_sending) return;
    final yes = await showConfirmDialog(
      context,
      icon: Icons.shopping_basket_outlined,
      iconColor: AppColors.primaryDark,
      iconBackground: AppColors.primarySoft,
      title: 'বাজার হয়েছে?',
      detail: 'ম্যানেজারের কাছে অনুমোদনের জন্য যাবে।',
      confirmLabel: 'হ্যাঁ, হয়েছে',
    );
    if (!yes || !mounted) return;
    setState(() => _sending = true);
    try {
      final ok = widget.onConfirm != null
          ? await widget.onConfirm!(duty)
          : await _requestDirectly(duty);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _localStatusDutyId = duty.id;
          _localStatus = BazarDuty.statusConfirmRequested;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ম্যানেজারকে জানানো হয়েছে — অনুমোদনের অপেক্ষায়'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<bool> _requestDirectly(BazarDuty duty) async {
    try {
      await const SupabaseAccountsRepository().requestBazarDutyConfirm(duty.id);
      return true;
    } on AccountsFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
      return false;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(error, fallback: 'জানানো যায়নি'),
            ),
          ),
        );
      }
      return false;
    }
  }

  Widget _statusChip(String status) {
    final (label, fg, bg) = switch (status) {
      BazarDuty.statusConfirmRequested => (
        'অপেক্ষমাণ',
        AppColors.primaryDark,
        Colors.white,
      ),
      BazarDuty.statusCompleted => (
        'সম্পন্ন',
        AppColors.success,
        const Color(0xFFDCFCE7),
      ),
      BazarDuty.statusRejected => (
        'বাতিল',
        AppColors.error,
        AppColors.errorSoft,
      ),
      _ => ('বাকি আছে', AppColors.textSecondary, Colors.white),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duties = [
      for (final duty in widget.duties)
        if (!(_statusOf(duty) == BazarDuty.statusCompleted &&
            _dismissedIds.contains(duty.id)))
          duty,
    ];
    if (duties.isEmpty) return const SizedBox.shrink();
    final mine = duties.where((d) => d.userId == widget.currentUserId).toList();
    final others = duties
        .where((d) => d.userId != widget.currentUserId)
        .toList();

    if (mine.isEmpty) {
      // Small line for everyone who is not on duty.
      final single = others.length == 1 ? others.first : null;
      final line = Material(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.shopping_basket_outlined,
                  size: 18,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'আজ বাজার: '
                    '${others.map((d) => d.displayName).join(', ')}'
                    '${single != null && single.hasAmount ? ' • ${formatAmount(single.bazarAmount!)} টাকা' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textBlack,
                    ),
                  ),
                ),
                if (others.length == 1 &&
                    _statusOf(others.first) != BazarDuty.statusPendingDuty) ...[
                  _statusChip(_statusOf(others.first)),
                  const SizedBox(width: 4),
                ],
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
      );
      // Once every duty shown here is completed the line is
      // just noise: let it swipe away like the big card.
      final allCompleted = others.every(
        (d) => _statusOf(d) == BazarDuty.statusCompleted,
      );
      if (!allCompleted) return line;
      return _swipeAway(
        keyId: others.map((d) => d.id).join('-'),
        dutyIds: others.map((d) => d.id),
        radius: 16,
        child: line,
      );
    }

    final duty = mine.first;
    final status = _statusOf(duty);
    final note = duty.note?.trim();
    final canConfirm =
        status == BazarDuty.statusPendingDuty ||
        status == BazarDuty.statusRejected;
    final card = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFEDD5), AppColors.primarySoft],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.primaryLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.shopping_basket_outlined,
                      size: 24,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status == BazarDuty.statusCompleted
                              ? 'আজকের বাজার সম্পন্ন'
                              : 'আজ আপনার বাজার আছে',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textBlack,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatBanglaDate(duty.date),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        if (duty.hasAmount) ...[
                          const SizedBox(height: 2),
                          Text(
                            status == BazarDuty.statusCompleted
                                ? 'বাজার খরচে যোগ হয়েছে: '
                                      '${formatAmount(duty.bazarAmount!)} টাকা'
                                : 'টাকা নিয়ে যাবে: '
                                      '${formatAmount(duty.bazarAmount!)} টাকা',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textBlack,
                            ),
                          ),
                        ],
                        if (note != null && note.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            note,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textBlack,
                            ),
                          ),
                        ],
                        if (others.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'আজ বাজার: '
                            '${others.map((d) => d.displayName).join(', ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textBlack,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  _statusChip(status),
                ],
              ),
              if (canConfirm) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _sending ? null : () => _confirm(duty),
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: const Text('বাজার হয়েছে'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ] else if (status == BazarDuty.statusConfirmRequested) ...[
                const SizedBox(height: 10),
                const Text(
                  'ম্যানেজারের অনুমোদনের অপেক্ষায় আছে।',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ] else if (status == BazarDuty.statusCompleted) ...[
                const SizedBox(height: 8),
                const Text(
                  'সরাতে বামে বা ডানে সোয়াইপ করুন',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (status != BazarDuty.statusCompleted) return card;
    return _swipeAway(
      keyId: duty.id,
      dutyIds: [duty.id],
      radius: 20,
      child: card,
    );
  }
}
