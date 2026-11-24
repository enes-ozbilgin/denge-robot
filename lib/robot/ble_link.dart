import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../config.dart';
import 'robot_link.dart';

/// Robotla gerçek BLE bağlantısı (ESP32 GATT bildirimi, GRno §3.1.3).
///
/// Robot sözleşmeden biraz saparsa da çalışsın diye:
/// - Adında "CDTP79" geçen cihaza kendiliğinden bağlanır. Geçmiyorsa yakındaki
///   cihazlar [nearby]'de listelenir, elle seçilir ([pick]). Yalnız UART
///   UUID'sine bakıp kendiliğinden bağlanmaz: salondaki başka ekiplerin
///   ESP32'leri de aynı örnek UUID'yi kullanıyor olabilir.
/// - Telemetri karakteristiği sözleşmedeki UUID değilse ilk özel notify alınır.
/// - Satırlar MTU parçalarından birleştirilir ([LineAssembler]).
/// - Kopunca kendiliğinden yeniden bağlanır; 3 denemede olmazsa yeniden tarar.
class BleLink implements RobotLink {
  final _out = StreamController<String>.broadcast();
  final _assembler = LineAssembler();

  @override
  final ValueNotifier<String> status = ValueNotifier('Başlatılıyor…');

  /// Tarama sürerken yakındaki adaylar: UART yayını yapanlar önce, sonra güçlü sinyal.
  final nearby = ValueNotifier<List<ScanResult>>(const []);

  BluetoothDevice? _device;
  bool _manual = false,
      _running = false,
      _looping = false,
      _askedTurnOn = false;
  Completer<BluetoothDevice?>? _scanDone;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;

  static const _retryDelays = [
    Duration(milliseconds: 300),
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 5),
  ];

  @override
  Stream<String> get lines => _out.stream;

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;
    _adapterSub = FlutterBluePlus.adapterState.listen(
      _onAdapter,
      onError: (Object e) => status.value = bleErrorText(e),
    );
  }

  @override
  Future<void> stop() async {
    _running = false;
    await _adapterSub?.cancel();
    _adapterSub = null;
    final done = _scanDone;
    if (done != null && !done.isCompleted) done.complete(null);
    final d = _device;
    _device = null;
    _manual = false;
    try {
      await d?.disconnect();
    } catch (_) {}
    status.value = 'Durduruldu.';
  }

  /// Listeden elle seçilen cihaza bağlanır (adında "CDTP79" geçmeyen robot için).
  /// Seçim oturum boyunca hatırlanır; kopunca aynı cihaza dönülür.
  void pick(BluetoothDevice d) {
    final done = _scanDone;
    if (done == null || done.isCompleted) return;
    _manual = true;
    done.complete(d);
  }

  void _onAdapter(BluetoothAdapterState s) {
    switch (s) {
      case BluetoothAdapterState.on:
        unawaited(_loop());
      case BluetoothAdapterState.off:
        status.value =
            'Bluetooth kapalı. Açılınca bağlantı kendiliğinden kurulur.';
        if (!_askedTurnOn && !kIsWeb && Platform.isAndroid) {
          _askedTurnOn = true;
          FlutterBluePlus.turnOn()
              .ignore(); // "Bluetooth açılsın mı?" penceresi
        }
      case BluetoothAdapterState.unauthorized:
        status.value = _permissionText;
      case BluetoothAdapterState.unavailable:
        status.value = 'Bu telefonda Bluetooth yok.';
      default: // açılıyor / kapanıyor / bilinmiyor: sonraki durumu bekle
    }
  }

  /// Tara → bağlan → veri al → kopunca yeniden. Aynı anda tek döngü çalışır.
  Future<void> _loop() async {
    if (_looping) return;
    _looping = true;
    var failures = 0;
    try {
      while (_running &&
          FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on) {
        try {
          final d = _device ??= await _scan();
          if (d == null) break; // tarama sırasında durduruldu
          await _session(d);
          failures = 0;
        } catch (e) {
          if (!_running) break;
          if (isPermissionError(e)) {
            // İzin penceresi art arda çıkmasın: kullanıcı "Tekrar dene"ye basar.
            status.value = bleErrorText(e);
            break;
          }
          status.value = '${bleErrorText(e)} Yeniden denenecek.';
          failures++;
          // 3 denemede olmadıysa adres değişmiş olabilir: yeniden tara.
          if (failures >= 3 && !_manual) _device = null;
        }
        if (!_running) break;
        await Future<void>.delayed(
          _retryDelays[math.min(failures, _retryDelays.length - 1)],
        );
      }
    } finally {
      _looping = false;
    }
  }

  Future<BluetoothDevice?> _scan() async {
    status.value = 'Robot aranıyor…';
    final done = _scanDone = Completer<BluetoothDevice?>();
    final sub = FlutterBluePlus.onScanResults.listen(
      (results) {
        for (final r in results) {
          if (isOurRobot(r.advertisementData.advName, r.device.platformName)) {
            if (!done.isCompleted) done.complete(r.device);
            return;
          }
        }
        nearby.value = _candidates(results);
      },
      onError: (Object e) {
        if (!done.isCompleted) done.completeError(e);
      },
    );
    final hint = Timer(const Duration(seconds: 15), () {
      if (!done.isCompleted) {
        status.value = 'Robot bulunamadı. Robot açık ve yakında mı? Aşağıdaki listeden elle de seçebilirsiniz.';
      }
    });
    try {
      // Android 12+ taramada konum istemez (manifestte neverForLocation).
      await FlutterBluePlus.startScan(
        continuousUpdates: true,
        removeIfGone: const Duration(seconds: 8),
        androidCheckLocationServices: false,
      );
      return await done.future;
    } finally {
      hint.cancel();
      await sub.cancel();
      _scanDone = null;
      nearby.value = const [];
      await FlutterBluePlus.stopScan().catchError((_) {});
    }
  }

  /// Bağlanır, telemetriye abone olur ve bağlantı kopana kadar bekler.
  Future<void> _session(BluetoothDevice d) async {
    final name = deviceLabel(d);
    status.value = 'Bağlanıyor: $name';
    // Android'de bağlanır bağlanmaz MTU 512 istenir; ESP32 kabul etmezse 23 kalır.
    await d.connect(
      license: License.nonprofit,
      timeout: const Duration(seconds: 10),
    );
    try {
      if (!_running) return;
      final ch = await _telemetryChar(d);
      _assembler.reset();
      final sub = ch.onValueReceived.listen((v) {
        for (final line in _assembler.add(v)) {
          _out.add(line);
        }
      });
      d.cancelWhenDisconnected(sub);
      await ch.setNotifyValue(true);
      final mtu = d.mtuNow, uuid = ch.uuid.str128;
      status.value = [
        'Bağlandı: $name · MTU $mtu',
        if (uuid != Config.telemetryUuid)
          'sözleşme dışı kanal ${uuid.substring(0, 8)}',
        if (mtu < 100) 'UYARI: robot uzun satırları kesebilir (ESP32: BLEDevice::setMTU(517))',
      ].join(' · ');
      await d.connectionState.firstWhere(
        (s) => s == BluetoothConnectionState.disconnected,
      );
      if (_running) {
        final why = d.disconnectReason?.description ?? 'neden bilinmiyor';
        status.value = 'Bağlantı koptu ($why). Yeniden bağlanılıyor…';
      }
    } finally {
      try {
        if (d.isConnected) await d.disconnect();
      } catch (_) {}
    }
  }

  Future<BluetoothCharacteristic> _telemetryChar(BluetoothDevice d) async {
    for (var attempt = 0; ; attempt++) {
      final chars = [
        for (final s in await d.discoverServices()) ...s.characteristics,
      ];
      final i = pickTelemetryChar([
        for (final c in chars)
          (
            service: c.serviceUuid.str128,
            char: c.uuid.str128,
            notify: c.properties.notify || c.properties.indicate,
          ),
      ]);
      if (i != null) return chars[i];
      // Robotun yazılımı değiştiyse Android eski GATT tablosunu tutuyor olabilir.
      if (attempt > 0 || kIsWeb || !Platform.isAndroid) {
        throw StateError(
          'Robotta telemetri (notify) karakteristiği bulunamadı.',
        );
      }
      await d.clearGattCache();
    }
  }
}

/// Cihazın ekranda gösterilecek adı.
String deviceLabel(BluetoothDevice d) => d.platformName.isNotEmpty
    ? d.platformName
    : d.advName.isNotEmpty
    ? d.advName
    : d.remoteId.str;

/// Sözleşmedeki UART servisini yayınlıyor mu (listede "robot olabilir" işareti).
bool advertisesUart(AdvertisementData a) =>
    a.serviceUuids.any((g) => g.str128 == Config.serviceUuid);

List<ScanResult> _candidates(List<ScanResult> results) {
  int rank(ScanResult r) => advertisesUart(r.advertisementData) ? 0 : 1;
  return results
      .where(
        (r) =>
            r.advertisementData.connectable &&
            (advertisesUart(r.advertisementData) ||
                r.advertisementData.advName.isNotEmpty ||
                r.device.platformName.isNotEmpty),
      )
      .toList()
    ..sort(
      (a, b) =>
          rank(a) != rank(b) ? rank(a) - rank(b) : b.rssi.compareTo(a.rssi),
    );
}

/// Adında [Config.robotNameKey] geçiyorsa bizim robot (reklamdaki ad veya Android'in bildiği ad).
bool isOurRobot(String advName, String platformName) =>
    '$advName $platformName'.toUpperCase().contains(Config.robotNameKey);

const _sigBase = '-0000-1000-8000-00805f9b34fb';

/// Telemetri karakteristiğini seçer: sözleşmedeki UUID varsa o; yoksa standart
/// (Bluetooth SIG) servisler dışındaki ilk notify/indicate karakteristiği.
/// SIG servisleri atlanır: ör. Pil Seviyesi (2a19) da notify'dır ama telemetri değil.
int? pickTelemetryChar(
  List<({String service, String char, bool notify})> chars,
) {
  int? fallback;
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    if (!c.notify) continue;
    if (c.char == Config.telemetryUuid) return i;
    if (fallback == null && !c.service.endsWith(_sigBase)) fallback = i;
  }
  return fallback;
}

const _permissionText =
    'Bluetooth izni verilmedi. "Tekrar dene"ye basıp izin verin. Pencere çıkmazsa: '
    'Ayarlar → Uygulamalar → ÇDTP79 İzleme → İzinler → Yakındaki cihazlar '
    '(Android 11 ve altı: Konum).';

bool isPermissionError(Object e) => '$e'.contains('Permission ');

/// BLE hatasını kullanıcının anlayacağı Türkçe cümleye çevirir.
String bleErrorText(Object e) {
  final s = '$e';
  final fbp = e is FlutterBluePlusException ? e : null;
  if (isPermissionError(e)) return _permissionText;
  if (s.contains('must be turned on') ||
      (fbp?.platform == ErrorPlatform.fbp &&
          fbp?.code == FbpErrorCode.adapterIsOff.index)) {
    return 'Bluetooth kapalı.';
  }
  if (s.contains('Location services')) {
    return 'Konum kapalı: bu telefonda BLE taraması için Konum açık olmalı.';
  }
  if (s.contains('does not support bluetooth')) {
    return 'Bu telefonda Bluetooth yok.';
  }
  if (fbp?.platform == ErrorPlatform.fbp &&
      fbp?.code == FbpErrorCode.timeout.index) {
    return 'Robot yanıt vermedi (zaman aşımı).';
  }
  if (fbp?.platform == ErrorPlatform.android && fbp?.code == 133) {
    return 'Bağlantı kurulamadı (Android GATT hatası 133).';
  }
  return switch (e) {
    StateError(:final message) => message,
    FlutterBluePlusException(:final description) =>
      'Bluetooth hatası: ${description ?? s}',
    PlatformException(:final message, :final code) =>
      'Bluetooth hatası: ${message ?? code}',
    _ => 'Bluetooth hatası: $s',
  };
}

/// BLE bildirim parçalarından tam satırları çıkarır.
///
/// Satır sonu `\n`, `\r` veya NUL (C dizisi artığı). Satır sonu hiç gelmese de
/// tamamlanan bir JSON nesnesi (`{…}`, metin içindeki parantezler sayılmaz)
/// satır sayılır. Baytlar satır bitince çözülür, bölünen UTF-8 karakter bozulmaz.
class LineAssembler {
  LineAssembler({this.maxLength = 1024});

  /// Bu uzunluğu aşan yarım satır atılır (satır sonu hiç gelmeyen çöp birikmesin).
  final int maxLength;

  /// [maxLength] aşıldığı için atılan yarım satır sayısı.
  int dropped = 0;

  final _buf = <int>[];
  var _depth = 0;
  var _inString = false, _escaped = false;

  List<String> add(List<int> bytes) {
    final out = <String>[];
    for (final b in bytes) {
      if (b == 0x0A || b == 0x0D || b == 0x00) {
        _flush(out);
        continue;
      }
      _buf.add(b);
      if (_inString) {
        if (_escaped) {
          _escaped = false;
        } else if (b == 0x5C) {
          _escaped = true; // \
        } else if (b == 0x22) {
          _inString = false; // "
        }
      } else if (b == 0x22) {
        _inString = true;
      } else if (b == 0x7B) {
        _depth++; // {
      } else if (b == 0x7D && _depth > 0 && --_depth == 0) {
        _flush(out); // }
      }
      if (_buf.length > maxLength) {
        dropped++;
        reset();
      }
    }
    return out;
  }

  /// Yarım satırı atar (yeni bağlantıda eskisinin artığı karışmasın).
  void reset() {
    _buf.clear();
    _depth = 0;
    _inString = _escaped = false;
  }

  void _flush(List<String> out) {
    final line = utf8.decode(_buf, allowMalformed: true).trim();
    if (line.isNotEmpty) out.add(line);
    reset();
  }
}
