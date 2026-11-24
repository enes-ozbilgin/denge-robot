import 'dart:convert';

/// Robotun gönderdiği tek telemetri satırı (SPEC "Arayüz sözleşmesi").
///
/// Uygulama yalnız `t, seq, pitch, bat_pct, chg` alanlarına dayanır; diğerleri
/// (yaw, mode, steps_* …) varsa [raw] içinden gösterilir.
class Telemetry {
  const Telemetry({
    required this.t,
    required this.seq,
    required this.pitch,
    required this.batPct,
    required this.charging,
    this.raw = const {},
  });

  /// Robot saati (ms).
  final int t;
  final int seq;

  /// Öne/arkaya eğim (derece).
  final double pitch;
  final int batPct;
  final bool charging;
  final Map<String, dynamic> raw;

  /// Bozuk JSON, eksik zorunlu alan veya yanlış tip → `null` (paket atlanır).
  static Telemetry? tryParse(String line) {
    try {
      final j = jsonDecode(line);
      if (j is! Map<String, dynamic>) return null;
      final t = j['t'],
          seq = j['seq'],
          pitch = j['pitch'],
          bat = j['bat_pct'],
          chg = j['chg'];
      if (t is! num || seq is! num || pitch is! num || bat is! num) return null;
      return Telemetry(
        t: t.toInt(),
        seq: seq.toInt(),
        pitch: pitch.toDouble(),
        batPct: bat.round(),
        charging: chg == 1 || chg == true,
        raw: j,
      );
    } on FormatException {
      return null;
    }
  }
}
