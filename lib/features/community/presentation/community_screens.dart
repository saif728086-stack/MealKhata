import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_colors.dart';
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

String _time(String iso) {
  final t = DateTime.parse(iso).toLocal();
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '${t.day}/${t.month} $h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await _db
          .from('mess_messages')
          .select()
          .eq('mess_id', widget.mess.id)
          .order('created_at', ascending: false)
          .limit(100);
      final names = await _names(rows, 'user_id');
      if (mounted) {
        setState(() {
          _rows = rows;
          _nameMap = names;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty) return;
    _input.clear();
    try {
      await _db.from('mess_messages').insert({
        'mess_id': widget.mess.id,
        'user_id': _db.auth.currentUser!.id,
        'body': body,
      });
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('বার্তা পাঠানো যায়নি')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = _db.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.mess.name} — চ্যাট'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _rows.isEmpty
                ? const Center(child: Text('এখনো কোনো বার্তা নেই'))
                : ListView.builder(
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
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration: const InputDecoration(
                        hintText: 'বার্তা লিখুন...',
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(onPressed: _send, child: const Text('পাঠান')),
                ],
              ),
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await _db
          .from('bazar_duties')
          .select()
          .eq('mess_id', widget.mess.id)
          .gte('duty_date', DateTime.now().toIso8601String().substring(0, 10))
          .order('duty_date')
          .limit(60);
      final names = await _names(rows, 'user_id');
      if (mounted) {
        setState(() {
          _rows = rows;
          _nameMap = names;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    await widget.messController.loadMembers(widget.mess.id);
    if (!mounted) return;
    final members = widget.messController.members;
    final picked = await showModalBottomSheet<MessMember>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                title: Text(member.name),
                subtitle: Text(
                  member.role == MessRole.manager ? 'ম্যানেজার' : 'সদস্য',
                ),
                onTap: () => Navigator.pop(context, member),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final date = await showDatePicker(
      context: context,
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
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ডিউটি দেওয়া যায়নি (আগেই আছে?)')),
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
          ? const Center(child: CircularProgressIndicator())
          : _rows.isEmpty
          ? const Center(child: Text('সামনে কোনো বাজার ডিউটি নেই'))
          : ListView.builder(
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
                      Text(row['duty_date'] as String),
                      if (isManager)
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await _db
          .from('mess_notices')
          .select()
          .eq('mess_id', widget.mess.id)
          .order('created_at', ascending: false)
          .limit(50);
      if (mounted) {
        setState(() {
          _rows = rows;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final title = TextEditingController();
    final body = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('নতুন নোটিশ'),
        content: Column(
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
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('বাদ দিন'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('দিন'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _db.from('mess_notices').insert({
        'mess_id': widget.mess.id,
        'title': title.text.trim(),
        'body': body.text.trim(),
        'created_by': _db.auth.currentUser!.id,
      });
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('নোটিশ দেওয়া যায়নি')));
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
          ? const Center(child: CircularProgressIndicator())
          : _rows.isEmpty
          ? const Center(child: Text('কোনো নোটিশ নেই'))
          : ListView.builder(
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
                          color: AppColors.textSecondary,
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

/// Simple help page.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        'মেস তৈরি / যোগ দেওয়া',
        'ম্যানেজার মেস তৈরি করে invite link পাঠাবেন। link-এ tap করলেই সদস্য যোগ দিতে পারবে।',
      ),
      (
        'মিল, বাজার, জমা',
        'শুধু ম্যানেজার হিসাব যোগ করতে পারবেন। সদস্যরা সব হিসাব দেখতে পারবেন।',
      ),
      (
        'মিল রেট',
        'মোট বাজার ÷ মোট মিল = মিল রেট। সবার খরচ অটোমেটিক হিসাব হয়।',
      ),
      ('পাওনা / বাকি', 'জমা থেকে খরচ বাদ দিলে পাওনা বা বাকি বের হয়।'),
      (
        'মাস বন্ধ',
        'মাস শেষে ম্যানেজার হিসাব বন্ধ করলে ওই মাসে আর বদলানো যাবে না।',
      ),
      ('যোগাযোগ', 'miladda@rayhanabedin.tech'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('সাহায্য')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          for (final item in items)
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
                  Text(
                    item.$1,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.$2,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
