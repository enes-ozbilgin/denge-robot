import 'dart:convert';

/// Robotun gönderdiği tek telemetri satırı (SPEC "Arayüz sözleşmesi").
///
/// Zorunlu alanlar `t, seq, pitch`. `bat_pct` ve `chg` yoksa null kalır (robotta
/// pil ölçümü henüz bağlı değil); diğerleri
/// (yaw, mode, steps_* …) varsa [raw] içinden gösterilir.
class Telemetry {
  const Telemetry({
    required this.t,
    required this.seq,
    required this.pitch,
    this.batPct,
    this.charging,
    this.raw = const {},
  });

  /// Robot saati (ms).
  final int t;
  final int seq;

  /// Öne/arkaya eğim (derece).
  final double pitch;

  /// Robot göndermiyorsa null: bilinmeyen değer uydurulmaz.
  final int? batPct;
  final bool? charging;
  final Map<String, dynamic> raw;

  /// Bozuk JSON, eksik zorunlu alan veya yanlış tip → `null` (paket atlanır).
  static Telemetry? tryParse(String line) {
    try {
      return parse(line);
    } on FormatException {
      return null;
    }
  }

  /// [tryParse] gibi, ama reddedince nedenini Türkçe [FormatException] ile
  /// söyler (Bağlantı ekranındaki tanılama için: "seq yok" gibi).
  static Telemetry parse(String line) {
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      throw const FormatException('JSON değil');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('JSON nesnesi ({…}) değil');
    }
    final j = decoded;
    num field(String key) => switch (j[key]) {
      final num v => v,
      null => throw FormatException('"$key" yok'),
      _ => throw FormatException('"$key" sayı değil'),
    };
    final chg = j['chg'];
    return Telemetry(
      t: field('t').toInt(),
      seq: field('seq').toInt(),
      pitch: field('pitch').toDouble(),
      batPct: j['bat_pct'] == null ? null : field('bat_pct').round(),
      charging: chg == null ? null : chg == 1 || chg == true,
      raw: j,
    );
  }
}
