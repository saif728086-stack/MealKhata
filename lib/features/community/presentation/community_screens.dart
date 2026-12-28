import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/network_error.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/retry.dart';
import '../../../core/widgets/widgets.dart';
import '../../accounts/domain/accounts.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_controller.dart';

SupabaseClient get _db => Supabase.instance.client;

Future<Map<String, String>> _names(List<dynamic> rows, String key) async {
  final ids = rows.map((r) => r[key] as String).toSet().toList();
  if (ids.isEmpty) return {};
  final profiles = await _db
      .from('profiles')
      .select('id, full_name')
      .inFilter('id', ids);
  return {
    for (final p in profiles)
      p['id'] as String: (p['full_name'] ?? '') as String,
  };
}

String _time(String iso) => formatBanglaDateTimeText(iso);

/// Chat typing bar; padded by keyboard height so it always
/// stays visible above the keyboard.
class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.onSend,
  });
  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      hintText: 'মেসেজ লিখুন...',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(26),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(26),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (_) => onSend(),
                  ),
                ),
                const SizedBox(width: 10),
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.primary,
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white, size: 20),
                    onPressed: onSend,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Member chat for one mess.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.mess});
  final Mess mess;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  List<dynamic> _rows = [];
  Map<String, String> _nameMap = {};
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await withRetry(
        () => _db
            .from('mess_messages')
            .select()
            .eq('mess_id', widget.mess.id)
            .order('created_at', ascending: false)
            .limit(100),
      );
      final names = await _names(rows, 'user_id');
      if (mounted) {
        setState(() {
          _rows = rows;
          _nameMap = names;
          _loading = false;
          _errorMessage = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = friendlyErrorMessage(error);
        });
      }
    }
  }

  bool _sending = false;

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _db.from('mess_messages').insert({
        'mess_id': widget.mess.id,
        'user_id': _db.auth.currentUser!.id,
        'body': body,
      });
      _input.clear();
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(error, fallback: 'বার্তা পাঠানো যায়নি'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = _db.auth.currentUser?.id;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('মেস চ্যাট'),
            Text(
              widget.mess.name,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      bottomNavigationBar: ChatInputBar(controller: _input, onSend: _send),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(18),
                    child: ListSkeleton(),
                  )
                : _errorMessage != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_errorMessage!),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('আবার চেষ্টা করুন'),
                        ),
                      ],
                    ),
                  )
                : _rows.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 42,
                          backgroundColor: Color(0xFFFFE4E6),
                          child: Icon(
                            Icons.chat_bubble_outline,
                            size: 38,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        SizedBox(height: 16),
                        Text(
                          'এখনো কোনো মেসেজ নেই',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'সদস্যদের মেসেজ দিন',
                          style: TextStyle(color: AppColors.textBlack),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    key: const PageStorageKey('chat'),
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: _rows.length,
                    itemBuilder: (context, i) {
                      final row = _rows[i];
                      final mine = row['user_id'] == myId;
                      return Align(
                        alignment: mine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          constraints: const BoxConstraints(maxWidth: 280),
                          decoration: BoxDecoration(
                            color: mine ? AppColors.primary : Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: mine
                                ? null
                                : Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!mine)
                                Text(
                                  _nameMap[row['user_id']] ?? 'সদস্য',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              Text(
                                row['body'] as String,
                                style: TextStyle(
                                  color: mine ? Colors.white : null,
                                ),
                              ),
                              Text(
                                _time(row['created_at'] as String),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: mine
                                      ? const Color(0xFFFFEDD5)
                                      : AppColors.textBlack,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Bazar duty schedule; manager assigns, everyone reads.
class DutyScreen extends StatefulWidget {
  const DutyScreen({
    super.key,
    required this.mess,
    required this.messController,
  });
  final Mess mess;
  final MessController messController;
  @override
  State<DutyScreen> createState() => _DutyScreenState();
}

class _DutyScreenState extends State<DutyScreen> {
  List<dynamic> _rows = [];
  Map<String, String> _nameMap = {};
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }
    try {
      final rows = await withRetry(
        () => _db
            .from('bazar_duties')
            .select()
            .eq('mess_id', widget.mess.id)
            .gte('duty_date', DateTime.now().toIso8601String().substring(0, 10))
            .order('duty_date')
            .limit(60),
      );
      final names = await _names(rows, 'user_id');
      if (mounted) {
        setState(() {
          _rows = rows;
          _nameMap = names;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = friendlyErrorMessage(error);
        });
      }
    }
  }

  Future<void> _add() async {
    await widget.messController.loadMembers(widget.mess.id);
    if (!mounted) return;
    final members = widget.messController.members;
    final picked = await showModalBottomSheet<MessMember>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'কার বাজার ডিউটি?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              for (final member in members)
                ListTile(
                  leading: UserAvatar(name: member.name, radius: 20),
                  title: Text(member.name),
                  subtitle: Text(
                    member.role == MessRole.manager ? 'ম্যানেজার' : 'সদস্য',
                  ),
                  onTap: () => Navigator.pop(context, member),
                ),
              if (members.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('কোনো সদস্য নেই', textAlign: TextAlign.center),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final date = await showDatePicker(
      context: context,
      helpText: 'তারিখ সিলেক্ট করুন',
      cancelText: 'বাতিল',
      confirmText: 'ঠিক আছে',
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (date == null) return;
    try {
      await _db.from('bazar_duties').insert({
        'mess_id': widget.mess.id,
        'user_id': picked.id,
        'duty_date': date.toIso8601String().substring(0, 10),
      });
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: 'ডিউটি দেওয়া যায়নি (আগেই আছে?)',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.mess.myRole == MessRole.manager;
    return Scaffold(
      appBar: AppBar(title: const Text('বাজার ডিউটি')),
      floatingActionButton: isManager
          ? FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('ডিউটি দিন'),
            )
          : null,
      body: _loading
          ? const Padding(padding: EdgeInsets.all(18), child: ListSkeleton())
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'ডিউটি আনা যায়নি',
                  message: _errorMessage!,
                  onRetry: _load,
                ),
              ),
            )
          : _rows.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: EmptyState(
                  icon: Icons.shopping_cart_outlined,
                  title: 'সামনে কোনো বাজার ডিউটি নেই',
                  message: 'ম্যানেজার ডিউটি দিলে এখানে দেখা যাবে।',
                ),
              ),
            )
          : ListView.builder(
              key: const PageStorageKey('duty'),
              padding: const EdgeInsets.all(18),
              itemCount: _rows.length,
              itemBuilder: (context, i) {
                final row = _rows[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shopping_basket_outlined,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _nameMap[row['user_id']] ?? 'সদস্য',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(formatBanglaDateText(row['duty_date'] as String)),
                      if (isManager)
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final yes = await showConfirmDialog(
                              context,
                              icon: Icons.delete_outline,
                              iconColor: AppColors.error,
                              iconBackground: AppColors.errorSoft,
                              title: 'ডিউটি মুছবেন?',
                              detail:
                                  '${_nameMap[row['user_id']] ?? 'সদস্য'} — ${formatBanglaDateText(row['duty_date'] as String)}',
                              confirmLabel: 'মুছে ফেলুন',
                              confirmColor: AppColors.error,
                            );
                            if (!yes) return;
                            await _db
                                .from('bazar_duties')
                                .delete()
                                .eq('id', row['id']);
                            await _load();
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

/// Notice board; manager posts, everyone reads.
class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key, required this.mess});
  final Mess mess;
  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  List<dynamic> _rows = [];
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }
    try {
      final rows = await withRetry(
        () => _db
            .from('mess_notices')
            .select()
            .eq('mess_id', widget.mess.id)
            .order('created_at', ascending: false)
            .limit(50),
      );
      if (mounted) {
        setState(() {
          _rows = rows;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = friendlyErrorMessage(error);
        });
      }
    }
  }

  Future<void> _add() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('নতুন নোটিশ'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'শিরোনাম'),
              ),
              TextField(
                controller: body,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'বিস্তারিত'),
              ),
            ],
          ),
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textBlack,
                    side: const BorderSide(color: AppColors.border),
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text('বাদ দিন'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text('দিন'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (ok != true || title.text.trim().isEmpty) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _db.from('mess_notices').insert({
        'mess_id': widget.mess.id,
        'title': title.text.trim(),
        'body': body.text.trim(),
        'created_by': _db.auth.currentUser!.id,
      });
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(error, fallback: 'নোটিশ দেওয়া যায়নি'),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.mess.myRole == MessRole.manager;
    return Scaffold(
      appBar: AppBar(title: const Text('নোটিশ বোর্ড')),
      floatingActionButton: isManager
          ? FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('নোটিশ দিন'),
            )
          : null,
      body: _loading
          ? const Padding(padding: EdgeInsets.all(18), child: ListSkeleton())
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'নোটিশ আনা যায়নি',
                  message: _errorMessage!,
                  onRetry: _load,
                ),
              ),
            )
          : _rows.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: EmptyState(
                  icon: Icons.campaign_outlined,
                  title: 'কোনো নোটিশ নেই',
                  message: 'ম্যানেজার নোটিশ দিলে এখানে দেখা যাবে।',
                ),
              ),
            )
          : ListView.builder(
              key: const PageStorageKey('notice'),
              padding: const EdgeInsets.all(18),
              itemCount: _rows.length,
              itemBuilder: (context, i) {
                final row = _rows[i];
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E8),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['title'] as String,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(row['body'] as String),
                      const SizedBox(height: 8),
                      Text(
                        _time(row['created_at'] as String),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textBlack,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Auto notification feed: every meal/bazar/deposit/expense entry
/// creates one card (trigger in the database). Mess Manager-style
/// cards: peach circle with a line icon, title, footer kind + time.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.mess,
    required this.accountsController,
  });
  final Mess mess;
  final AccountsController accountsController;
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<MessNotification>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.accountsController.notifications(widget.mess.id);
  }

  (IconData, String) _style(String kind) => switch (kind) {
    'meal' => (Icons.soup_kitchen_outlined, 'মিল'),
    'deposit' => (Icons.savings_outlined, 'জমা'),
    'bazar' => (Icons.shopping_cart_outlined, 'বাজার খরচ'),
    'expense' => (Icons.receipt_long_outlined, 'অন্যান্য খরচ'),
    'join_request' => (Icons.person_add_alt_outlined, 'যোগ দেওয়ার অনুরোধ'),
    'join_approved' => (Icons.check_circle_outline, 'অনুমোদিত'),
    'meal_request' => (Icons.restaurant_outlined, 'মিল রিকুয়েস্ট'),
    'meal_request_decided' => (Icons.task_alt_outlined, 'মিল রিকুয়েস্ট'),
    'permission' => (Icons.verified_user_outlined, 'বিশেষ অনুমতি'),
    _ => (Icons.campaign_outlined, 'নোটিশ'),
  };

  String _when(DateTime t) => formatBanglaDateTime(t);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('নোটিফিকেশন'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _future = widget.accountsController.notifications(widget.mess.id);
            }),
          ),
        ],
      ),
      body: FutureBuilder<List<MessNotification>>(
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
                  title: 'নোটিফিকেশন আনা যায়নি',
                  message: friendlyErrorMessage(snapshot.error!),
                  onRetry: () => setState(() {
                    _future = widget.accountsController.notifications(
                      widget.mess.id,
                    );
                  }),
                ),
              ),
            );
          }
          final rows = snapshot.data ?? const [];
          if (rows.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'এখনো কোনো নোটিফিকেশন নেই।\nমিল, বাজার, জমা বা খরচ যোগ হলেই এখানে দেখা যাবে।',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textBlack),
                ),
              ),
            );
          }
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              final f = widget.accountsController.notifications(widget.mess.id);
              setState(() => _future = f);
              await f;
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              key: const PageStorageKey('notifications'),
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final row = rows[i];
                final (icon, kindLabel) = _style(row.kind);
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0F292524),
                        blurRadius: 14,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: const BoxDecoration(
                              color: AppColors.primarySoft,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              icon,
                              size: 23,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.body,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Icon(
                            Icons.notifications_none,
                            size: 15,
                            color: AppColors.textBlack,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            kindLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textBlack,
                            ),
                          ),
                          const Spacer(),
                          const Icon(
                            Icons.schedule,
                            size: 15,
                            color: AppColors.textBlack,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _when(row.createdAt),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textBlack,
                            ),
                          ),
                        ],
                      ),
                    ],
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

/// Help page with expandable FAQ.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        'মিল আড্ডা কি সম্পূর্ণ free?',
        'হ্যাঁ। মিল, বাজার, জমা, PDF রিপোর্ট, চ্যাট, বাজার ডিউটি, নোটিশ — '
            'সব feature সবার জন্য free। কোনো subscription বা premium প্যাকেজ নেই।',
      ),
      (
        'মেস তৈরি / যোগ দেবো কীভাবে?',
        'ম্যানেজার মেস তৈরি করে invite link পাঠাবেন। link-এ tap করে '
            'register/login করলে যোগ দেওয়ার অনুরোধ যাবে, '
            'ম্যানেজার অনুমোদন করলেই সদস্য হবেন। '
            'একজন একটি মেসেই থাকতে পারবেন।',
      ),
      (
        'কে হিসাব যোগ করতে পারবে?',
        'শুধু ম্যানেজার মিল, বাজার, জমা আর খরচ যোগ করতে পারবেন। '
            'সাধারণ সদস্যরা সব হিসাব, নিজের ব্যালান্স, রিপোর্ট আর '
            'notification দেখতে পারবেন, কিন্তু হিসাব বদলাতে পারবেন না।',
      ),
      (
        'মিল রেট কীভাবে হিসাব হয়?',
        'মিল রেট = মোট বাজার খরচ ÷ মোট মিল। যেমন বাজার 18,000 টাকা '
            'আর মোট মিল 300 হলে রেট 60 টাকা। প্রত্যেকের মিল খরচ = '
            'নিজের মিল × রেট।',
      ),
      (
        'সকাল/দুপুর/রাত মিল কীভাবে বসাবো?',
        'মিল যোগ করার screen-এ সবার নামের নিচে সকাল, দুপুর, রাত — '
            'তিন বেলায় +/− button আছে। প্রতিবার + চাপলে 0.5 মিল বাড়ে। '
            'যে বেলা খায়নি সেখানে 0 রাখুন।',
      ),
      (
        'অন্যান্য খরচ কার মধ্যে ভাগ হবে?',
        'খরচ যোগ করার সময় select করা সদস্যদের মধ্যেই খরচটা সমান ভাগ হবে। '
            'কাউকে select না করলে সবার মধ্যে ভাগ হবে।',
      ),
      (
        'পাওনা / বাকি মানে কী?',
        'জমা থেকে মিল খরচ আর অন্যান্য খরচের ভাগ বাদ দিলে ব্যালান্স বের হয়। '
            'ধনাত্মক হলে পাওনা (সে মেস থেকে টাকা ফেরত পাবে), '
            'ঋণাত্মক হলে বাকি (তাকে টাকা দিতে হবে)।',
      ),
      (
        'মাস বন্ধ করলে কী হয়?',
        'ম্যানেজার যেকোনো দিন মাস বন্ধ করতে পারবেন। বন্ধ মাসে আর '
            'কোনো হিসাব যোগ বা মোছা যাবে না, সবার কাছে notification '
            'আর PDF রিপোর্ট যাবে। তারপর আগের সব সদস্য নিয়েই নতুন '
            'মাস শুরু করা যাবে।',
      ),
      (
        'PDF রিপোর্ট কীভাবে পাবো?',
        'মেনু থেকে মাসিক রিপোর্টে যান, তারপর PDF রিপোর্ট button-এ tap করুন। '
            'সবার মিল, জমা, খরচ আর পাওনা-বাকি এক PDF-এ share করা যাবে।',
      ),
      ('যোগাযোগ', 'কোনো সমস্যা হলে mail করুন: miladda@rayhanabedin.tech'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('সাহায্য')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'সরাসরি যোগাযোগ',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'কোনো সমস্যা বা পরামর্শ থাকলে mail করুন:',
                  style: TextStyle(color: AppColors.textBlack),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'miladda@rayhanabedin.tech',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded),
                      color: AppColors.primaryDark,
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(
                            text: 'miladda@rayhanabedin.tech',
                          ),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('ইমেইল কপি হয়েছে')),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final item in items)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(
                  item.$1,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.$2,
                    style: const TextStyle(
                      color: AppColors.textBlack,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
