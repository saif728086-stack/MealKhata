import 'package:material_ui/material_ui.dart';

import '../../../app/routes/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/widgets/widgets.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../../accounts/presentation/add_entry_screen.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_action_button.dart';
import '../../mess/presentation/mess_controller.dart';
import '../../mess/presentation/mess_error_banner.dart';

/// Dashboard in the approved design (2026-12-27): profile header,
/// month pill, pastel summary cards, gradient "আমার হিসাব" card,
/// quick actions and bottom navigation.
///
/// Figures show ০.০০ until the meal/bazar/deposit steps land;
/// nothing is invented.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.authController,
    required this.messController,
    required this.accountsController,
  });

  final AuthController authController;
  final MessController messController;
  final AccountsController accountsController;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await widget.messController.loadMyMesses();
      final messes = widget.messController.myMesses;
      if (messes.isNotEmpty) {
        await widget.accountsController.loadSummary(messes.first.id);
      }
    });
  }

  void _comingSoon() {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('এই সুবিধা শীঘ্রই আসছে')));
  }

  String get _monthLabel {
    const months = [
      'জানুয়ারি',
      'ফেব্রুয়ারি',
      'মার্চ',
      'এপ্রিল',
      'মে',
      'জুন',
      'জুলাই',
      'আগস্ট',
      'সেপ্টেম্বর',
      'অক্টোবর',
      'নভেম্বর',
      'ডিসেম্বর',
    ];
    final now = DateTime.now();
    return '${months[now.month - 1]} ${now.year}';
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.authController.currentUser;
    final name = (user?.name.isNotEmpty ?? false) ? user!.name : 'সদস্য';

    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            widget.messController,
            widget.accountsController,
          ]),
          builder: (context, _) {
            final controller = widget.messController;
            final mess = controller.myMesses.isEmpty
                ? null
                : controller.myMesses.first;
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              children: [
                _header(name, mess),
                const SizedBox(height: 18),
                if (controller.isLoadingMesses)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: AppLoadingIndicator(),
                  )
                else if (mess == null) ...[
                  const AppCard(
                    padding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: AppSpacing.xxxl,
                    ),
                    child: EmptyState(
                      icon: Icons.home_outlined,
                      title: 'এখনো কোনো মেস তৈরি করা হয়নি',
                      message:
                          'মেস তৈরি করলেই এখানে সদস্য, মিল আর মাসের '
                          'হিসাবের সারসংক্ষেপ দেখা যাবে।',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  MessActionButton(controller: controller),
                ] else ...[
                  _monthRow(mess),
                  const SizedBox(height: 16),
                  _summaryCards(mess),
                  const SizedBox(height: 16),
                  _myAccountCard(),
                  if (mess.myRole == MessRole.manager) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'কুইক অ্যাকশন',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _quickActions(),
                  ],
                ],
                if (controller.errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  MessErrorBanner(message: controller.errorMessage!),
                  const SizedBox(height: AppSpacing.md),
                  AppSecondaryButton(
                    label: 'আবার চেষ্টা করুন',
                    icon: Icons.refresh,
                    onPressed: controller.loadMyMesses,
                  ),
                ],
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: _bottomNav(),
    );
  }

  String _fmt(double value) {
    const digits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    final text = value.toStringAsFixed(2);
    return text.split('').map((c) {
      final i = int.tryParse(c);
      return i == null ? c : digits[i];
    }).join();
  }

  String _fmtInt(double value) =>
      value == value.roundToDouble() ? _fmt(value).split('.')[0] : _fmt(value);

  Widget _header(String name, Mess? mess) {
    return Row(
      children: [
        _iconBox(
          Icons.menu,
          onTap: () {
            if (mess != null) {
              Navigator.of(context)
                  .pushNamed(AppRoutes.managerPanel, arguments: mess);
            }
          },
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                mess?.myRole?.labelBn ?? 'মিল আড্ডা',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
        ),
        _iconBox(
          Icons.chat_bubble_outline,
          onTap: mess == null
              ? _comingSoon
              : () =>
                    Navigator.of(context)
                        .pushNamed(AppRoutes.chat, arguments: mess),
        ),
        const SizedBox(width: 10),
        CircleAvatar(
          radius: 22,
          backgroundColor: AppColors.primary,
          child: Text(
            name.characters.first,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 17,
            ),
          ),
        ),
      ],
    );
  }

  Widget _iconBox(IconData icon, {required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 21, color: AppColors.textPrimary),
        ),
      ),
    );
  }

  Widget _monthRow(Mess mess) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.textPrimary,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_month, size: 15, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                _monthLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFFDCFCE7),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 8, color: AppColors.success),
              SizedBox(width: 6),
              Text(
                'চলমান',
                style: TextStyle(
                  color: AppColors.success,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        TextButton(
          onPressed: () =>
              Navigator.of(context)
                  .pushNamed(AppRoutes.messDetails, arguments: mess),
          child: const Text('বিস্তারিত হিসাব →'),
        ),
      ],
    );
  }

  /// Dark floating tooltip explaining one summary figure, with the
  /// মিল আড্ডা three-bars mini logo.
  void _showFormula(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF292524),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          duration: const Duration(seconds: 4),
          content: Row(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (height, color) in [
                    (11.0, AppColors.primaryLight),
                    (17.0, AppColors.primary),
                    (24.0, Colors.white),
                  ])
                    Container(
                      width: 6,
                      height: height,
                      margin: const EdgeInsets.only(right: 3),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  Widget _summaryCards(Mess mess) {
    final summary = widget.accountsController.summary;
    return Column(
      children: [
        SizedBox(
          height: 332,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 218,
                  child: GestureDetector(
                    onTap: () => _showFormula(
                      'মেস ব্যালান্স = মোট জমা ${_fmt(summary.totalDeposits)}'
                      ' − মোট খরচ '
                      '${_fmt(summary.totalBazar + summary.totalExpenses)}'
                      ' = ৳${_fmt(summary.messBalance)}',
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E8),
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFC2783C)
                                .withValues(alpha: 0.12),
                            blurRadius: 18,
                            offset: const Offset(0, 7),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.shield_outlined,
                              color: Colors.white,
                              size: 21,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            mess.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _fmt(summary.messBalance),
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Text(
                            'মেস ব্যালান্স (টাকা)',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.of(context).pushNamed(
                                AppRoutes.messDetails,
                                arguments: mess,
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.people_outline,
                                      size: 19,
                                      color: AppColors.primaryDark,
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'সকল সদস্যের হিসাব',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 168,
                  child: Column(
                    children: [
                      Expanded(
                        child: _miniCard(
                          color: const Color(0xFFEBF4FF),
                          icon: Icons.calculate_outlined,
                          label: 'মিল রেট (টাকা / মিল)',
                          value: _fmt(summary.mealRate),
                          chip: 'মোট মিল ${_fmtInt(summary.totalMeals)}',
                          onTap: () => _showFormula(
                            'মিল রেট = মোট বাজার ${_fmt(summary.totalBazar)}'
                            ' ÷ মোট মিল ${_fmtInt(summary.totalMeals)}'
                            ' = ৳${_fmt(summary.mealRate)}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Expanded(
                        child: _miniCard(
                          color: const Color(0xFFE8FAF0),
                          icon: Icons.savings_outlined,
                          label: 'মোট জমা (টাকা)',
                          value: _fmt(summary.totalDeposits),
                          onTap: () => _showFormula(
                            'মোট জমা = এই মাসে সবার জমা দেওয়া টাকার যোগফল'
                            ' = ৳${_fmt(summary.totalDeposits)}',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                SizedBox(
                  width: 168,
                  child: Column(
                    children: [
                      Expanded(
                        child: _miniCard(
                          color: const Color(0xFFFFF3E8),
                          icon: Icons.shopping_cart_outlined,
                          label: 'মোট বাজার (টাকা)',
                          value: _fmt(summary.totalBazar),
                          onTap: () => _showFormula(
                            'মোট বাজার = এই মাসের সব বাজার খরচের যোগফল'
                            ' = ৳${_fmt(summary.totalBazar)}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Expanded(
                        child: _miniCard(
                          color: const Color(0xFFFFF9C4),
                          icon: Icons.receipt_long_outlined,
                          label: 'অন্যান্য খরচ (টাকা)',
                          value: _fmt(summary.totalExpenses),
                          onTap: () => _showFormula(
                            'অন্যান্য খরচ = বিদ্যুৎ, গ্যাস, ওয়াইফাইসহ '
                            'মিলের বাইরের খরচ = ৳${_fmt(summary.totalExpenses)}',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i == 0 ? AppColors.primary : const Color(0xFFE7E5E4),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _miniCard({
    required Color color,
    required IconData icon,
    required String label,
    required String value,
    String? chip,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFC2783C).withValues(alpha: 0.10),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 18),
            ),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            if (chip != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  chip,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _myAccountCard() {
    final summary = widget.accountsController.summary;
    return GestureDetector(
      onTap: () => _showFormula(
        'আমার ব্যালান্স = আমার জমা ${_fmt(summary.myDeposits)}'
        ' − আমার খরচ ${_fmt(summary.myCost)}'
        ' = ৳${_fmt(summary.myBalance)}',
      ),
      child: _myAccountCardBody(),
    );
  }

  Widget _myAccountCardBody() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primaryDark],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'আমার হিসাব',
                  style: TextStyle(fontSize: 14, color: Color(0xFFFFEDD5)),
                ),
                const SizedBox(height: 6),
                Text(
                  _fmt(widget.accountsController.summary.myBalance),
                  style: const TextStyle(
                    fontSize: 31,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const Text(
                  'আমার ব্যালান্স (টাকা)',
                  style: TextStyle(fontSize: 13, color: Color(0xFFFFEDD5)),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _chip(
                      'জমা ${_fmt(widget.accountsController.summary.myDeposits)}',
                    ),
                    const SizedBox(width: 10),
                    _chip(
                      'খরচ ${_fmt(widget.accountsController.summary.myCost)}',
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            width: 84,
            height: 84,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 84,
                  height: 84,
                  child: CircularProgressIndicator(
                    value: 0,
                    strokeWidth: 7,
                    backgroundColor: Colors.white.withValues(alpha: 0.35),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _fmt(widget.accountsController.summary.myMeals),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'মোট মিল',
                      style: TextStyle(fontSize: 11, color: Color(0xFFFFEDD5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _quickActions() {
    final mess = widget.messController.myMesses.first;
    final actions = [
      (
        Icons.soup_kitchen_outlined,
        'মিল দিন',
        const Color(0xFFEDE9FF),
        EntryKind.meal,
      ),
      (
        Icons.payments_outlined,
        'টাকা জমা',
        const Color(0xFFE8FAF0),
        EntryKind.deposit,
      ),
      (
        Icons.shopping_cart_outlined,
        'বাজার খরচ',
        const Color(0xFFFFE4E6),
        EntryKind.bazar,
      ),
      (
        Icons.receipt_long_outlined,
        'অন্যান্য খরচ',
        const Color(0xFFFEF9C3),
        EntryKind.expense,
      ),
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final (icon, label, color, kind) in actions)
          InkWell(
            borderRadius: BorderRadius.circular(36),
            onTap: () =>
                Navigator.of(context)
                    .pushNamed(AppRoutes.addEntry, arguments: (kind, mess)),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 27, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 8),
                Text(label, style: const TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _bottomNav() {
    final mess = widget.messController.myMesses.isEmpty
        ? null
        : widget.messController.myMesses.first;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              const Icon(Icons.grid_view_rounded, color: AppColors.primary),
              IconButton(
                icon: const Icon(Icons.home_outlined),
                color: AppColors.textSecondary,
                onPressed: () {},
              ),
              IconButton(
                icon: const Icon(Icons.help_outline),
                color: AppColors.textSecondary,
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.help),
              ),
              IconButton(
                icon: const Icon(Icons.notifications_none),
                color: AppColors.textSecondary,
                onPressed: mess == null
                    ? _comingSoon
                    : () => Navigator.of(context)
                          .pushNamed(AppRoutes.notifications, arguments: mess),
              ),
              IconButton(
                icon: const Icon(Icons.person_outline),
                color: AppColors.textSecondary,
                onPressed: () =>
                    Navigator.of(context)
                        .pushNamed(AppRoutes.profile, arguments: mess),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
