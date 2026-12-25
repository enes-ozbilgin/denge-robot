# Spec: ÇDTP Grup 89 — Mobil İzleme ve Değerlendirme Uygulaması (Modül D)

> Durum: TASLAK — onay bekliyor. Kaynaklar: Teknik Şartname v14 (§5.2, §8 Ö4/Ö5),
> Grup 79 Proje Planı (Modül D, Haberleşme protokolü), Yönetim Planı (H4, G5).

## Objective

İki tekerlekli denge robotunun görevlerini telefonun kamerası ve robottan gelen
kablosuz telemetri ile izleyen, seçilen görevi otomatik olarak geçti/kaldı
değerlendiren ve sonradan değiştirilemeyen bir kayıt üreten mobil uygulama.

**Kullanıcı:** Test sırasında telefonu tripoda sabitleyen ekip üyesi / jüri.

**Puan karşılığı:** Ö4'ün 4 alt testi (20 puan) + Ö5'in her turundaki "sonuç kaydı" şartı.

**Karar:** Yönetim Planı "Android yerel (Kotlin)" diyor; ekip cross-platform için
**Flutter** seçti (şartname §4.2: geliştirme ortamı serbest). Sonuç Raporu'nda
güncellenecek.

## Capability Map

| Module id | Sorumluluk | Depends on |
|---|---|---|
| `app-shell` | Proje iskeleti, 5 ekran (Bağlantı, Kalibrasyon, Test, Sonuç, Geçmiş), izinler, eşik ayar dosyası, ekran açık kalsın | — |
| `robot-link` | BLE tarama/bağlantı, telemetri JSON ayrıştırma, otomatik yeniden bağlanma, kopma tespiti (>2 s), `DOCK`/`PING` gönderme, **simülasyon modu** | app-shell |
| `vision` | Kamera akışı, ArUco tespiti (ID0 zemin, ID1 robot, ID2 kutu, ID3 istasyon), zemin düzleminde (x, y, yaw) metre cinsinden konum, yumuşatma | app-shell |
| `motion` | Konum geçmişi + eğimden hareket (statik denge / hareket / dönüş / toparlanma) ve yön (ileri/geri/sol/sağ) sınıflandırma | vision, robot-link |
| `task-eval` | 4 görev, kronometre, Testi Başlat/Bitir + otomatik bitiş, geçti/kaldı kararı | motion |
| `recording` | Video (yedek: 2 fps JPEG), `log.jsonl`, `result.json`, SHA-256 hash zinciri (`ledger.jsonl`), "Doğrula" butonu, HTML rapor dışa aktarma | task-eval |
| `ui-design` | Koyu tema: renk/yazı token'ları, ortak bileşenler, ekranların görsel düzeni, uygulama ikonu (`SPEC-ui-design.md`) | app-shell |
| `robot-telemetry` | Robotun ESP32'sinden BLE telemetri yayını: ekibin koduna eklenen ayrı dosya `telemetri_ble.h`, sözleşmenin robot tarafı (`SPEC-robot-telemetry.md`, taslak) | — (`robot-link` tüketir) |

**Yapım sırası:** app-shell → robot-link ∥ vision (önce ArUco denemesi) → motion → task-eval → recording → ui-design (robotu beklerken) → gerçek robotla entegrasyon.

Her modül için ayrıntılı spec, sırası geldiğinde `SPEC-<module-id>.md` olarak yazılır.

## Başarı Kriterleri (şartnameden türetilmiş, test edilebilir)

| # | Kriter | Kaynak |
|---|---|---|
| S1 | Uygulama `CDTP89-ROBOT` cihazına BLE ile bağlanır; şarj (%, şarj oluyor mu) ve eğim (°) **≥ 1 Hz** güncellenir | Ö4-1 |
| S2 | Son paketten bu yana > 2 s geçerse arayüz kırmızı uyarı gösterir, olay log'a yazılır, otomatik yeniden bağlanmayı dener | Ö4-1, §5.2 |
| S3 | Robot işareti (ID1) görünürken hareket durumu ve yön **canlı** gösterilir (gecikme < 1 s) | Ö4-2 |
| S4 | "Testi Başlat" anı başlangıç zaman damgasıdır; ekranda kronometre görünür; süre ±2 s | §5.2 |
| S5 | Seçilen görev aşağıdaki kurallarla otomatik değerlendirilir | Ö4-3 |
| S6 | Her test bir klasör üretir: video/JPEG, `log.jsonl`, `result.json`; uygulamada sonucu düzenleme yolu yoktur; "Doğrula" hash zincirini yeniden hesaplar ve tek byte değişikliğini yakalar | Ö4-4 |
| S7 | Robot olmadan simülasyon modunda tüm akış (bağlan → test → sonuç → doğrula) uçtan uca çalışır | Geliştirme |

**Görev değerlendirme kuralları (başlangıç eşikleri, ayar dosyasından okunur):**

| Görev | Geçti koşulu |
|---|---|
| Statik Denge (A) | 30 s boyunca ID1 görünür, yer değiştirme < 10 cm, eğim hep ±15° içinde |
| Robot Yönlendirme (B) | Seçilen yönde hareket; kat edilen mesafe 0,8–1,2 m (dönüşte ±20°) |
| Şarj Etme (C) | ID1–ID3 mesafesi < 15 cm **ve** telemetri `chg=1`; ikisi arası ≤ 5 s |
| Bütünleşik (E) | 5 s denge → hedefe hareket → ID2 baştan sona ID1'e yakın (kutu düşmedi) → istasyon + şarj başladı |

## Tech Stack

- Flutter 3.50.1 stable, Dart 3.14
- Hedef: Android (test cihazı: Redmi Note 10S). iOS kodu bozulmaz ama derlemesi Mac gerektirir.
- Paketler (en az bağımlılık ilkesi; her biri şart olduğu için var):

| Paket | Neden |
|---|---|
| `flutter_blue_plus` | BLE (Android + iOS) |
| `camera` | Önizleme + kare akışı + video kaydı |
| `opencv_dart` | ArUco tespiti + `solvePnP` — **en riskli bağımlılık, ilk iş denenir** |
| `crypto` | SHA-256 hash zinciri |
| `path_provider` | Test klasörlerinin yeri |
| `permission_handler` | Android 12+ `BLUETOOTH_SCAN/CONNECT`, kamera |
| `wakelock_plus` | Test sırasında ekran kapanmasın |

State yönetimi için ek paket yok: Flutter'ın kendi `ValueNotifier` / `ChangeNotifier`'ı.
PDF dışa aktarma yok, HTML rapor yeterli (gerekirse sonra eklenir).

## Robot ↔ Telefon Arayüz Sözleşmesi

**Gerçek robot (2026-12-23, `Rapor/denge_robot`): BLE yok, WiFi + WebSocket.** Uygulama varsayılan
olarak bunu okur (`lib/robot/wifi_link.dart`), robot kodu değişmez:

- Telefon robotun `DengeRobotu` ağına bağlanır; adres `ws://192.168.4.1:81/`, olmazsa `denge.local`,
  ya da Bağlantı ekranından elle. Uygulama robota hiçbir şey göndermez.
- Robotun 25 Hz satırı ≤ 10 Hz'e seyreltilir: `e` → `pitch` (dik duruştan sapma), `s` → `mode`; `seq`'i
  uygulama sayar (TCP'de kayıp paket olmaz; kopma süreyle ölçülür).
- `bat_pct` ve `chg` bu kodda YOK → ekranda "Robot göndermiyor", Şarj ve Bütünleşik görevler kaldı.
  `Rapor/denge_robot_v2` bu alanları ekler (bölücü lehimlenip `config.h`'de pinler açılınca).
- BLE seçilmedi: kod `WiFi.setSleep(false)` kullanıyor, bu BLE ile birlikte ESP32'yi çökertir.

Aşağıdaki BLE sözleşmesi yalnız `--dart-define=BLE=1` derlemesinde geçerlidir (GRno raporu §3.1.3).
Robot hazır olunca T14'te doğrulanır; sapma olursa uygulama "Tanılama"da nedenini gösterir.

- BLE GATT sunucusu robotun ESP32'sinde. Cihaz adı `CDTP89-ROBOT`; adında `CDTP89` geçen
  cihaza kendiliğinden bağlanılır, geçmeyen "Yakındaki cihazlar"dan elle seçilir
  (yalnız UART UUID'sine göre otomatik bağlanılmaz: salonda başka ekiplerin ESP32'leri de olabilir).
- Servis `6e400001-b5a3-f393-e0a9-e50e24dcca9e`; telemetri (notify) `6e400003-…`.
  Telemetri karakteristiği farklıysa ilk özel notify karakteristiği kullanılır.
- Robot MTU 517 kabul etmeli (`BLEDevice::setMTU(517)`); yoksa 20 bayttan uzun satır kesilir.
  Robot satırı kendisi 20 baytlık parçalara bölerse de olur.
- Telemetri: tek satır JSON, < 180 bayt, `\n` ile biter (yoksa `{…}` sınırından ayrılır),
  hedef 5 Hz (GRno; 10 Hz'e kadar sorun yok), şart ≥ 1 Hz:

```json
{"t":123456,"seq":812,"pitch":-1.8,"yaw":92.4,"bat_v":11.62,"bat_pct":78,"chg":1,"docked":1,"mode":"DOCK","cmd":"STOP","steps_l":10432,"steps_r":10398}
```

- Uygulama **zorunlu** olarak yalnız `t, seq, pitch` alanlarına dayanır (`bat_pct`, `chg` yoksa "bilinmiyor"); diğerleri varsa gösterilir.
  (Motor tipi — step / DC — henüz kesin değil; `steps_*` olmayabilir.)
- Telefon → robot: GRno'da kanal yok; uygulama yalnız dinler. (Komut karakteristiği
  `6e400002-…` ileride gerekirse diye ayrılmış.) **Hareket komutu telefondan gönderilmez** (şartname §5.1).
- Kopma: > 2 s veri gelmezse uygulama uyarır; GRno'ya göre test sırasında olursa görev "kaldı" (T9).
- Robotsuz deneme: `tool/fake_robot.py` (Windows PC'den BLE) veya `tool/fake_robot_esp32/` (herhangi bir ESP32).

## Commands

```
flutter pub get
flutter analyze
flutter test
flutter run                      # bağlı telefona
flutter run --dart-define=SIM=1  # simülasyon modu (robotsuz)
flutter build apk --release
```

## Project Structure

```
lib/
  main.dart
  config.dart          → eşik değerleri (tek yerde, finalden önce kilitlenir)
  robot/               → robot-link: telemetry.dart, ble_link.dart, sim_link.dart
  vision/              → vision: aruco_tracker.dart, pose.dart
  motion/              → motion: classifier.dart
  tasks/               → task-eval: tasks.dart, evaluator.dart
  recording/           → recording: recorder.dart, ledger.dart, report.dart
  screens/             → 5 ekran
  ui/                  → ui-design: theme.dart (token'lar), widgets.dart (ortak bileşenler)
test/                  → saf Dart mantığının birim testleri (aynı klasör yapısı)
SPEC.md, SPEC-<module>.md
```

## Code Style

Dart resmi stili (`dart format`, `flutter_lints`). Mantık widget'lardan ayrı, saf Dart sınıflarında tutulur ki test edilebilsin:

```dart
class Telemetry {
  final int t, seq, batPct;
  final double pitch;
  final bool charging;

  Telemetry.fromJson(Map<String, dynamic> j)
      : t = j['t'] as int,
        seq = j['seq'] as int,
        pitch = (j['pitch'] as num).toDouble(),
        batPct = j['bat_pct'] as int,
        charging = j['chg'] == 1;
}
```

- Dosya adları `snake_case`, sınıflar `PascalCase`.
- Kod tanımlayıcıları İngilizce, arayüz metinleri Türkçe.
- Eşik değerleri kodda sabit yazılmaz; `config.dart`'tan okunur.

## Testing Strategy

- **Birim test (`flutter test`)**: telemetri ayrıştırma, kopma tespiti, hareket sınıflandırıcı, görev değerlendirici, hash zinciri. Bunlar puanı doğrudan belirleyen mantık; her biri en az bir test.
- **Cihaz üstü manuel test**: kamera, ArUco, BLE. Sahte robot = üstünde ID1 işaretli kutu elle itilir, mesafe şeritmetreyle doğrulanır.
- **İşaret yerleşimi** (`markers/print_id*.svg`, %100 ölçekle basılır): ID0 15 cm zemine düz (zemin
  koordinatının orijini; +y = işaretin üst kenarı). ID1 9 cm robotun üstüne düz, **üst kenarı robotun
  önüne** bakar (yön = robotun baktığı yön). ID2 4,5 cm kutunun üstüne, ID3 9 cm istasyona düz
  (yan yatırmadan; yatay ya da dik duvar olabilir). Konum = her işaretin `solvePnP`'si, ID0'a göre.
- **Simülasyon modu**: robot olmadan uçtan uca akış (S7).
- **Saha provası**: proje pazarı ışığında işaretlerin okunduğu bir kez denenir.

## Boundaries

- **Always:** `flutter analyze` + `flutter test` geçmeden commit yok; eşikler `config.dart`'ta; her test kaydı hash zincirine eklenir.
- **Ask first:** Yeni paket eklemek; arayüz sözleşmesini (BLE UUID / JSON alanları) değiştirmek — EHM'yi etkiler.
- **Never:** Telefondan hareket komutu göndermek; sonuç dosyalarını düzenleyen bir ekran/fonksiyon eklemek; finalden sonra eşik değiştirmek.

## Open Questions

1. ~~Arayüz sözleşmesi donduruldu mu?~~ → GRno §3.1.3 varsayılan (2026-11-24); robot hazır olunca T14'te doğrulanır.
2. ~~Robot ESP32 mi?~~ → Evet, ESP32-WROOM-32, BLE (2026-11-24).
3. ArUco işaretleri (A4 baskı, ID0–ID3) kimin sorumluluğunda basılacak?
4. iOS derlemesi için ekipte Mac erişimi var mı? Yoksa iOS "kod hazır, derlenmedi" olarak raporlanır.
