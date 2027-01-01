import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  String _mobile = '';
  String? _avatar;
  bool _loaded = false, _saving = false, _uploading = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  void _fill(Map<String, dynamic>? p) {
    if (_loaded || p == null) return;
    _loaded = true;
    _name.text = (p['full_name'] ?? '') as String;
    _email.text = (p['email'] ?? '') as String;
    _mobile = (p['mobile'] ?? '') as String;
    _avatar = p['avatar_url'] as String?;
  }

  Future<bool> _save() async {
    if (!_form.currentState!.validate()) return false;
    setState(() => _saving = true);
    try {
      await ref.read(repoProvider).updateProfile(name: _name.text, email: _email.text);
      ref.invalidate(profileProvider);
      if (mounted) toast(context, 'Profile updated');
      return true;
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 80);
      if (x == null) return;
      setState(() => _uploading = true);
      final bytes = await x.readAsBytes();
      final name = x.name.toLowerCase();
      final ext = name.endsWith('.png') ? 'png' : 'jpeg';
      final url = await ref.read(repoProvider).uploadAvatar(bytes, ext);
      if (mounted) setState(() => _avatar = url);
      ref.invalidate(profileProvider);
    } catch (e) {
      if (mounted) toast(context, 'Could not upload photo: ${errMsg(e)}', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _logout() async {
    final ok = await confirmDialog(context, title: 'Log out?', message: 'You will need your mobile number and password to log back in.', confirmLabel: 'Log out');
    if (!ok) return;
    try {
      await ref.read(repoProvider).signOut();
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  Future<void> _editProfile() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Edit profile', style: T.h2()),
            const SizedBox(height: 16),
            AppField(controller: _name, label: 'Full name', icon: Icons.person_outline, capitalization: TextCapitalization.words, validator: (v) => vRequired(v, 'Name')),
            const SizedBox(height: 14),
            AppField(label: 'Mobile number', icon: Icons.phone_iphone, initialValue: '+91 $_mobile', readOnly: true),
            const SizedBox(height: 14),
            AppField(controller: _email, label: 'Email address', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress, validator: vEmailOptional),
            const SizedBox(height: 18),
            AppButton('Save changes', loading: _saving, onPressed: () async {
              final ok = await _save();
              if (ok && ctx.mounted) Navigator.pop(ctx);
            }),
          ]),
        ),
      ),
    );
  }

  Future<void> _addVehicle() async {
    final key = GlobalKey<FormState>();
    final plate = TextEditingController();
    final model = TextEditingController();
    var type = 'four_wheeler';
    var saving = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Form(
            key: key,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Add vehicle', style: T.h2()),
              const SizedBox(height: 16),
              SegmentPicker<String>(
                options: const [('four_wheeler', 'Four wheeler', Icons.directions_car_outlined), ('two_wheeler', 'Two wheeler', Icons.two_wheeler)],
                value: type,
                onChanged: (v) => setSheet(() => type = v),
              ),
              const SizedBox(height: 14),
              AppField(controller: plate, label: 'Vehicle number', hint: 'DL01AB1234', icon: Icons.pin_outlined, capitalization: TextCapitalization.characters, validator: vPlate),
              const SizedBox(height: 14),
              AppField(controller: model, label: 'Model (optional)', hint: 'Hyundai Creta', icon: Icons.directions_car_filled_outlined, capitalization: TextCapitalization.words),
              const SizedBox(height: 18),
              AppButton('Save vehicle', loading: saving, onPressed: () async {
                if (!key.currentState!.validate()) return;
                setSheet(() => saving = true);
                try {
                  await ref.read(repoProvider).addVehicle(plate: normalizePlate(plate.text), type: type, model: model.text);
                  ref.invalidate(myVehiclesProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  setSheet(() => saving = false);
                  if (mounted) {
                    final dup = errMsg(e).toLowerCase().contains('duplicate');
                    toast(context, dup ? 'This vehicle is already saved' : errMsg(e), error: true);
                  }
                }
              }),
            ]),
          ),
        ),
      ),
    );
    plate.dispose();
    model.dispose();
  }

  Future<void> _removeVehicle(String id, String plate) async {
    final ok = await confirmDialog(context, title: 'Remove vehicle?', message: '$plate will be removed from your saved vehicles. Your past bookings are not affected.', confirmLabel: 'Remove', danger: true);
    if (!ok) return;
    try {
      await ref.read(repoProvider).deleteVehicle(id);
      ref.invalidate(myVehiclesProvider);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  void _paymentInfo() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Payment methods', style: T.h2()),
            const SizedBox(height: 12),
            Text('SmartPark does not store your cards, UPI PIN, OTP or bank details.', style: T.body()),
            const SizedBox(height: 10),
            Text('You choose how to pay each time you book:', style: T.body()),
            const SizedBox(height: 6),
            Text('• UPI: scan the parking\'s QR with any UPI app. Staff confirm the payment, so it shows as pending until then.', style: T.body(C.onSurfaceVariant)),
            Text('• Cash: pay at the parking.', style: T.body(C.onSurfaceVariant)),
            Text('• Card and net banking: simulated in this version, no real money moves.', style: T.body(C.onSurfaceVariant)),
            const SizedBox(height: 16),
            AppButton('Got it', onPressed: () => Navigator.pop(ctx)),
          ]),
        ),
      ),
    );
  }

  Future<void> _changePassword() async {
    final key = GlobalKey<FormState>();
    final pass = TextEditingController();
    final again = TextEditingController();
    var saving = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Form(
            key: key,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Change password', style: T.h2()),
              const SizedBox(height: 16),
              AppField(controller: pass, label: 'New password', icon: Icons.lock_outline, obscure: true, validator: vPassword),
              const SizedBox(height: 14),
              AppField(controller: again, label: 'Confirm new password', icon: Icons.lock_outline, obscure: true, validator: (v) => v == pass.text ? null : 'Passwords do not match'),
              const SizedBox(height: 18),
              AppButton('Update password', loading: saving, onPressed: () async {
                if (!key.currentState!.validate()) return;
                setSheet(() => saving = true);
                try {
                  await ref.read(repoProvider).changePassword(pass.text);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) toast(context, 'Password updated');
                } catch (e) {
                  setSheet(() => saving = false);
                  if (mounted) toast(context, errMsg(e), error: true);
                }
              }),
            ]),
          ),
        ),
      ),
    );
    pass.dispose();
    again.dispose();
  }

  Widget _menuRow(IconData icon, String label, VoidCallback onTap, {bool last = false}) => Column(children: [
    InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Icon(icon, size: 20, color: C.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: T.body())),
          const Icon(Icons.chevron_right, color: C.outline),
        ]),
      ),
    ),
    if (!last) const Divider(height: 1, indent: 16, endIndent: 16),
  ]);

  Widget _vehicleRow(Map<String, dynamic> v) {
    final two = v['vehicle_type'] == 'two_wheeler';
    final model = (v['model'] as String?) ?? '';
    final plate = (v['reg_number'] ?? '') as String;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(color: C.surfaceLow, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.outlineVariant.withValues(alpha: 0.6))),
      child: Row(children: [
        Icon(two ? Icons.two_wheeler : Icons.directions_car_outlined, color: C.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(plate, style: T.mono()),
            Text(model.isEmpty ? vehicleLabel(v['vehicle_type'] as String) : '${vehicleLabel(v['vehicle_type'] as String)} • $model', style: T.small(), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
        IconButton(tooltip: 'Remove', icon: const Icon(Icons.delete_outline, size: 20, color: C.outline), onPressed: () => _removeVehicle(v['id'] as String, plate)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(profileProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [TextButton(onPressed: _editProfile, child: const Text('Edit Profile')), const SizedBox(width: 8)],
      ),
      body: AsyncBody<Map<String, dynamic>?>(
        value: async,
        onRetry: () => ref.invalidate(profileProvider),
        builder: (p) {
          _fill(p);
          if (p == null) {
            return EmptyState(
              icon: Icons.person_off_outlined,
              title: 'No profile found',
              message: 'This account has no customer profile.',
              action: AppButton('Log out', onPressed: _logout, outlined: true, expand: false),
            );
          }
          final shownName = ((p['full_name'] ?? '') as String).trim();
          final initial = shownName.isEmpty ? '?' : shownName[0].toUpperCase();
          final email = ((p['email'] ?? '') as String).trim();
          final vehicles = ref.watch(myVehiclesProvider);
          return ListView(padding: const EdgeInsets.all(16), children: [
            AppCard(
              child: Row(children: [
                Stack(children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: C.primaryContainer,
                    backgroundImage: _avatar == null ? null : NetworkImage(_avatar!),
                    child: _avatar == null ? Text(initial, style: T.h1(Colors.white)) : null,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: C.secondary,
                      shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 2)),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _uploading ? null : _pickPhoto,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: _uploading
                              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.photo_camera_outlined, color: Colors.white, size: 14),
                        ),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text(shownName, style: T.h3(), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      const SizedBox(width: 6),
                      const Icon(Icons.verified, size: 18, color: C.successDot),
                    ]),
                    const SizedBox(height: 2),
                    Text('+91 $_mobile', style: T.body(C.onSurfaceVariant)),
                    if (email.isNotEmpty) Text(email, style: T.small(), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('Saved Vehicles', style: T.h3())),
                  TextButton(onPressed: _addVehicle, child: const Text('+ Add Vehicle')),
                ]),
                const SizedBox(height: 6),
                vehicles.when(
                  skipLoadingOnReload: true,
                  loading: () => const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
                  error: (e, _) => Text(errMsg(e), style: T.small(C.error)),
                  data: (list) => list.isEmpty
                      ? Text('No saved vehicles yet. Vehicles you book with are saved here automatically.', style: T.body(C.onSurfaceVariant))
                      : Column(children: [for (final v in list) _vehicleRow(v)]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _menuRow(Icons.account_balance_wallet_outlined, 'Payment Methods (UPI & Cards)', _paymentInfo),
                _menuRow(Icons.lock_outline, 'Password & Security', _changePassword, last: true),
              ]),
            ),
            const SizedBox(height: 16),
            AppButton('Log Out', icon: Icons.logout, outlined: true, danger: true, onPressed: _logout),
            const SizedBox(height: 24),
            Center(child: Text('SmartPark 1.0', style: T.small())),
          ]);
        },
      ),
    );
  }
}
