import 'package:flutter/material.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'clinic.dart';
import 'statistics.dart';
import 'update.dart';
import 'theme.dart';
import 'ui.dart';

/// The المزيد tab: the clinic, what the assistant can do, about, and sign-out.
class MorePage extends StatelessWidget {
  const MorePage({super.key, required this.store, this.signOut});

  final ClinicStore store;
  final VoidCallback? signOut;

  Future<void> _confirmSignOut(BuildContext context) async {
    final leave = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('تسجيل الخروج؟'),
      content: const Text('ستحتاج إلى البريد وكلمة المرور للدخول مرة أخرى.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('خروج')),
      ],
    ));
    if (leave == true) signOut?.call();
  }

  @override
  Widget build(BuildContext context) {
    final assistant = AssistantHost.maybeOf(context);
    final clinic = store;
    final clinicName = clinic is ApiClinicStore ? clinic.clinicName : 'عيادة الأسنان التجريبية';
    return AssistantScope(
      screen: AssistantScreen.more,
      child: Scaffold(
        appBar: AppBar(title: const Text('المزيد'), automaticallyImplyLeading: false),
        body: ReadingColumn(children: [
          Surface(child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: const CircleAvatar(backgroundColor: primary,
                child: Icon(Icons.medical_services_outlined, color: Colors.white)),
            title: Text(clinicName, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('نسخة تجريبية. استخدم بيانات وهمية فقط.'),
          )),
          const SizedBox(height: 16),
          Surface(child: Column(children: [
            _Row(icon: Icons.bar_chart_rounded, title: 'الإحصاءات', subtitle: 'المواعيد والزيارات والمرضى والمقبوض',
                onTap: () => open<void>(context, StatisticsPage(store: store))),
            if (assistant != null) ListenableBuilder(listenable: assistant, builder: (context, _) =>
                !assistant.capabilities.enabled ? const SizedBox.shrink() : _Row(
                  icon: Icons.lightbulb_outline_rounded,
                  title: 'ماذا يستطيع المساعد؟',
                  subtitle: 'أمثلة لما تقوله أو تكتبه له',
                  onTap: assistant.showHelp,
                )),
            if (UpdateScope.maybeOf(context) case final updates?) _UpdateRow(service: updates),
            _Row(icon: Icons.info_outline_rounded, title: 'حول التطبيق', onTap: () => showAboutDialog(
              context: context,
              applicationName: 'دفتر العيادة',
              applicationVersion: appBuild > 0 ? '$appVersion ($appBuild)' : 'نسخة تجريبية',
              applicationLegalese: 'استخدم بيانات وهمية فقط حتى تُعتمد الاستضافة وحماية البيانات.',
            )),
          ])),
          if (signOut != null) ...[
            const SizedBox(height: 16),
            Surface(child: _Row(icon: Icons.logout_rounded, title: 'تسجيل الخروج', color: danger,
                onTap: () => _confirmSignOut(context))),
          ],
        ]),
      ),
    );
  }
}

/// A settings row: icon, label, optional caption, chevron.
class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.onTap, this.subtitle, this.color});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: ListTile(
      leading: Icon(icon, color: color ?? primary),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color ?? ink)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Icon(Icons.chevron_right_rounded, color: color ?? inkMuted),
      onTap: onTap,
    ),
  );
}

/// The installed version, with a button to check for a newer one or to install it.
class _UpdateRow extends StatelessWidget {
  const _UpdateRow({required this.service});
  final UpdateService service;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: service, builder: (context, _) {
    final newer = service.status == UpdateStatus.optional || service.status == UpdateStatus.required;
    final subtitle = service.checking ? 'جارٍ التحقق…'
        : newer ? 'يتوفر الإصدار ${service.info!.versionName}'
        : service.failed ? 'تعذّر التحقق. تأكد من الاتصال'
        : service.status == UpdateStatus.current ? 'أنت على أحدث إصدار' : 'اضغط للتحقق من وجود تحديث';
    return _Row(
      icon: newer ? Icons.system_update_alt_rounded : Icons.update_rounded,
      title: newer ? 'تحديث إلى ${service.info!.versionName}' : 'الإصدار $appVersion ($appBuild)',
      subtitle: subtitle,
      onTap: service.checking ? () {} : newer ? service.install : service.check,
    );
  });
}
