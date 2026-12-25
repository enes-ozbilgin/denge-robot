import 'dart:convert';
import 'dart:io';

import 'package:cdtp79_app/robot/robot_link.dart';
import 'package:cdtp79_app/robot/telemetry.dart';
import 'package:cdtp79_app/robot/wifi_link.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ekibin robot kodunun (denge_robot/src/main.cpp, 2026-12-23) snprintf çıktısı.
String _robotLine(int t, {double e = 1.2, String extra = ''}) =>
    '{"y":"t","t":$t,"s":"DENGE","arm":1,"a":-2.30,"e":${e.toStringAsFixed(2)},'
    '"r":0.4,"h":0.10,"v":0.012,"w":0.001,"vr":0.000,"ul":12,"ur":11,"d":-1,'
    '"ob":0,"hi":0.10,"kb":0.02,"lt":900,"rssi":0$extra}';

/// ESP32 yerine gerçek bir WebSocket sunucusu; robotun aldığı her şeyi saklar.
class _FakeRobot {
  _FakeRobot(this._server);
  final HttpServer _server;
  final sockets = <WebSocket>[];
  final received = <Object?>[];

  int get port => _server.port;

  static Future<_FakeRobot> start([int port = 0]) async {
    final r = _FakeRobot(await HttpServer.bind('127.0.0.1', port));
    r._server.transform(WebSocketTransformer()).listen((ws) {
      r.sockets.add(ws);
      ws.listen(r.received.add);
      ws.add('{"y":"p","kp":18.0000,"trim":-3.5000}'); // bağlanınca ayarlar gelir
    });
    return r;
  }

  Future<void> stop() => _server.close(force: true);
}

Future<void> _until(bool Function() ok) async {
  final w = Stopwatch()..start();
  while (!ok()) {
    if (w.elapsed > const Duration(seconds: 8)) fail('8 s içinde olmadı');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('RobotFrames', () {
    test('eğim dik duruştan sapmadır (e), ham sensör açısı (a) değil', () {
      final t = Telemetry.parse(RobotFrames().convert(_robotLine(1000))!);
      expect(t.t, 1000);
      expect(t.pitch, 1.2);
      expect(t.raw['mode'], 'DENGE');
    });

    test('robot pil/şarj göndermiyorsa değer uydurulmaz', () {
      final t = Telemetry.parse(RobotFrames().convert(_robotLine(1000))!);
      expect(t.batPct, isNull);
      expect(t.charging, isNull);
    });

    test('denge_robot_v2 pil ve şarjı gönderirse okunur', () {
      final t = Telemetry.parse(
        RobotFrames().convert(
          _robotLine(1, extra: ',"bat_v":11.62,"bat_pct":78,"chg":1'),
        )!,
      );
      expect(t.batPct, 78);
      expect(t.charging, isTrue);
      expect(t.raw['bat_v'], 11.62);
    });

    test('ayar ve bilgi mesajları telemetri sayılmaz', () {
      final f = RobotFrames();
      expect(f.convert('{"y":"p","kp":18.0}'), isNull);
      expect(f.convert('{"y":"m","m":"Ayarlar kaydedildi."}'), isNull);
    });

    test('25 Hz akış ≤ 10 Hz\'e seyreltilir, seq boşluksuz artar', () {
      final f = RobotFrames();
      final seqs = [
        for (var i = 0; i < 50; i++) ?f.convert(_robotLine(i * 40)),
      ].map((l) => Telemetry.parse(l).seq).toList();
      expect(seqs.length, inInclusiveRange(14, 20)); // 2 s
      expect(seqs, List.generate(seqs.length, (i) => i + 1));
    });

    test('robot yeniden başlayınca (saat geri gider) akış sürer', () {
      final f = RobotFrames()..convert(_robotLine(900000));
      expect(f.convert(_robotLine(50)), isNotNull);
    });

    test('bozuk satır aynen geçer ki tanılamada görünsün', () {
      expect(RobotFrames().convert('{"y":"t","t":1,"e":nan}'), contains('nan'));
    });

    test('sözleşmedeki biçim (seq, pitch) aynen geçer', () {
      const line = '{"t":1,"seq":7,"pitch":2,"bat_pct":50,"chg":0}';
      expect(RobotFrames().convert(line), line);
    });
  });

  group('WifiLink', () {
    test('bağlanır, telemetri okur, robota hiçbir şey göndermez', () async {
      final r = await _FakeRobot.start();
      final conn = RobotConnection(
        WifiLink(hosts: const ['127.0.0.1'], port: r.port),
      );
      await _until(() => r.sockets.isNotEmpty);
      r.sockets.first.add(_robotLine(100));
      await _until(() => conn.health.received == 1);
      expect(conn.badLines, 0);
      expect(conn.link.status.value, contains('Bağlandı'));
      expect(r.received, isEmpty); // şartname §5.1: telefondan komut yok
      await conn.dispose();
      await r.stop();
    });

    test('ilk adres yanıt vermezse sıradakini dener', () async {
      final r = await _FakeRobot.start();
      final link = WifiLink(hosts: const ['127.0.0.2', '127.0.0.1'], port: r.port);
      await link.start();
      await _until(() => r.sockets.isNotEmpty);
      await link.stop();
      await r.stop();
    });

    test('robot kapanıp açılınca kendiliğinden yeniden bağlanır', () async {
      var r = await _FakeRobot.start();
      final port = r.port;
      final link = WifiLink(hosts: const ['127.0.0.1'], port: port);
      await link.start();
      await _until(() => r.sockets.isNotEmpty);
      await r.sockets.first.close();
      await r.stop();
      r = await _FakeRobot.start(port);
      await _until(() => r.sockets.isNotEmpty);
      await link.stop();
      await r.stop();
    });

    test('bağlı ama sessizse bağlantıyı yeniler', () async {
      final r = await _FakeRobot.start();
      final link = WifiLink(
        hosts: const ['127.0.0.1'],
        port: r.port,
        silence: const Duration(milliseconds: 200),
      );
      await link.start();
      await _until(() => r.sockets.length >= 2);
      await link.stop();
      await r.stop();
    });

    test('art arda "tekrar dene" tek bağlantı bırakır', () async {
      final r = await _FakeRobot.start();
      final link = WifiLink(hosts: const ['127.0.0.1'], port: r.port);
      for (var i = 0; i < 4; i++) {
        await link.start();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await link.stop();
      }
      await link.start();
      int open() =>
          r.sockets.where((s) => s.readyState == WebSocket.open).length;
      await _until(() => open() == 1);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(open(), 1); // robot en çok 5 bağlantı kabul ediyor
      await link.stop();
      await r.stop();
    });
  });

  test('normalizeHost: http://, port ve boşluk temizlenir; boş → null', () {
    expect(normalizeHost(' http://192.168.1.44:81/ '), '192.168.1.44');
    expect(normalizeHost('denge.local'), 'denge.local');
    expect(normalizeHost('  '), isNull);
    expect(normalizeHost('a b'), isNull);
  });

  test('örnek robot satırı geçerli JSON', () {
    expect(jsonDecode(_robotLine(1)), isA<Map<String, dynamic>>());
  });
}
