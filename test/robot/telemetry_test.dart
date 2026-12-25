import 'package:cdtp79_app/robot/link_health.dart';
import 'package:cdtp79_app/robot/telemetry.dart';
import 'package:flutter_test/flutter_test.dart';

const _sample =
    '{"t":123456,"seq":812,"pitch":-1.8,"yaw":92.4,"bat_v":11.62,"bat_pct":78,'
    '"chg":1,"docked":1,"mode":"DOCK","cmd":"STOP","steps_l":10432,"steps_r":10398}';

Telemetry _pkt(int seq) =>
    Telemetry.tryParse('{"t":$seq,"seq":$seq,"pitch":0,"bat_pct":50,"chg":0}')!;

Duration _ms(int ms) => Duration(milliseconds: ms);

void main() {
  group('Telemetry.tryParse', () {
    test("SPEC'teki örnek paket ayrışır", () {
      final t = Telemetry.tryParse(_sample)!;
      expect(t.t, 123456);
      expect(t.seq, 812);
      expect(t.pitch, -1.8);
      expect(t.batPct, 78);
      expect(t.charging, isTrue);
      expect(t.raw['mode'], 'DOCK');
      expect(t.raw['steps_l'], 10432);
    });

    test('steps_* ve diğer isteğe bağlı alanlar olmadan da ayrışır', () {
      final t = Telemetry.tryParse(
        '{"t":1,"seq":2,"pitch":3.5,"bat_pct":40,"chg":0}',
      )!;
      expect(t.seq, 2);
      expect(t.pitch, 3.5);
      expect(t.charging, isFalse);
      expect(t.raw.containsKey('steps_l'), isFalse);
    });

    test('sayı tipleri esnek: tam sayı eğim, ondalıklı yüzde, bool şarj', () {
      final t = Telemetry.tryParse(
        '{"t":1,"seq":2,"pitch":-2,"bat_pct":77.6,"chg":true}',
      )!;
      expect(t.pitch, -2.0);
      expect(t.batPct, 78);
      expect(t.charging, isTrue);
    });

    test('bozuk veya eksik paket çökertmez, null döner', () {
      for (final bad in [
        '',
        'çöp',
        '{"t":1,"seq":2,"pitch":3', // yarım satır
        '[1,2,3]',
        '{"t":1,"pitch":0,"bat_pct":50,"chg":0}', // seq yok
        '{"t":1,"seq":2,"pitch":"x","bat_pct":50,"chg":0}', // pitch metin
        '{"t":1,"seq":2,"pitch":0,"bat_pct":"x","chg":0}', // bat_pct metin
      ]) {
        expect(Telemetry.tryParse(bad), isNull, reason: bad);
      }
    });

    test('pil ve şarj alanı yoksa bilinmiyor (null) kalır', () {
      final t = Telemetry.tryParse('{"t":1,"seq":2,"pitch":0}')!;
      expect(t.batPct, isNull);
      expect(t.charging, isNull);
    });

    test('parse hatası nedenini söyler (tanılama ekranı için)', () {
      Matcher says(String s) => throwsA(
        isA<FormatException>().having((e) => e.message, 'message', contains(s)),
      );
      expect(() => Telemetry.parse('çöp'), says('JSON'));
      expect(() => Telemetry.parse('[1]'), says('nesne'));
      expect(
        () => Telemetry.parse('{"t":1,"pitch":0,"bat_pct":5,"chg":0}'),
        says('"seq" yok'),
      );
      expect(
        () => Telemetry.parse('{"t":1,"seq":1,"pitch":"x","bat_pct":5}'),
        says('"pitch" sayı değil'),
      );
    });
  });

  group('LinkHealth', () {
    test('hiç paket gelmediyse kopuk sayılır', () {
      expect(LinkHealth().isStale(Duration.zero), isTrue);
    });

    test('2 s üstü sessizlik → stale; paket gelince → canlı', () {
      final h = LinkHealth()..onPacket(_pkt(1), Duration.zero);
      expect(h.isStale(_ms(1900)), isFalse);
      expect(h.isStale(_ms(2000)), isFalse); // tam 2 s henüz kopma değil
      expect(h.isStale(_ms(2100)), isTrue);
      h.onPacket(_pkt(2), _ms(2200));
      expect(h.isStale(_ms(2200)), isFalse);
      expect(h.last!.seq, 2);
    });

    test('10 Hz akışta ölçülen Hz 9–11; akış durunca 0', () {
      final h = LinkHealth();
      for (var i = 0; i < 50; i++) {
        h.onPacket(_pkt(i), _ms(i * 100));
        if (i >= 20) {
          expect(h.hz(_ms(i * 100)), inInclusiveRange(9, 11), reason: 'i=$i');
        }
      }
      expect(h.hz(_ms(4900 + 2100)), 0);
    });

    test('2 s üstü veri kesintileri kaydedilir (Ö4-1 raporu için)', () {
      final h = LinkHealth()
        ..onPacket(_pkt(1), Duration.zero)
        ..onPacket(_pkt(2), _ms(1500))
        ..onPacket(_pkt(3), _ms(5000))
        ..onPacket(_pkt(4), _ms(7000)); // tam 2 s: kesinti sayılmaz
      expect(h.gaps, [_ms(3500)]);
    });

    test('1 Hz akış 1 Hz ölçülür (şartname alt sınırı)', () {
      final h = LinkHealth();
      for (var i = 0; i < 6; i++) {
        h.onPacket(_pkt(i), _ms(i * 1000));
      }
      expect(h.hz(_ms(5000)), inInclusiveRange(0.9, 1.6));
      expect(h.isStale(_ms(5000)), isFalse);
    });

    test(
      'seq atlaması kayıp paket sayar; robot yeniden başlarsa eksiye düşmez',
      () {
        final h = LinkHealth();
        for (final s in [10, 11, 14, 15]) {
          h.onPacket(_pkt(s), Duration.zero);
        }
        expect(h.lost, 2);
        h.onPacket(_pkt(0), Duration.zero); // robot reset
        h.onPacket(_pkt(1), Duration.zero);
        h.onPacket(_pkt(1), Duration.zero); // tekrar gelen paket
        expect(h.lost, 2);
        expect(h.received, 7);
      },
    );
  });
}
