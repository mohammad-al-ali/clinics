import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'assistant/assistant_controller.dart';
import 'assistant/assistant_models.dart';
import 'clinic.dart';
import 'staff.dart';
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
      content: const Text('ستحتاج إلى رقم هاتفك ورمز الدخول للدخول مرة أخرى.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('خروج')),
      ],
    ));
    if (leave == true) signOut?.call();
  }

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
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
            leading: CircleAvatar(backgroundColor: g.brandSoft,
                child: Icon(Icons.medical_services_outlined, color: g.brandStrong)),
            title: Text(clinicName, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('نسخة تجريبية. استخدم بيانات وهمية فقط.'),
          )),
          const SizedBox(height: 16),
          const Surface(padding: EdgeInsets.all(16), child: _AppearanceSettings()),
          const SizedBox(height: 16),
          Surface(child: Column(children: [
            if (store.can('STAFF_MANAGE')) _Row(icon: Icons.groups_rounded, title: 'الموظفون',
                subtitle: 'الفريق وصلاحياتهم ورموز دخولهم', onTap: () => open<void>(context, StaffPage(store: store))),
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
            Surface(child: _Row(icon: Icons.logout_rounded, title: 'تسجيل الخروج', color: g.danger,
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
  Widget build(BuildContext context) {
    final g = context.glass;
    return Semantics(
      button: true,
      child: ListTile(
        leading: Icon(icon, color: color ?? g.brandStrong),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: color ?? g.ink)),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: Icon(Icons.chevron_right_rounded, color: color ?? g.ink2),
        onTap: onTap,
      ),
    );
  }
}

/// «المظهر»: light, dark, or the device setting, and the brand colour. Applies at once.
class _AppearanceSettings extends StatelessWidget {
  const _AppearanceSettings();

  @override
  Widget build(BuildContext context) {
    final g = context.glass;
    final theme = Theme.of(context);
    return ListenableBuilder(listenable: appearance, builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('المظهر', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('تلقائي'), icon: Icon(Icons.brightness_auto_outlined)),
            ButtonSegment(value: ThemeMode.light, label: Text('فاتح'), icon: Icon(Icons.light_mode_outlined)),
            ButtonSegment(value: ThemeMode.dark, label: Text('داكن'), icon: Icon(Icons.dark_mode_outlined)),
          ],
          selected: {appearance.mode},
          onSelectionChanged: (choice) => appearance.mode = choice.first,
        ),
        const SizedBox(height: 16),
        Text('لون التطبيق', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final option in brandHues) Semantics(
            button: true, selected: appearance.hue == option.hue, label: option.name,
            child: Tooltip(message: option.name, child: InkResponse(
              onTap: () => appearance.hue = option.hue,
              radius: 28,
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: GlassTokens.from(brightness: g.brightness, hue: option.hue, chroma: option.chroma).fillStart,
                  border: Border.all(color: appearance.hue == option.hue ? g.ink : g.stroke,
                      width: appearance.hue == option.hue ? 3 : 1),
                ),
                child: appearance.hue == option.hue ? Icon(Icons.check_rounded, color: g.isDark
                    ? GlassTokens.from(brightness: g.brightness, hue: option.hue, chroma: option.chroma).onBrand : Colors.white) : null,
              ),
            )),
          ),
        ]),
      ],
    ));
  }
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
