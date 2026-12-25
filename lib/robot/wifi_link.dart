import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import 'robot_link.dart';

/// Robotla WiFi bağlantısı: ekibin robot kodu (denge_robot, 2026-12-23) BLE
/// değil WebSocket ile (port 81, 25 Hz) yayınlıyor; robot kodu değişmeden okunur.
///
/// - Adresler sırayla denenir: elle girilen ([setHost], hatırlanır), sonra [hosts].
/// - Kopunca ya da [silence] boyunca veri gelmezse kendiliğinden yeniden bağlanır.
/// - Robota hiçbir şey GÖNDERMEZ (şartname §5.1: telefondan komut yok).
/// - Robotun ağında internet yok; telefonun mobil veriye kaçmasını
///   MainActivity'deki `bindProcessToNetwork` önler.
class WifiLink implements RobotLink {
  WifiLink({
    this.hosts = Config.robotHosts,
    this.port = Config.robotPort,
    this.silence = Config.reconnectAfterSilence,
  });

  final List<String> hosts;
  final int port;
  final Duration silence;

  final _out = StreamController<String>.broadcast();
  WebSocket? _ws;
  String? _host;

  /// Her start/stop artırır; eski döngü kendi numarası geçince biter.
  int _gen = 0;

  @override
  Stream<String> get lines => _out.stream;

  @override
  final ValueNotifier<String> status = ValueNotifier('Başlatılıyor…');

  /// Elle girilen adres (yoksa null).
  String? get host => _host;

  @override
  Future<void> start() async {
    final gen = ++_gen;
    final saved = await _readHost();
    _host ??= saved; // okuma sürerken elle girilen adres ezilmesin
    unawaited(_loop(gen));
  }

  @override
  Future<void> stop() async {
    _gen++;
    _ws?.close().ignore();
    _ws = null;
    status.value = 'Durduruldu.';
  }

  /// Robotun adresini elle ayarlar ve saklar; null → yalnız varsayılan adresler.
  Future<void> setHost(String? host) async {
    _host = host;
    try {
      final f = await _hostFile();
      if (host == null) {
        if (await f.exists()) await f.delete();
      } else {
        await f.writeAsString(host);
      }
    } catch (_) {} // saklanamadıysa bu oturumda yine geçerli
  }

  static Future<File> _hostFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/robot_host.txt');

  static Future<String?> _readHost() async {
    try {
      final f = await _hostFile();
      return await f.exists() ? normalizeHost(await f.readAsString()) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loop(int gen) async {
    while (gen == _gen) {
      status.value =
          'Robot aranıyor… Telefon "${Config.robotSsid}" WiFi ağına bağlı olmalı.';
      for (final h in {?_host, ...hosts}) {
        final ws = await _connect(h);
        if (gen != _gen) {
          ws?.close().ignore();
          return;
        }
        if (ws == null) continue;
        _ws = ws;
        status.value = 'Bağlandı: $h (WiFi)';
        final why = await _session(ws);
        if (gen != _gen) return;
        status.value = '$why Yeniden bağlanılıyor…';
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  Future<WebSocket?> _connect(String host) async {
    final client = HttpClient()
      ..connectionTimeout = Config.wifiConnectTimeout;
    try {
      return await WebSocket.connect(
        'ws://$host:$port/',
        customClient: client,
      ).timeout(Config.wifiConnectTimeout * 2);
    } catch (_) {
      return null; // bu adreste robot yok; sıradaki denenir
    } finally {
      // Yarım kalan denemeyi keser; robot en çok 5 bağlantı kabul ediyor.
      client.close(force: true);
    }
  }

  /// Bağlantı bitene kadar okur; bitiş nedenini döndürür.
  Future<String> _session(WebSocket ws) async {
    final frames = RobotFrames();
    try {
      await for (final m in ws.timeout(silence)) {
        final line = m is String ? frames.convert(m) : null;
        if (line != null) _out.add(line);
      }
      return 'Bağlantı koptu.';
    } on TimeoutException {
      return 'Robottan veri gelmiyor.';
    } catch (_) {
      return 'Bağlantı koptu.';
    } finally {
      ws.close().ignore();
    }
  }
}

/// Robotun kendi mesaj biçimini uygulamanın sözleşmesine (SPEC.md) çevirir.
/// Durum tutar (sıra no, seyreltme): her bağlantıda yenisi kurulur.
class RobotFrames {
  int _seq = 0;
  num? _lastT;

  /// Telemetri değilse (ayar "p", bilgi "m") ya da seyreltildiyse null.
  /// Çözülemeyen ya da zaten sözleşmeye uyan satır aynen döner.
  String? convert(String message) {
    final Object? j;
    try {
      j = jsonDecode(message);
    } on FormatException {
      return message; // tanılamada görünsün
    }
    if (j is! Map<String, dynamic> || !j.containsKey('y')) return message;
    if (j['y'] != 't') return null;
    final t = j['t'], last = _lastT;
    if (t is num) {
      // Saat geri giderse robot yeniden başlamıştır: seyreltme.
      if (last != null &&
          t >= last &&
          t - last < Config.telemetryMinInterval.inMilliseconds) {
        return null;
      }
      _lastT = t;
    }
    return jsonEncode({
      't': t,
      'seq': ++_seq,
      'pitch': j['e'], // dik duruştan sapma; 'a' ham sensör açısı (trim ≈ -3,5°)
      for (final k in ['bat_v', 'bat_pct', 'chg'])
        if (j.containsKey(k)) k: j[k],
      'mode': j['s'],
      'hiz_mps': j['v'],
      'engel_cm': j['d'],
      'rssi': j['rssi'],
    });
  }
}

/// Elle yazılan adresi sadeleştirir ("http://192.168.1.44:81/" → "192.168.1.44");
/// boş ya da geçersizse null.
String? normalizeHost(String input) {
  final s = input
      .trim()
      .replaceFirst(RegExp(r'^\w+://'), '')
      .replaceFirst(RegExp(r'[:/].*$'), '');
  return RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(s) ? s : null;
}
