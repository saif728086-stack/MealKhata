import 'package:material_ui/material_ui.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';

/// In-app privacy policy, mirroring
/// https://miladda.rayhanabedin.tech/privacy so it is readable
/// without leaving the app (and offline).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String privacyUrl = 'https://miladda.rayhanabedin.tech/privacy';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('প্রাইভেসি পলিসি')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          const Text(
            'মিল আড্ডা আপনার তথ্য কীভাবে ব্যবহার করে',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 16),
          const _Section(
            title: 'কী তথ্য নেওয়া হয়',
            body:
                'আপনার নাম, email, profile ছবি এবং মেসের হিসাব '
                '(মিল, জমা, বাজার ও খরচ)। Google দিয়ে login করলে '
                'Google থেকে নাম, email ও profile ছবি আসে।',
          ),
          const _Section(
            title: 'কেন নেওয়া হয়',
            body:
                'App চালাতে, মেসের হিসাব দেখাতে এবং দরকারি '
                'notification পাঠাতে।',
          ),
          const _Section(
            title: 'কারা দেখতে পায়',
            body:
                'আপনার মেসের হিসাব শুধু আপনার মেসের সদস্যরাই '
                'দেখতে পায়। আপনার তথ্য বিক্রি করা হয় না।',
          ),
          const _Section(
            title: 'যোগাযোগ',
            body:
                'কোনো প্রশ্ন থাকলে mail করুন: '
                'miladda@rayhanabedin.tech',
          ),
          InkWell(
            onTap: () => launchUrl(
              Uri.parse(privacyUrl),
              mode: LaunchMode.externalApplication,
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Online version: $privacyUrl',
                style: TextStyle(
                  color: AppColors.primaryDark,
                  decoration: TextDecoration.underline,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(fontSize: 14.5, height: 1.5)),
        ],
      ),
    );
  }
}
