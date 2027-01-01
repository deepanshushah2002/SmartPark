import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'format.dart';
import 'theme.dart';

bool isWide(BuildContext c) => MediaQuery.sizeOf(c).width >= 900;

void toast(BuildContext context, String message, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Row(children: [
      Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white, size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(message)),
    ]),
    backgroundColor: error ? C.error : C.primaryContainer,
  ));
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, String confirmLabel = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text(title, style: T.h3()),
      content: Text(message, style: T.body()),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: C.error) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r ?? false;
}

// ------------------------------------------------------------------- cards
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color;
  final Color? borderColor;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = C.card,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? C.outlineVariant.withValues(alpha: 0.6)),
        boxShadow: kShadow,
      ),
      child: onTap == null
          ? content
          : Material(
              color: Colors.transparent,
              child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: content),
            ),
    );
  }
}

enum Tone { success, warning, error, info, neutral }

class Palette {
  final Color fg, bg, dot;
  const Palette(this.fg, this.bg, this.dot);
}

Palette paletteOf(Tone t) {
  switch (t) {
    case Tone.success:
      return const Palette(C.success, C.successContainer, C.successDot);
    case Tone.warning:
      return const Palette(C.warning, C.warningContainer, C.warningDot);
    case Tone.error:
      return const Palette(C.error, C.errorContainer, C.errorDot);
    case Tone.info:
      return const Palette(Color(0xFF00174B), C.secondaryContainer, C.secondary);
    case Tone.neutral:
      return const Palette(C.onSurfaceVariant, C.greyContainer, C.grey);
  }
}

Tone toneForStatus(String s) {
  switch (s) {
    case 'confirmed':
    case 'paid':
    case 'available':
    case 'completed':
    case 'online':
      return Tone.success;
    case 'checked_in':
    case 'offline':
      return Tone.info;
    case 'pending':
    case 'reserved':
    case 'limited':
      return Tone.warning;
    case 'cancelled':
    case 'failed':
    case 'full':
    case 'occupied':
      return Tone.error;
    default:
      return Tone.neutral;
  }
}

String statusLabel(String s) {
  switch (s) {
    case 'checked_in':
      return 'Checked in';
    case 'confirmed':
      return 'Confirmed';
    case 'completed':
      return 'Completed';
    case 'cancelled':
      return 'Cancelled';
    case 'expired':
      return 'Expired';
    case 'paid':
      return 'Paid';
    case 'pending':
      return 'Pending';
    case 'refunded':
      return 'Refunded';
    case 'failed':
      return 'Failed';
    case 'online':
      return 'Online';
    case 'offline':
      return 'Walk-in';
    case 'available':
      return 'Available';
    case 'limited':
      return 'Limited';
    case 'full':
      return 'Full';
    case 'reserved':
      return 'Reserved';
    case 'occupied':
      return 'Occupied';
    case 'maintenance':
      return 'Maintenance';
    default:
      return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final Tone tone;
  final bool dot;
  const StatusChip(this.label, {super.key, this.tone = Tone.neutral, this.dot = true});

  /// Chip from a raw status string (booking / payment / slot state).
  factory StatusChip.of(String status, {Key? key}) =>
      StatusChip(statusLabel(status), key: key, tone: toneForStatus(status));

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 7, height: 7, decoration: BoxDecoration(color: p.dot, shape: BoxShape.circle)),
          const SizedBox(width: 6),
        ],
        Text(label, style: T.labelSm(p.fg)),
      ]),
    );
  }
}

class Brand extends StatelessWidget {
  final bool light;
  final double size;
  const Brand({super.key, this.light = false, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: light ? Colors.white : C.primary,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        alignment: Alignment.center,
        child: Text('P', style: T.h3(light ? C.primary : Colors.white).copyWith(fontSize: size * 0.55)),
      ),
      const SizedBox(width: 10),
      Text('SmartPark', style: T.h3(light ? Colors.white : C.primary)),
    ]);
  }
}

// ---------------------------------------------------------------- buttons
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading, outlined, danger;
  final IconData? icon;
  final bool expand;
  const AppButton(
    this.label, {
    super.key,
    this.onPressed,
    this.loading = false,
    this.outlined = false,
    this.danger = false,
    this.icon,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: outlined ? C.primary : Colors.white),
          )
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ]);
    final cb = loading ? null : onPressed;
    final btn = outlined
        ? OutlinedButton(
            onPressed: cb,
            style: danger ? OutlinedButton.styleFrom(foregroundColor: C.error, side: const BorderSide(color: C.error)) : null,
            child: child,
          )
        : FilledButton(
            onPressed: cb,
            style: danger ? FilledButton.styleFrom(backgroundColor: C.error) : null,
            child: child,
          );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

// ----------------------------------------------------------------- inputs
class AppField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final IconData? icon;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final bool obscure, readOnly;
  final int maxLines;
  final VoidCallback? onTap;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? initialValue;
  final TextCapitalization capitalization;
  const AppField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.icon,
    this.keyboardType,
    this.validator,
    this.obscure = false,
    this.readOnly = false,
    this.maxLines = 1,
    this.onTap,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.initialValue,
    this.capitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: T.labelSm(C.onSurface)),
      const SizedBox(height: 6),
      TextFormField(
        controller: controller,
        initialValue: controller == null ? initialValue : null,
        keyboardType: keyboardType,
        validator: validator,
        obscureText: obscure,
        readOnly: readOnly,
        maxLines: obscure ? 1 : maxLines,
        onTap: onTap,
        onChanged: onChanged,
        onFieldSubmitted: onSubmitted,
        textCapitalization: capitalization,
        style: T.body(),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: T.body(C.outline),
          prefixIcon: icon == null ? null : Icon(icon, size: 20, color: C.outline),
          suffixIcon: suffix,
          filled: true,
          fillColor: readOnly ? C.surfaceLow : Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: b(C.outlineVariant),
          enabledBorder: b(C.outlineVariant),
          focusedBorder: b(C.secondary, 1.6),
          errorBorder: b(C.error),
          focusedErrorBorder: b(C.error, 1.6),
        ),
      ),
    ]);
  }
}

class SegmentPicker<V> extends StatelessWidget {
  final List<(V, String, IconData?)> options;
  final V value;
  final ValueChanged<V> onChanged;
  const SegmentPicker({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      for (final o in options) ...[
        Expanded(
          child: GestureDetector(
            onTap: () => onChanged(o.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              decoration: BoxDecoration(
                color: o.$1 == value ? C.primary : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: o.$1 == value ? C.primary : C.outlineVariant),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (o.$3 != null) ...[
                    Icon(o.$3, size: 18, color: o.$1 == value ? Colors.white : C.onSurfaceVariant),
                    const SizedBox(width: 6),
                  ],
                  Text(o.$2, maxLines: 1, style: T.label(o.$1 == value ? Colors.white : C.onSurface)),
                ]),
              ),
            ),
          ),
        ),
        if (o != options.last) const SizedBox(width: 10),
      ],
    ]);
  }
}

// ------------------------------------------------------------- async states
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator(color: C.secondary)));
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.message = '', this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(color: C.surfaceMid, shape: BoxShape.circle),
            child: Icon(icon, size: 34, color: C.secondary),
          ),
          const SizedBox(height: 16),
          Text(title, style: T.h3(), textAlign: TextAlign.center),
          if (message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(message, style: T.body(C.onSurfaceVariant), textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;
  const ErrorView(this.error, {super.key, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'Something went wrong',
      message: errMsg(error),
      action: onRetry == null ? null : AppButton('Try again', onPressed: onRetry, outlined: true, expand: false),
    );
  }
}

/// Renders an AsyncValue with loading / error / data and keeps old data while refreshing.
class AsyncBody<D> extends StatelessWidget {
  final AsyncValue<D> value;
  final Widget Function(D data) builder;
  final VoidCallback? onRetry;
  const AsyncBody({super.key, required this.value, required this.builder, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      data: builder,
      loading: () => const LoadingView(),
      error: (e, _) => ErrorView(e, onRetry: onRetry),
    );
  }
}

// ----------------------------------------------------------------- slots
Tone _slotTone(String state) {
  switch (state) {
    case 'available':
      return Tone.success;
    case 'occupied':
      return Tone.error;
    case 'reserved':
      return Tone.warning;
    default:
      return Tone.neutral;
  }
}

class SlotTile extends StatelessWidget {
  final String code, state;
  final bool selected;
  final VoidCallback? onTap;
  final double size;
  final String? subtitle;
  const SlotTile({super.key, required this.code, required this.state, this.selected = false, this.onTap, this.size = 54, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(_slotTone(state));
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: selected ? C.primary : p.bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? C.primary : p.dot.withValues(alpha: 0.5), width: selected ? 2 : 1),
        ),
        alignment: Alignment.center,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(code, style: T.mono(selected ? Colors.white : p.fg)),
          if (subtitle != null) Text(subtitle!, style: T.small(selected ? Colors.white70 : p.fg).copyWith(fontSize: 9)),
        ]),
      ),
    );
  }
}

class SlotLegend extends StatelessWidget {
  const SlotLegend({super.key});
  @override
  Widget build(BuildContext context) {
    Widget item(String label, Color c) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(label, style: T.small()),
        ]);
    return Wrap(spacing: 14, runSpacing: 6, children: [
      item('Available', C.successDot),
      item('Occupied', C.errorDot),
      item('Reserved', C.warningDot),
      item('Unavailable', C.grey),
    ]);
  }
}

class StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  final String? sub;
  const StatCard({super.key, required this.label, required this.value, required this.icon, this.color = C.secondary, this.sub});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: T.small(), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: T.h2())),
            if (sub != null) Text(sub!, style: T.small(color), maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
    );
  }
}

class KeyValue extends StatelessWidget {
  final String k, v;
  final bool mono, bold;
  final Color? color;
  const KeyValue(this.k, this.v, {super.key, this.mono = false, this.bold = false, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 4, child: Text(k, style: T.body(C.onSurfaceVariant))),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Text(
            v,
            textAlign: TextAlign.right,
            style: (mono ? T.mono(color ?? C.onSurface) : (bold ? T.label(color ?? C.onSurface) : T.body(color ?? C.onSurface))),
          ),
        ),
      ]),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
        child: Row(children: [Expanded(child: Text(text, style: T.h3())), if (trailing != null) trailing!]),
      );
}

Future<DateTime?> pickDateTime(BuildContext context, DateTime initial, {DateTime? first}) async {
  final f = first ?? DateTime.now().subtract(const Duration(days: 1));
  final d = await showDatePicker(
    context: context,
    initialDate: initial.isBefore(f) ? f : initial,
    firstDate: DateTime(f.year, f.month, f.day),
    lastDate: DateTime.now().add(const Duration(days: 180)),
  );
  if (d == null || !context.mounted) return null;
  final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (t == null) return null;
  return DateTime(d.year, d.month, d.day, t.hour, t.minute);
}
