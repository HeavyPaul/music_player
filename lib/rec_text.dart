// 錄音轉文字：用手機內建的語音辨識（Android 13 以上），一小段一小段辨識再接起來。
// 做好的文字存在手機裡，下次點同一個錄音直接顯示。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'i18n.dart';
import 'native_tools.dart';
import 'sheets.dart';
import 'theme.dart';

/// 每一小段 20 秒：辨識器遇到停頓可能提早結束，短一點比較不會漏。
const int kSttPieceMs = 20000;

/// 手機語音辨識用的語言代碼（BCP-47）。
String sttLangTag(Locale l) {
  final String c = l.countryCode ?? '';
  if (c.isNotEmpty) return '${l.languageCode}-$c';
  switch (l.languageCode) {
    case 'en':
      return 'en-US';
    case 'es':
      return 'es-ES';
    case 'fr':
      return 'fr-FR';
    case 'de':
      return 'de-DE';
    case 'ru':
      return 'ru-RU';
    case 'ja':
      return 'ja-JP';
    case 'ko':
      return 'ko-KR';
    case 'id':
      return 'id-ID';
    case 'pt':
      return 'pt-BR';
  }
  return l.languageCode;
}

/// 做好的文字：錄音的位置 → 文字。
class RecTexts {
  static const String _key = 'rec_texts';

  static Future<Map<String, String>> _read() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final Object? d = jsonDecode(p.getString(_key) ?? '{}');
      if (d is Map) {
        return <String, String>{
          for (final MapEntry<Object?, Object?> e in d.entries)
            if (e.key is String && e.value is String) e.key! as String: e.value! as String,
        };
      }
    } catch (_) {
      // 讀不到就當沒有
    }
    return <String, String>{};
  }

  static Future<String?> get(String path) async => (await _read())[path];

  static Future<void> set(String path, String text) async {
    try {
      final Map<String, String> m = await _read();
      m[path] = text;
      while (m.length > 60) {
        m.remove(m.keys.first); // 最多留 60 筆，最舊的先丟
      }
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(m));
    } catch (_) {
      // 存不了就算了
    }
  }
}

/// 錄音的「轉成文字」：有做過就直接顯示，沒有就先選語言再開始。
Future<void> transcribeRecordingFlow(BuildContext context, RecordingFile f, String title) async {
  if (!kNativeEnabled) return;
  final String? old = await RecTexts.get(f.path);
  if (!context.mounted) return;
  if (old != null && old.isNotEmpty) {
    await _showResult(context, f, title, old);
    return;
  }
  await _startTranscribe(context, f, title);
}

Future<AppLang?> _pickLang(BuildContext context) {
  final String mine = langCodeForLocale(Localizations.localeOf(context));
  final List<AppLang> list = <AppLang>[
    for (final AppLang a in kLanguages)
      if (a.code == mine) a,
    for (final AppLang a in kLanguages)
      if (a.code != mine) a,
  ];
  return showAppSheet<AppLang>(
    context,
    (BuildContext c) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(c.tr('stt_pick_lang')),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: <Widget>[
                for (final AppLang a in list)
                  MenuRow(
                    icon: Icons.translate_rounded,
                    label: a.name,
                    onTap: () => Navigator.of(c).pop(a),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

bool _fatalStt(String e) {
  return e == 'err:api' ||
      e == 'err:perm' ||
      e == 'err:none' ||
      e == 'err:file' ||
      e == 'err:12' ||
      e == 'err:13';
}

String _sttErrorKey(String e) {
  switch (e) {
    case 'err:api':
      return 'stt_need_13';
    case 'err:none':
      return 'stt_not_available';
    case 'err:12':
    case 'err:13':
      return 'stt_lang_unavailable';
    case 'err:perm':
      return 'stt_need_mic';
  }
  return 'stt_failed';
}

Future<void> _startTranscribe(BuildContext context, RecordingFile f, String title) async {
  final AppLang? lang = await _pickLang(context);
  if (lang == null || !context.mounted) return;
  final String tag = sttLangTag(lang.locale);
  final bool joinPlain = lang.locale.languageCode == 'zh' || lang.locale.languageCode == 'ja';
  final ValueNotifier<String> status = ValueNotifier<String>(context.tr('stt_preparing'));
  final ValueNotifier<double?> progress = ValueNotifier<double?>(null);
  bool cancelled = false;
  final NavigatorState nav = Navigator.of(context, rootNavigator: true);
  final BuildContext ctx = context;
  unawaited(
    showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (BuildContext d) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(d.tr('stt_menu'), style: const TextStyle(color: AppColors.textHi, fontSize: 18)),
        content: ValueListenableBuilder<String>(
          valueListenable: status,
          builder: (BuildContext c, String text, Widget? w) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(text, style: const TextStyle(color: AppColors.textMid)),
              const SizedBox(height: 14),
              ValueListenableBuilder<double?>(
                valueListenable: progress,
                builder: (BuildContext c2, double? v, Widget? w2) =>
                    LinearProgressIndicator(value: v, color: AppColors.pink, backgroundColor: AppColors.line),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () {
              cancelled = true;
              status.value = trNow('stt_cancelling');
            },
            child: Text(d.tr('cancel')),
          ),
        ],
      ),
    ),
  );

  String? fatal;
  final StringBuffer sb = StringBuffer();
  int fails = 0;
  String diag = '';
  int pieces = 0;
  SttPrepared? prep;
  try {
    prep = await nativeTools.sttPrepare(f.path);
    if (prep == null) {
      fatal = 'err:prepare';
    } else {
      pieces = (prep.ms + kSttPieceMs - 1) ~/ kSttPieceMs;
      for (int i = 0; i < pieces && !cancelled; i++) {
        status.value = trNow('stt_working', <String, String>{'i': '${i + 1}', 'n': '$pieces'});
        progress.value = i / pieces;
        final String r = await nativeTools.sttChunk(prep.pcm, i * kSttPieceMs, kSttPieceMs, tag);
        if (r.startsWith('err:')) {
          if (_fatalStt(r)) {
            fatal = r;
            break;
          }
          fails++;
          continue;
        }
        if (r.startsWith('nomatch')) {
          diag = r;
          continue;
        }
        final String t = r.trim();
        if (t.isEmpty) continue;
        if (sb.isNotEmpty && !joinPlain) sb.write(' ');
        sb.write(t);
      }
    }
  } finally {
    if (prep != null) unawaited(nativeTools.sttDone(prep.pcm));
    if (nav.mounted) nav.pop();
    status.dispose();
    progress.dispose();
  }
  if (!ctx.mounted) return;
  if (fatal != null) {
    showToast(ctx, ctx.tr(_sttErrorKey(fatal)));
    return;
  }
  if (cancelled) return;
  final String text = sb.toString().trim();
  if (text.isEmpty) {
    final String base = ctx.tr(pieces > 0 && fails >= pieces ? 'stt_failed' : 'stt_empty');
    showToast(ctx, diag.isEmpty ? base : '$base ($diag)');
    return;
  }
  await RecTexts.set(f.path, text);
  if (!ctx.mounted) return;
  await _showResult(ctx, f, title, text);
}

Future<void> _showResult(BuildContext context, RecordingFile f, String title, String text) async {
  final String? act = await showAppSheet<String>(
    context,
    (BuildContext c) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SheetHandle(),
          SheetTitle(title),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: SelectableText(
                text,
                style: const TextStyle(color: AppColors.textHi, fontSize: 16, height: 1.5),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                c.tr('stt_note'),
                style: const TextStyle(color: AppColors.textLow, fontSize: 12.5, height: 1.4),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(c).pop('copy'),
                    icon: const Icon(Icons.copy_rounded),
                    label: Text(c.tr('stt_copy')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(c).pop('file'),
                    icon: const Icon(Icons.save_alt_rounded),
                    label: Text(c.tr('stt_save_file')),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(c).pop('redo'),
                child: Text(c.tr('stt_redo')),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || act == null) return;
  if (act == 'copy') {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showToast(context, context.tr('stt_copied'));
  } else if (act == 'file') {
    final FileReply r = await nativeTools.saveTextFile('$title.txt', text);
    if (context.mounted && r.status == FileStatus.ok) showToast(context, context.tr('stt_file_saved'));
  } else if (act == 'redo') {
    await _startTranscribe(context, f, title);
  }
}
