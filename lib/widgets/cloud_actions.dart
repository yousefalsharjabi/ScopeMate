import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/slide.dart';
import '../services/cloud_service.dart';
import '../services/settings.dart';
import '../services/slide_store.dart';

/// UI flows for the online library: upload, remove and download.
class CloudActions {
  /// Kept in memory only (never written to disk) and only if the user ticks
  /// "remember until the app is closed".
  static String? _sessionPassword;

  static void snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Server address from Settings, or shows a hint and returns null.
  static String? requireBase(BuildContext context) {
    final base = context.read<AppSettings>().serverBase;
    if (base == null) {
      snack(context, 'أدخل عنوان الخادم في الإعدادات أولًا.');
    }
    return base;
  }

  static Future<T> _progress<T>(
      BuildContext context, String text, Future<T> Function() task) async {
    final nav = Navigator.of(context, rootNavigator: true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
    try {
      return await task();
    } finally {
      nav.pop();
    }
  }

  static Future<bool?> _confirm(BuildContext context,
      {required String title,
      required String message,
      required String action}) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
  }

  static Future<String?> _askPassword(BuildContext context,
      {required String title, required String action}) async {
    if (_sessionPassword != null) return _sessionPassword;
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (_) => _PasswordDialog(title: title, action: action),
    );
    if (result == null || result.$1.isEmpty) return null;
    if (result.$2) _sessionPassword = result.$1;
    return result.$1;
  }

  // ------------------------------------------------------------------ upload

  static Future<void> upload(BuildContext context, Slide slide) async {
    final base = requireBase(context);
    if (base == null) return;
    final pw = await _askPassword(context,
        title: 'رفع الشريحة إلى السحابة', action: 'رفع');
    if (pw == null || !context.mounted) return;

    var overwrite = false;
    while (true) {
      try {
        await _progress(
          context,
          'جارٍ رفع الشريحة…',
          () => CloudService.upload(
              base: base, password: pw, slide: slide, overwrite: overwrite),
        );
        if (!context.mounted) return;
        snack(
            context,
            'تم رفع الشريحة. يمكن لأي شخص تنزيلها بمسح رمز QR أو بالبحث برقمها '
            '${slide.imageId} (قد تحتاج دقيقة لتظهر للآخرين).');
        return;
      } on CloudException catch (e) {
        if (!context.mounted) return;
        if (e.alreadyExists) {
          final replace = await _confirm(
            context,
            title: 'الشريحة مرفوعة مسبقًا',
            message:
                'توجد في السحابة نسخة سابقة من هذه الشريحة (${slide.imageId}). '
                'هل تريد تحديثها بالصورة والبيانات الحالية؟',
            action: 'تحديث',
          );
          if (replace != true || !context.mounted) return;
          overwrite = true;
          continue;
        }
        if (e.wrongPassword) _sessionPassword = null;
        snack(context, e.message);
        return;
      }
    }
  }

  // ------------------------------------------------------------------ remove

  static Future<void> remove(BuildContext context, Slide slide) async {
    final base = requireBase(context);
    if (base == null) return;
    final ok = await _confirm(
      context,
      title: 'حذف من السحابة؟',
      message:
          'ستُحذف الشريحة ${slide.imageId} من السحابة فلا يستطيع الآخرون تنزيلها. '
          'نسختك في التطبيق لن تتأثر.',
      action: 'حذف من السحابة',
    );
    if (ok != true || !context.mounted) return;
    final pw = await _askPassword(context,
        title: 'حذف من السحابة', action: 'حذف');
    if (pw == null || !context.mounted) return;
    try {
      await _progress(
        context,
        'جارٍ الحذف…',
        () => CloudService.remove(
            base: base, password: pw, imageId: slide.imageId),
      );
      if (context.mounted) snack(context, 'تم حذف الشريحة من السحابة.');
    } on CloudException catch (e) {
      if (e.wrongPassword) _sessionPassword = null;
      if (context.mounted) snack(context, e.message);
    }
  }

  // ---------------------------------------------------------------- download

  /// Downloads a slide by Image ID and adds it to the library.
  /// Returns the local slide (an existing one if you already have it), or an
  /// error to show/handle.
  static Future<(Slide?, CloudException?)> download(
    BuildContext context, {
    required String base,
    required String imageId,
  }) async {
    final store = context.read<SlideStore>();
    final local = store.byImageId(imageId);
    if (local != null) return (local, null);

    try {
      final cs = await _progress(
        context,
        'جارٍ تنزيل الشريحة…',
        () => CloudService.download(base: base, imageId: imageId),
      );
      final existing = store.byImageId(cs.slide.imageId);
      if (existing != null) return (existing, null);
      try {
        final saved = await store.importFromCloud(cs.slide, cs.imageBytes);
        return (saved, null);
      } catch (_) {
        return (null, CloudException('تعذّر حفظ الصورة على الهاتف.'));
      }
    } on CloudException catch (e) {
      return (null, e);
    }
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.title, required this.action});
  final String title;
  final String action;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _ctrl = TextEditingController();
  bool _show = false;
  bool _remember = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, (_ctrl.text, _remember));

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _ctrl,
            obscureText: !_show,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _show = !_show),
              ),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _remember,
            onChanged: (v) => setState(() => _remember = v ?? false),
            title: const Text('تذكّر حتى إغلاق التطبيق',
                style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء')),
        FilledButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}
