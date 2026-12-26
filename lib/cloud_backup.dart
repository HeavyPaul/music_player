// 這個檔案管「Google 雲端備份」：把備份資料放到你自己的 Google 雲端硬碟（App 專用的隱藏資料夾），或拿回來。
// 這個資料夾只有 SoundLife 看得到，你在雲端硬碟網頁上不會看到，也碰不到你其他的檔案。
// 每個動作都不會丟出錯誤，結果用 [CloudResult] 回報。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'account.dart';

const String _fileName = 'soundlife_backup.json';
const String _api = 'www.googleapis.com';

enum CloudStatus {
  ok,

  /// 沒登入或使用者沒同意。
  noAuth,

  /// 雲端還沒有備份（還原時）。
  empty,

  /// 沒網路或其他失敗。
  failed,
}

class CloudResult {
  const CloudResult(this.status, {this.text = '', this.time});
  final CloudStatus status;
  final String text;
  final DateTime? time;
}

class _Meta {
  const _Meta(this.id, this.time);
  final String id;
  final DateTime? time;
}

Future<String> _body(HttpClientResponse r) => r.transform(utf8.decoder).join();

Future<_Meta?> _find(HttpClient c, String token) async {
  final Uri u = Uri.https(_api, '/drive/v3/files', <String, String>{
    'spaces': 'appDataFolder',
    'q': "name='$_fileName'",
    'fields': 'files(id,modifiedTime)',
    'pageSize': '1',
  });
  final HttpClientRequest q = await c.getUrl(u);
  q.headers.set('Authorization', 'Bearer $token');
  final HttpClientResponse r = await q.close();
  final String b = await _body(r);
  if (r.statusCode != 200) throw HttpException('find ${r.statusCode}');
  final Object? j = jsonDecode(b);
  if (j is! Map) return null;
  final Object? files = j['files'];
  if (files is! List || files.isEmpty) return null;
  final Object? f = files.first;
  if (f is! Map) return null;
  return _Meta('${f['id']}', DateTime.tryParse('${f['modifiedTime']}')?.toLocal());
}

/// 上傳（覆蓋雲端上舊的那一份）。
Future<CloudResult> cloudUpload(String text) async {
  final String? token = await account.driveToken();
  if (token == null) return const CloudResult(CloudStatus.noAuth);
  final HttpClient c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final _Meta? old = await _find(c, token);
    final List<int> data = utf8.encode(text);
    HttpClientRequest q;
    if (old == null) {
      const String edge = 'soundlife_edge_7f3a';
      final List<int> head = utf8.encode(
        '--$edge\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
        '${jsonEncode(<String, Object>{'name': _fileName, 'parents': <String>['appDataFolder']})}\r\n'
        '--$edge\r\nContent-Type: application/json\r\n\r\n',
      );
      final List<int> tail = utf8.encode('\r\n--$edge--');
      q = await c.postUrl(Uri.https(_api, '/upload/drive/v3/files', <String, String>{'uploadType': 'multipart'}));
      q.headers.set('Content-Type', 'multipart/related; boundary=$edge');
      q.headers.set('Authorization', 'Bearer $token');
      q.contentLength = head.length + data.length + tail.length;
      q.add(head);
      q.add(data);
      q.add(tail);
    } else {
      q = await c.patchUrl(Uri.https(_api, '/upload/drive/v3/files/${old.id}', <String, String>{'uploadType': 'media'}));
      q.headers.set('Content-Type', 'application/json');
      q.headers.set('Authorization', 'Bearer $token');
      q.contentLength = data.length;
      q.add(data);
    }
    final HttpClientResponse r = await q.close();
    await _body(r);
    if (r.statusCode != 200) return const CloudResult(CloudStatus.failed);
    return CloudResult(CloudStatus.ok, time: DateTime.now());
  } catch (_) {
    return const CloudResult(CloudStatus.failed);
  } finally {
    c.close(force: true);
  }
}

/// 雲端上那份備份的時間（沒有備份或失敗就是 null，不會跳出登入視窗以外的東西）。
Future<DateTime?> cloudTime() async {
  final String? token = await account.driveToken();
  if (token == null) return null;
  final HttpClient c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    return (await _find(c, token))?.time;
  } catch (_) {
    return null;
  } finally {
    c.close(force: true);
  }
}

/// 下載雲端那份備份。
Future<CloudResult> cloudDownload() async {
  final String? token = await account.driveToken();
  if (token == null) return const CloudResult(CloudStatus.noAuth);
  final HttpClient c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final _Meta? m = await _find(c, token);
    if (m == null) return const CloudResult(CloudStatus.empty);
    final HttpClientRequest q = await c.getUrl(
      Uri.https(_api, '/drive/v3/files/${m.id}', <String, String>{'alt': 'media'}),
    );
    q.headers.set('Authorization', 'Bearer $token');
    final HttpClientResponse r = await q.close();
    final String b = await _body(r);
    if (r.statusCode != 200) return const CloudResult(CloudStatus.failed);
    return CloudResult(CloudStatus.ok, text: b, time: m.time);
  } catch (_) {
    return const CloudResult(CloudStatus.failed);
  } finally {
    c.close(force: true);
  }
}
