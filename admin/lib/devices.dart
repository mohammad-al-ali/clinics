import 'package:glass_ui/glass_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'device_keys.dart';
import 'guarded.dart';
import 'l10n/strings.dart';
import 'models.dart';
import 'widgets.dart';

/// The offer to make this phone trusted, as a sheet. True when it was. With [remember], closing it without enabling is
/// remembered so the offer is not made again at every sign-in (the switch in «الأجهزة الموثوقة» shows it with [remember]
/// false, because the owner asked for it himself).
Future<bool> showFingerprintOffer(BuildContext context, AdminApi api, {bool remember = true}) async {
  final enabled = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true,
      builder: (_) => _FingerprintOffer(api: api)) == true;
  if (!enabled && remember) await api.keys.declineOffer();
  return enabled;
}

class _FingerprintOffer extends StatefulWidget {
  const _FingerprintOffer({required this.api});
  final AdminApi api;

  @override
  State<_FingerprintOffer> createState() => _FingerprintOfferState();
}

class _FingerprintOfferState extends State<_FingerprintOffer> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  bool busy = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    widget.api.keys.phoneModel().then((model) {
      if (!mounted || name.text.isNotEmpty) return;
      name.text = model.trim().isEmpty ? Strings.of(context).defaultPhoneName : model.trim();
    });
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<bool> _prove() {
    final t = context.t;
    return proveSecondFactor(context, widget.api, title: t.enableFingerprintTitle, effect: t.enableFingerprintEffect,
        action: t.confirm);
  }

  Future<void> _enable() async {
    if (busy || !form.currentState!.validate()) return;
    final t = context.t;
    setState(() { busy = true; problem = null; });
    try {
      await widget.api.enrolThisPhone(name.text, prove: _prove);
      if (!mounted) return;
      showDone(context, t.fingerprintEnabled);
      Navigator.pop(context, true);
    } on AdminFailure catch (failure) {
      if (!mounted) return;
      // The owner closed the code window: nothing happened, nothing to explain.
      setState(() { busy = false; problem = failure.code == 'CANCELLED' ? null : failure.message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(key: form, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.fingerprint_rounded, size: 52, color: g.brandStrong),
          const SizedBox(height: 8),
          Semantics(header: true, child: Text(t.offerTitle, textAlign: TextAlign.center,
              style: TextStyle(color: g.ink, fontSize: 19, fontWeight: FontWeight.w700))),
          const SizedBox(height: 10),
          Text(t.offerBody, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 14),
          Field(id: 'offer-name', label: t.phoneNameField, controller: name, maxLength: 60, enabled: !busy,
              helper: t.phoneNameHelper, validator: (value) => value == null || value.trim().isEmpty ? t.required : null),
          if (problem case final text?) Problem(text),
          FilledButton(key: const ValueKey('offer-enable'), onPressed: busy ? null : _enable,
              child: Text(busy ? t.wait : t.offerEnable)),
          TextButton(key: const ValueKey('offer-later'), onPressed: busy ? null : () => Navigator.pop(context, false),
              child: Text(t.offerLater)),
        ])));
  }
}

class _Phones {
  const _Phones(this.me, this.devices, this.here, this.available);
  final Me me;
  final List<TrustedDevice> devices;

  /// The record of this phone, if any.
  final TrustedPhone? here;

  /// Whether this phone has a fingerprint to offer.
  final bool available;

  bool get hereIsMine => here != null && here!.adminId.toLowerCase() == me.id.toLowerCase();
}

/// The signed-in administrator's trusted phones: which they are, when each was added and last used, and a way to end the
/// trust of any; and the switch that makes this phone trusted.
class TrustedDevicesPage extends StatelessWidget {
  const TrustedDevicesPage({super.key, required this.api});
  final AdminApi api;

  Future<_Phones> _load() async {
    final me = await api.me();
    final devices = await api.devices();
    return _Phones(me, devices, await api.keys.trusted(), await api.keys.isAvailable());
  }

  Future<void> _revoke(BuildContext context, TrustedDevice device, Future<void> Function() reload) async {
    final t = context.t;
    final agreed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(dialog.t.revokeDeviceQuestion),
      content: Text(dialog.t.revokeDeviceHint('\u2066${device.label}\u2069'), style: const TextStyle(height: 1.6)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(dialog.t.cancel)),
        FilledButton(key: const ValueKey('revoke-go'), onPressed: () => Navigator.pop(dialog, true),
            child: Text(dialog.t.revokeDevice)),
      ],
    ));
    if (agreed != true) return;
    try {
      await api.revokeDevice(device.id);
      await reload();
      if (context.mounted) showDone(context, t.deviceRevoked);
    } on AdminFailure catch (failure) {
      if (failure.code == 'NOT_FOUND') await reload();
      if (context.mounted) showProblem(context, failure);
    }
  }

  Future<void> _switch(BuildContext context, bool on, _Phones data, Future<void> Function() reload) async {
    if (on) {
      final made = await showFingerprintOffer(context, api, remember: false);
      if (made) await reload();
      return;
    }
    final here = data.here;
    final device = here == null ? null : data.devices.where((one) => one.id.toLowerCase() == here.deviceId.toLowerCase()).firstOrNull;
    if (device != null) {
      if (context.mounted) await _revoke(context, device, reload);
    } else {
      // The server no longer lists this phone (revoked elsewhere): only the leftover record is removed.
      await api.keys.forget();
      await reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final g = context.glass;
    return Scaffold(
      appBar: AppBar(title: Text(t.trustedDevices)),
      body: SafeArea(child: Loaded<_Phones>(
        load: _load,
        builder: (context, data, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (data.available && (data.here == null || data.hereIsMine))
              SwitchListTile(key: const ValueKey('fingerprint-switch'), contentPadding: EdgeInsets.zero,
                  title: Text(t.fingerprintSwitch), subtitle: Text(t.fingerprintSwitchHint),
                  value: data.hereIsMine, onChanged: (on) => _switch(context, on, data, reload))
            else if (data.available)
              Text(t.phoneTakenByOther(data.here!.username), style: TextStyle(color: g.ink2, height: 1.6))
            else
              Text(t.fingerprintUnavailable, style: TextStyle(color: g.ink2, height: 1.6)),
          ])),
          Text(t.trustedDevicesAbout, style: TextStyle(color: g.ink2, height: 1.6)),
          const SizedBox(height: 14),
          if (data.devices.isEmpty) Padding(padding: const EdgeInsets.all(24),
              child: Text(t.noTrustedDevices, textAlign: TextAlign.center)),
          for (final device in data.devices) Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(device.label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                if (data.here != null && data.here!.deviceId.toLowerCase() == device.id.toLowerCase())
                  GlassTag(t.thisPhoneTag, tone: GlassTone.brand),
              ]),
              const SizedBox(height: 4),
              Text(t.addedOnLine(day(device.createdAt)), style: TextStyle(color: g.ink2, fontSize: 14.5)),
              Text(device.lastUsedAt == null ? t.deviceNeverUsed : t.deviceLastUsed(day(device.lastUsedAt!)),
                  style: TextStyle(color: g.ink2, fontSize: 14.5)),
              if (device.idle(DateTime.now())) Padding(padding: const EdgeInsets.only(top: 4),
                  child: Text(t.deviceIdle, style: TextStyle(color: g.warn, fontWeight: FontWeight.w600))),
            ])),
            IconButton(key: ValueKey('revoke-${device.id}'), tooltip: t.revokeDevice,
                icon: const Icon(Icons.link_off_rounded), onPressed: () => _revoke(context, device, reload)),
          ])),
        ]),
      )),
    );
  }
}
