import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/notifications.dart';
import '../services/settings.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _endpoint;
  late final TextEditingController _token;
  bool _advanced = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppSettings>();
    _endpoint = TextEditingController(text: s.aiEndpointCustom);
    _token = TextEditingController(text: s.aiTokenCustom);
  }

  @override
  void dispose() {
    _endpoint.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _toggleReminders(AppSettings s, bool on) async {
    if (on) {
      final ok = await NotificationService.requestPermission();
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم رفض إذن الإشعارات.')));
        }
        return;
      }
      await s.setRemindersEnabled(true);
      await NotificationService.scheduleDaily(s.reminderHour, s.reminderMinute);
    } else {
      await s.setRemindersEnabled(false);
      await NotificationService.cancelAll();
    }
  }

  Future<void> _pickTime(AppSettings s) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute),
    );
    if (t == null) return;
    await s.setReminderTime(t.hour, t.minute);
    if (s.remindersEnabled) {
      await NotificationService.scheduleDaily(t.hour, t.minute);
    }
  }

  Widget _modeCard({
    required AppSettings s,
    required UserMode mode,
    required IconData icon,
    required String title,
  }) {
    final cs = Theme.of(context).colorScheme;
    final selected = s.userMode == mode;
    return Expanded(
      child: AppCard(
        color: selected ? cs.primaryContainer : null,
        borderColor: selected ? cs.primary : null,
        onTap: () => s.setUserMode(mode),
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
        child: Column(
          children: [
            Icon(icon,
                size: 34,
                color: selected ? cs.onPrimaryContainer : cs.outline),
            const SizedBox(height: 8),
            Text(title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected ? cs.onPrimaryContainer : null)),
            const SizedBox(height: 6),
            Icon(selected ? Icons.check_circle : Icons.circle_outlined,
                size: 20, color: selected ? cs.primary : cs.outline),
          ],
        ),
      ),
    );
  }

  Widget _bullet(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 3),
              child: Icon(Icons.check, size: 16),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppSettings>();
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final student = s.userMode == UserMode.student;

    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('نوع المستخدم ووضع التعلّم',
                    icon: Icons.person_outline),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _modeCard(
                        s: s,
                        mode: UserMode.student,
                        icon: Icons.school_outlined,
                        title: 'طالب طب'),
                    const SizedBox(width: 12),
                    _modeCard(
                        s: s,
                        mode: UserMode.resident,
                        icon: Icons.local_hospital_outlined,
                        title: 'طبيب مقيم'),
                  ],
                ),
                const SizedBox(height: 14),
                Text('ما ستراه في هذا الوضع:',
                    style: t.labelLarge?.copyWith(color: cs.outline)),
                const SizedBox(height: 6),
                if (student) ...[
                  _bullet('معلومات أساسية ومهمة بشكل مبسّط ومنظّم'),
                  _bullet('تركيز على النقاط المطلوبة للتعلّم والامتحان'),
                ] else ...[
                  _bullet('تفاصيل أوسع عن المرض والخصائص المجهرية'),
                  _bullet('التشخيص التفريقي والمضاعفات وخطورة المرض'),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('تذكير المراجعة',
                    icon: Icons.notifications_active_outlined),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تذكير يومي'),
                  subtitle: const Text('إشعار لمراجعة شرائح الذاكرة'),
                  value: s.remindersEnabled,
                  onChanged: (v) => _toggleReminders(s, v),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('وقت التذكير'),
                  subtitle: Text(
                      TimeOfDay(hour: s.reminderHour, minute: s.reminderMinute)
                          .format(context)),
                  trailing: const Icon(Icons.schedule),
                  onTap: () => _pickTime(s),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('الذكاء الاصطناعي والمكتبة السحابية',
                    icon: Icons.cloud_outlined),
                const SizedBox(height: 12),
                if (s.serverBase == null)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, color: cs.error),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                            'لم يُضبط عنوان الخادم. افتح الإعدادات المتقدمة وأدخله.'),
                      ),
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.check_circle, color: Colors.green),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(s.aiEndpointCustom.trim().isEmpty
                            ? 'جاهز للاستخدام مباشرة، لا تحتاج إلى إدخال أي عنوان أو رمز.'
                            : 'يستخدم التطبيق الخادم الذي أدخلته في الإعدادات المتقدمة.'),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => setState(() => _advanced = !_advanced),
                  icon: Icon(_advanced ? Icons.expand_less : Icons.expand_more),
                  label: const Text('إعدادات متقدمة'),
                ),
                if (_advanced) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _endpoint,
                    keyboardType: TextInputType.url,
                    textDirection: TextDirection.ltr,
                    decoration: fieldDecoration(context, 'عنوان خادم مخصص',
                        hint: kDefaultServer.isEmpty
                            ? 'https://xxxx.workers.dev'
                            : kDefaultServer,
                        icon: Icons.link),
                    onChanged: s.setAiEndpoint,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _token,
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: fieldDecoration(
                        context, 'رمز وصول مخصص (اختياري)',
                        icon: Icons.key),
                    onChanged: s.setAiToken,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'اترك الحقلين فارغين لاستخدام الخادم المدمج في التطبيق. '
                    'كلمة مرور رفع الشرائح تُطلب منك عند الرفع ولا تُحفظ في التطبيق. '
                    'مفاتيح الخدمة تُحفظ على الخادم فقط.',
                    style: t.bodySmall?.copyWith(color: cs.outline),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('عن التطبيق', icon: Icons.info_outline),
                const SizedBox(height: 10),
                Text(
                  'شرائحي المجهرية — تصوير الشرائح وتنظيمها ومراجعتها. '
                  'اقتراحات الذكاء الاصطناعي للدراسة فقط وليست تشخيصًا طبيًا.',
                  style: t.bodyMedium?.copyWith(height: 1.6),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
