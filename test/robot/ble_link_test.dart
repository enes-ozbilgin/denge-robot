import 'dart:convert';
import 'dart:math' as math;

import 'package:cdtp79_app/config.dart';
import 'package:cdtp79_app/robot/ble_link.dart';
import 'package:cdtp79_app/robot/telemetry.dart';
import 'package:cdtp79_app/robot/wifi_link.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _b(String s) => utf8.encode(s);

void main() {
  group('LineAssembler', () {
    test('MTU 23 yüzünden 20 baytlık parçalara bölünen satırlar birleşir', () {
      const line =
          '{"t":1,"seq":2,"pitch":-1.8,"bat_pct":78,"chg":1,"mode":"DENGE"}';
      final bytes = _b('$line\n$line\n');
      final a = LineAssembler(), out = <String>[];
      for (var i = 0; i < bytes.length; i += 20) {
        out.addAll(a.add(bytes.sublist(i, math.min(i + 20, bytes.length))));
      }
      expect(out, [line, line]);
    });

    test('tek bildirimde birden çok satır, CRLF ve boş satırlar', () {
      expect(LineAssembler().add(_b('{"a":1}\r\n\r\n{"a":2}\n')), [
        '{"a":1}',
        '{"a":2}',
      ]);
    });

    test('satır sonu olmadan gelen JSON nesneleri de ayrılır', () {
      final a = LineAssembler();
      expect(a.add(_b('{"a":1}{"a":')), ['{"a":1}']);
      expect(a.add(_b('2}')), ['{"a":2}']);
    });

    test('metin içindeki süslü parantez ve kaçışlı tırnak nesneyi bölmez', () {
      const s = r'{"m":"x}{\"y"}';
      expect(LineAssembler().add(_b(s)), [s]);
    });

    test('C dizisinden kalan NUL baytları satırı bitirir', () {
      expect(LineAssembler().add([..._b('pong'), 0, 0, 0]), ['pong']);
    });

    test('iki bildirime bölünen Türkçe karakter bozulmaz', () {
      final bytes = _b('{"mode":"YERLEŞ"}\n');
      final i = bytes.indexOf(0xC5); // Ş = C5 9E
      final a = LineAssembler();
      expect(
        [...a.add(bytes.sublist(0, i + 1)), ...a.add(bytes.sublist(i + 1))],
        ['{"mode":"YERLEŞ"}'],
      );
    });

    test('satır sonu hiç gelmeyen veri bellekte birikmez', () {
      final a = LineAssembler(maxLength: 64);
      expect(a.add(List.filled(200, 0x41)), isEmpty);
      expect(a.dropped, 3);
      expect(a.add(_b('\n{"a":1}\n')).last, '{"a":1}');
    });
  });

  test('B planı: robotun WebSocket satırı BLE parçalarıyla da okunur; '
      'ayar ve bilgi satırları telemetri sayılmaz', () {
    String t(int ms) =>
        '{"y":"t","t":$ms,"s":"DENGE","arm":1,"a":-1.50,"e":2.00,"r":0.1,'
        '"h":0.00,"v":0.010,"w":0.000,"vr":0.000,"ul":12,"ur":-12,"d":85,'
        '"ob":0,"hi":0.10,"kb":0.02,"lt":900,"rssi":0,"bat_pct":78,"chg":1}\n';
    final params =
        '{"y":"p"${[for (var i = 0; i < 34; i++) ',"par$i":18.0000'].join()}}\n';
    final bytes = _b('${t(1000)}{"y":"m","m":"Kaydedildi."}\n$params${t(1200)}');
    final a = LineAssembler(), frames = RobotFrames(), out = <Telemetry>[];
    for (var i = 0; i < bytes.length; i += 20) {
      for (final raw in a.add(
        bytes.sublist(i, math.min(i + 20, bytes.length)),
      )) {
        final line = frames.convert(raw);
        if (line != null) out.add(Telemetry.parse(line));
      }
    }
    expect(a.dropped, 0);
    expect(out.map((p) => p.t), [1000, 1200]);
    expect(out.map((p) => p.seq), [1, 2]);
    expect(out.last.pitch, 2.0); // dikten sapma ("e"), ham açı ("a") değil
    expect(out.last.batPct, 78);
    expect(out.last.charging, isTrue);
  });

  test('isOurRobot: CDTP89 reklam adında veya sistemdeki adda', () {
    expect(isOurRobot('CDTP89-ROBOT', ''), isTrue);
    expect(isOurRobot('', 'cdtp89-robot'), isTrue);
    expect(isOurRobot('CDTP79-ROBOT', ''), isFalse); // 79. grubun robotu
    expect(isOurRobot('ESP32', 'UART Service'), isFalse);
    expect(isOurRobot('CDTP7-ROBOT', ''), isFalse);
  });

  test('pickTelemetryChar: önce sözleşmedeki UUID, yoksa ilk özel notify; '
      'standart (SIG) servisler atlanır', () {
    const sig = '-0000-1000-8000-00805f9b34fb';
    const changed = (
      service: '00001801$sig',
      char: '00002a05$sig',
      notify: true,
    );
    const battery = (
      service: '0000180f$sig',
      char: '00002a19$sig',
      notify: true,
    );
    const custom = (
      service: '12345678-0000-4000-8000-000000000001',
      char: '12345678-0000-4000-8000-000000000002',
      notify: true,
    );
    const rx = (
      service: Config.serviceUuid,
      char: Config.commandUuid,
      notify: false,
    );
    const tx = (
      service: Config.serviceUuid,
      char: Config.telemetryUuid,
      notify: true,
    );

    expect(pickTelemetryChar([changed, battery, custom, rx, tx]), 4);
    expect(pickTelemetryChar([changed, battery, rx, custom]), 3);
    expect(pickTelemetryChar([changed, battery, rx]), isNull);
  });

  test('bleErrorText: sık hatalar Türkçe ve ne yapılacağını söyler', () {
    String text(String fn, String msg) => bleErrorText(
      FlutterBluePlusException(ErrorPlatform.android, fn, null, msg),
    );

    final perm = FlutterBluePlusException(
      ErrorPlatform.android,
      'startScan',
      null,
      'Permission android.permission.BLUETOOTH_SCAN required to scan devices',
    );
    expect(isPermissionError(perm), isTrue);
    expect(bleErrorText(perm), contains('izin'));
    expect(
      text('connect', 'Bluetooth must be turned on'),
      contains('Bluetooth kapalı'),
    );
    expect(
      text('discoverServices', 'device is disconnected'),
      'Robotla bağlantı kurulurken koptu.',
    );
    expect(
      bleErrorText(
        FlutterBluePlusException(
          ErrorPlatform.fbp,
          'connect',
          FbpErrorCode.timeout.index,
          'Timed out after 10s',
        ),
      ),
      contains('yanıt vermedi'),
    );
    expect(
      bleErrorText(
        FlutterBluePlusException(
          ErrorPlatform.android,
          'connect',
          133,
          'ANDROID_SPECIFIC_ERROR',
        ),
      ),
      contains('133'),
    );
    expect(
      bleErrorText(PlatformException(code: 'x', message: 'garip bir şey')),
      contains('garip bir şey'),
    );
    expect(isPermissionError(StateError('x')), isFalse);
  });
}
