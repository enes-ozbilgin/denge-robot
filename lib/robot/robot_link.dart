import 'dart:async';

import 'package:flutter/foundation.dart';

import 'link_health.dart';
import 'telemetry.dart';

/// Robotla konuşan taraf: WiFi, BLE veya simülasyon. Yalnız metin satırı
/// taşır; ayrıştırma ve sağlık takibi iki taraf için de [RobotConnection]'da.
abstract interface class RobotLink {
  /// Robottan gelen tam satırlar (sözleşme: tek satır JSON).
  Stream<String> get lines;

  /// Kullanıcıya gösterilecek kısa durum: "Robot aranıyor…", "Bağlandı: …".
  ValueListenable<String> get status;

  Future<void> start();
  Future<void> stop();
}

/// Bağlantı + sağlık durumu + tanılama. Sekme değişince kaybolmasın diye
/// uygulama boyu yaşar.
class RobotConnection {
  RobotConnection(this.link) {
    _sub = link.lines.listen(_onLine);
    link.status.addListener(_onStatus);
    _onStatus();
    link.start();
  }

  final RobotLink link;
  final health = LinkHealth();
  final _clock = Stopwatch()..start();
  late final StreamSubscription<String> _sub;

  /// Robot sözleşmeden saparsa nedeni ekranda görünsün: ayrıştırılamayan
  /// satır sayısı, sonuncusunun nedeni ve son ham satır.
  int badLines = 0;
  String? lastError, lastLine;

  /// Zaman damgalı bağlantı olayları (en yeni sonda, en çok 200).
  final events = <(DateTime, String)>[];

  /// Monoton saat; [LinkHealth] sorgularına bu verilir.
  Duration get now => _clock.elapsed;

  void _onLine(String line) {
    lastLine = line;
    try {
      final gaps = health.gaps.length;
      health.onPacket(Telemetry.parse(line), now);
      if (health.gaps.length > gaps) {
        final s = health.gaps.last.inMilliseconds / 1000;
        log('Veri kesintisi: ${s.toStringAsFixed(1)} s');
      }
    } on FormatException catch (e) {
      badLines++;
      lastError = e.message;
    }
  }

  void _onStatus() => log(link.status.value);

  void log(String message) {
    events.add((DateTime.now(), message));
    if (events.length > 200) events.removeAt(0);
  }

  /// Bağlantıyı baştan kurar (izin verildikten sonra, yanlış cihaz seçildiyse).
  Future<void> restart() async {
    await link.stop();
    await link.start();
  }

  Future<void> dispose() async {
    link.status.removeListener(_onStatus);
    await _sub.cancel();
    await link.stop();
  }
}

/// `--dart-define=SIM=1` (bool.fromEnvironment yalnız "true" kabul ederdi).
const simMode = String.fromEnvironment('SIM') == '1';

/// `--dart-define=BLE=1`: robot GRno §3.1.3'teki gibi BLE yayınlarsa.
const bleMode = String.fromEnvironment('BLE') == '1';

/// Uygulamanın tek robot bağlantısı; `main()` kurar, widget testlerinde null kalır.
/// ponytail: global; ekranlara enjeksiyon gerekirse InheritedWidget.
RobotConnection? robot;
