# Task List — ÇDTP Grup 89 Mobil Uygulama

Plan: `tasks/plan.md`. Her task bitince: `flutter analyze` + `flutter test` temiz,
ve rapor sonunda **sıradaki task'ın effort'u** yazılır.

---

## Faz 1 — Temel + risk denemesi

- [x] **T1: Proje iskeleti telefonda açılıyor** · effort: **medium** · Boyut: M
  - Açıklama: `flutter create` (org: `tr.edu.yildiz.cdtp79`), `config.dart`
    (eşikler), 5 boş ekran ve aralarında gezinme.
    _Değişiklik:_ Paketler ve manifest izinleri, onları kullanan task'ta eklenir
    (camera + opencv_dart + kamera izni → T2; BLE + izinler → T5; crypto/path_provider/wakelock → T11–T12).
  - Kabul:
    - [x] Uygulama Redmi Note 10S'ta açılıyor, 5 ekran arasında geçiliyor
    - [x] `config.dart` SPEC'teki tüm eşikleri tek yerde tutuyor
    - [x] `flutter analyze` uyarısız
  - Doğrulama: `flutter run` → telefonda elle gezin; `flutter analyze`
  - Bağımlılık: yok
  - Dosyalar: `pubspec.yaml`, `lib/main.dart`, `lib/config.dart`, `lib/screens/*.dart`, `android/app/src/main/AndroidManifest.xml`

- [x] **T2: ArUco canlı tespit denemesi (spike)** · effort: **max** · Boyut: S
  - Açıklama: Kamera kare akışı → `opencv_dart` ArucoDetector (`DICT_4X4_50`) → bulunan
    ID'ler ve köşeler önizleme üstüne çizilir, fps gösterilir. En riskli bağımlılık burada doğrulanır.
  - Kabul:
    - [x] Ekrana tutulan basılı ID 0 ve ID 1 işaretleri doğru ID ile çerçeveleniyor
      _(PC ekranındaki `markers/sheet_0-3.png`: ID 0–3'ün dördü de doğru, çerçeveler hizalı)_
    - [x] Analiz hızı ≥ 10 fps (640×480) _(debug derlemede 720×480 @ 30 fps = kamera tavanı)_
    - [x] Release APK derleniyor (`flutter build apk --release`) — FFI kütüphanesi pakete giriyor
      _(arm64 release: 27,8 MB, `libdartcv.so` 12,4 MB; telefonda release modda 30 fps, ID 0–3)_
      _ponytail: yalnız arm64 derleniyor; 32-bit bir telefon gerekirse `--target-platform` eklenir._
  - Doğrulama: Telefonda elle; fps sayacı ekranda. **Başarısızsa dur → B planı kararı (plan.md Risks).**
  - Bağımlılık: T1
  - Dosyalar: `lib/vision/aruco_tracker.dart`, `lib/screens/calibration_screen.dart`, `pubspec.yaml`, `tool/make_markers.dart`
  - _Öğrenilen:_ opencv_dart 2.x, dartcv C++ sarmalayıcısını derleme anında CMake ile derler.
    Windows'ta `flutter test` için **VS Build Tools 2026 (C++)**, Android için SDK `cmake/4.1.2` (ninja) + NDK 28.2 gerekir.
    Modüller `pubspec.yaml` → `hooks.user_defines.dartcv4.include_modules` (aruco + calib3d açık).

### Checkpoint 1
- [x] Uygulama telefonda çalışıyor, ArUco ≥ 10 fps
- [x] opencv_dart kararı verildi (devam / B planı) — **insan onayı** → devam (2026-11-24)

---

## Faz 2 — Robot bağlantısı (Ö4-1)

- [x] **T3: Telemetri modeli + bağlantı durumu (saf Dart)** · effort: **high** · Boyut: S
  - Açıklama: JSON satırı → `Telemetry`; eksik/bozuk alan çökertmez. `LinkHealth`: son paket
    zamanından "canlı / koptu (> 2 s)" kararı, `seq` atlamasından kayıp paket sayısı, ölçülen Hz.
  - Kabul:
    - [x] SPEC'teki örnek paket doğru ayrışıyor; `steps_*` yoksa da çalışıyor
    - [x] 2,1 s paket gelmezse `stale=true`, paket gelince `false`
    - [x] Hz ölçümü 10 Hz akışta 9–11 arası
  - Not: Bozuk satır → `null` (atlanır). İsteğe bağlı alanlar `raw` içinde. Hz 2 s pencereden
    (1 Hz akışta 1 s pencere 0/1/2 zıplıyor). Zaman `Duration` olarak dışarıdan verilir.
  - Doğrulama: `flutter test test/robot/`
  - Bağımlılık: T1
  - Dosyalar: `lib/robot/telemetry.dart`, `lib/robot/link_health.dart`, `test/robot/telemetry_test.dart`

- [x] **T4: Simülasyon modu + canlı Bağlantı ekranı** · effort: **medium** · Boyut: S
  - Açıklama: `RobotLink` arayüzü + `SimLink` (10 Hz sahte eğim/şarj; butonla "kopma" taklidi).
    Bağlantı ekranı: eğim, şarj %, şarj oluyor mu, Hz, son paket yaşı; > 2 s'de kırmızı.
  - Kabul:
    - [x] `--dart-define=SIM=1` ile değerler ekranda canlı akıyor
    - [x] "Kopma taklidi" → 2 s içinde kırmızı uyarı; geri gelince yeşil
  - Doğrulama: `flutter run --dart-define=SIM=1` telefonda
  - Bağımlılık: T3
  - Dosyalar: `lib/robot/robot_link.dart`, `lib/robot/sim_link.dart`, `lib/screens/connection_screen.dart`

- [x] **T5: Gerçek BLE bağlantısı** · effort: **max** · Boyut: M
  - Açıklama: `BleLink` (`flutter_blue_plus`): Android 12+ izinleri, `CDTP89-ROBOT` tarama,
    bağlanma, telemetri notify aboneliği, satır birleştirme, otomatik yeniden bağlanma.
    Kopma olayları loglanır. (`PING`/`DOCK` yazma çıkarıldı: GRno'da telefon → robot kanalı yok.)
  - Sözleşme sapmalarına dayanıklılık (kullanıcı isteği, 2026-11-24): ad tutmazsa elle seçim,
    farklı notify UUID, MTU 23 parçaları, satır sonu yok, NUL, GATT önbelleği, izin/Bluetooth kapalı,
    "Tanılama" (ham satır + ayrıştırma hatası + olay günlüğü). Sahte robot: `tool/fake_robot.py`,
    `tool/fake_robot_esp32/`.
  - Kabul:
    - [x] Sahte robot bulunup bağlanıyor (Windows PC `tool/fake_robot.py` → Redmi Note 10S, MTU 512)
    - [x] Telemetri ≥ 1 Hz ekranda (5 Hz); kopunca/susunca kendiliğinden yeniden bağlanıyor
    - [x] İzin reddedilince anlaşılır Türkçe mesaj; Android artık sormuyorsa Ayarlar yolu yazıyor
  - Cihazda doğrulandı (2026-11-24): `--cycle` ile tam satır / 20 bayt parça / satır sonu yok →
    hepsi 4,5–5,0 Hz, 0 ayrıştırma hatası; 20 s sessizlik → 2 s'de kırmızı, 5 s'de bağlantı
    yenilendi, veri dönünce kendiliğinden yeşil (kayıp 97, kesinti 20,3 s doğru sayıldı);
    uygulama kapatılıp açılınca hatırlanan cihaza dokunmadan bağlandı.
  - Gerçek robotta (T14) bakılacak: Windows sahte robotu yayın adresini değiştirdiği için
    "robot kapanıp açılınca aynı cihaza dönme" ESP32'nin sabit MAC'iyle doğrulanmalı;
    `tool/fake_robot_esp32` bu bilgisayarda derlenmedi (ESP32 araç zinciri yok) → EHM derlesin.
  - Bağımlılık: T4, **Açık Soru 1 (sözleşme)** → GRno varsayıldı
  - Dosyalar: `lib/robot/ble_link.dart`, `lib/screens/connection_screen.dart`, `AndroidManifest.xml`
  - Not: `flutter_blue_plus` 2.x lisansı eğitim için ücretsiz; her Android derlemesinde paket/uygulama
    adı ve sürümü yazarına gönderiliyor (kullanıcı kabul etti, 2026-11-24).

### Checkpoint 2
- [x] `flutter test` yeşil (33); sim + gerçek BLE (PC sahte robot) ile canlı eğim/şarj; 2 s kopma uyarısı çalışıyor (S1, S2)

---

## Faz 3 — Görüntü

- [ ] **T6: Zemin üzerinde metre cinsinden konum** · effort: **max** · Boyut: M
  - Açıklama: `solvePnP` ile her işaretin kameraya göre pozu → ID0 (zemin referansı, 15 cm)
    koordinatına çevrilir → (x, y, yaw). EMA yumuşatma; işaret ≤ 0,5 s kaybolursa son konum tutulur.
    Kalibrasyon ekranı: 4 işaretten hangileri görünüyor (sahne kontrolü).
  - Kabul:
    - [x] Dönüşüm matematiği birim testli (bilinen poz → bilinen x, y, yaw); ayrıca sentetik
      perspektif sahne + gerçek ArUco tespitiyle 1 m → 0,994 m, 90° → 90,0°
    - [ ] ID1'li kutu şeritmetreyle 1,00 m itilince uygulama 0,90–1,10 m okuyor (3 denemede 3)
    - [ ] Kutu 90° döndürülünce yaw farkı 70°–110°
  - Doğrulama: `flutter test test/vision/`; tripod + şeritmetre ile elle
  - Not (2026-11-24): Önce yalnız ID0 homografisi denendi (kamera parametresinden bağımsız
    diye); gerçek tespitte ID0 köşelerindeki ~0,3 px hata 1 m'yi 1,18 m yaptı → bırakıldı.
    Her işaretin kendi `solvePnP`'si: odak ±%10 yanlışken bile 0,97–1,02 m. Yön işaretin
    x ekseninden (robot öne/arkaya eğilince bozulmaz). Baskı: `markers/print_id*.svg`
    (gerçek ölçü + 10 cm cetvel, `dart run tool/make_markers.dart`).
  - Bağımlılık: T2
  - Dosyalar: `lib/vision/pose.dart`, `lib/vision/aruco_tracker.dart`, `lib/screens/calibration_screen.dart`, `test/vision/pose_test.dart`

---

## Faz 4 — Hareket (Ö4-2)

- [x] **T7: Hareket/yön sınıflandırıcı (saf Dart)** · effort: **high** · Boyut: S
  - Açıklama: Son ~0,5 s konum geçmişi + eğim → {statik denge, hareket, dönüş, toparlanma} ve
    {ileri, geri, sol, sağ}. Eşikler `config.dart`'tan (hız 3 cm/s, dönüş 15°/s, eğim 8°).
  - Kabul:
    - [x] Plan PDF'indeki 4 kuralın her biri için en az bir test (15 test)
    - [x] İleri/geri ayrımı robotun baktığı yöne göre (yaw), kameraya göre değil
  - Not: Öncelik toparlanma → dönüş → hareket → statik; eşikler arası "belirsiz".
    Eğim hızı eşiği (25°/s) ve 0,5 s pencere config'te. Telemetri yoksa yalnız konum.
  - Doğrulama: `flutter test test/motion/`
  - Bağımlılık: T6 (yalnız `Pose` tipi), T3
  - Dosyalar: `lib/motion/classifier.dart`, `test/motion/classifier_test.dart`

- [x] **T8: Canlı Test ekranı** · effort: **medium** · Boyut: S
  - Açıklama: Kamera önizlemesi + işaret kutuları + durum etiketi ("İleri gidiyor",
    "Sola dönüyor"), eğim, şarj, bağlantı noktası.
  - Kabul:
    - [x] Kutu elle itilince etiket < 1 s içinde doğru değişiyor (S3) — kullanıcı doğruladı
  - Doğrulama: Telefonda elle, SIM=1 ile
  - Not: Kamera kodu ortak `screens/camera_view.dart`'a taşındı (Kalibrasyon da kullanıyor).
    Kod hazır; etiket testi basılı işaretlerle (T6 testiyle birlikte) yapılacak.
  - Bağımlılık: T7, T4
  - Dosyalar: `lib/screens/test_screen.dart`

### Checkpoint 3
- [ ] Sim telemetri + gerçek kamera ile canlı hareket/yön etiketi — **insan onayı**

---

## Faz 5 — Görev değerlendirme (Ö4-3)

- [x] **T9: Görev değerlendirici (saf Dart)** · effort: **high** · Boyut: S
  - Açıklama: 4 görev (Statik Denge, Yönlendirme, Şarj, Bütünleşik) için zaman serisi
    (konum + telemetri) → geçti/kaldı + ölçülen değerler + gerekçe. Otomatik bitiş koşulları.
  - Kabul:
    - [x] Her görev için en az bir "geçti" ve bir "kaldı" testi (SPEC tablosu)
    - [x] Sınır değerleri test edildi (0,79 m kaldı, 0,80 m geçti, 1,21 m kaldı)
    - [x] Kutu (ID2) robottan uzaklaşınca Bütünleşik görev "kaldı: kutu düştü"
    - [x] Test süresince > 2 s telemetri kesintisi → "kaldı: bağlantı koptu" (GRno §3.2;
      `LinkHealth.gaps` T5'te hazır)
  - Doğrulama: `flutter test test/tasks/`
  - Bağımlılık: T7
  - Dosyalar: `lib/tasks/evaluator.dart`, `test/tasks/evaluator_test.dart`
  - Not: Yönlendirme = jürinin seçtiği komut (ileri/geri 1 m, sola/sağa 90°). Bütünleşik'te
    "hedefe hareket" = başlangıçtan ≥ 0,5 m uzaklaşma (config). `Verdict.done` T10'da otomatik bitiş için.

- [ ] **T10: Test akışı: seç → Başlat → Bitir → Sonuç** · effort: **medium** · Boyut: S
  - Açıklama: Görev seçimi, "Testi Başlat" = başlangıç zaman damgası, kronometre,
    "Testi Bitir" veya otomatik bitiş, Sonuç ekranında karar + değerler.
  - Kabul:
    - [x] Kronometre jüri kronometresiyle ±2 s içinde (60 s'lik testte) — kronometre 60,6 s,
      video kodlayıcısının bağımsız saati 61,0 s (fark 0,4 s; kayıt Başlat'tan az önce başlıyor)
    - [ ] SIM=1 + itilen kutu ile 4 görevin her biri uçtan uca sonuç veriyor
  - Doğrulama: Telefonda elle + kronometre
  - Bağımlılık: T9, T8
  - Dosyalar: `lib/screens/test_screen.dart`, `lib/screens/result_screen.dart`

---

## Faz 6 — Kayıt (Ö4-4)

- [x] **T11: Test sırasında video + log kaydı** · effort: **max** · Boyut: M
  - Açıklama: Başlat'ta video kaydı başlar, kare analizi sürerken devam eder. Cihaz
    desteklemezse yedek: 2 fps JPEG. `log.jsonl` (10 Hz konum, telemetri, olaylar, zaman damgası).
    Test klasörü: `tests/<tarih-saat>_<görev>/`.
  - Kabul:
    - [x] Redmi Note 10S'ta kayıt sırasında analiz ≥ 8 fps sürüyor (yoksa JPEG yedeği devrede)
      — 60 s'de en düşük 16, ortalama 19,9 fps; video 640×480, 20 fps
    - [x] Klasörde `video.mp4` (veya `frames/`) + `log.jsonl` oluşuyor, oynatılabiliyor
      — 61,0 s, 1220/1220 kare çözüldü; log 10 Hz konum + her telemetri paketi + olaylar
  - Doğrulama: Telefonda 60 s test → dosyaları `adb pull` ile incele
  - Bağımlılık: T10
  - Dosyalar: `lib/recording/recorder.dart`, `lib/screens/test_screen.dart`
  - Not: camera_android_camerax 0.7'de `startVideoRecording(onAvailable: …)` verilmezse kare
    analizi kapanıyor; kendi akışımız açıkken verilirse eklenti ikinci akış kuruyor. Sıra: kendi
    akışını kapat → kaydı akışla başlat → bitince kendi akışını yeniden aç (`CameraView`).
    JPEG yedeği (`Config.recordVideo = false` ya da kayıt başlamazsa) birim testli, cihazda
    çalıştırılmadı (video destekleniyor). Klasör: uygulama belgeleri/`tests/` (debug'da
    `adb exec-out run-as … cat` ile çekilir). Test sırasında sekme değişirse günlük "yarıda
    bırakıldı" ile kapanır, video kaybolur.

- [x] **T12: result.json + hash zinciri + Doğrula** · effort: **high** · Boyut: S
  - Açıklama: Video/log/result SHA-256'ları `result.json`'a; `result.json` özeti + önceki
    testin özeti `ledger.jsonl`'e. "Doğrula" tüm zinciri yeniden hesaplar. Uygulamada düzenleme yolu yok.
  - Kabul:
    - [x] Testte: dosyada tek byte değişince Doğrula "BOZUK: <test>" diyor
    - [x] Ortadaki bir test silinince zincir kırığı yakalanıyor
      (klasör silinirse "EKSİK", ledger satırı silinirse "ZİNCİR KIRIK: <sonraki> öncesi")
  - Not: `TestRecorder.finish` mühürler (yarıda bırakılan test de). `result.json` klasördeki tüm
    dosyaları (video, log, `frames/*`) özetler; eklenen/silinen dosya ve zincirde olmayan klasör
    ("KAYITSIZ") da raporlanır. Doğrula düğmesi Sonuç ekranında. Anahtarsız zincir: tüm zinciri
    yeniden hesaplayan ya da son testi satırıyla silen biri yakalanmaz (dış çapa gerekirse T13
    raporuna son özet yazılabilir).
  - Doğrulama: `flutter test test/recording/`
  - Bağımlılık: T11
  - Dosyalar: `lib/recording/ledger.dart`, `lib/screens/result_screen.dart`, `test/recording/ledger_test.dart`

- [x] **T13: Geçmiş ekranı + HTML rapor** · effort: **medium** · Boyut: S
  - Açıklama: Tüm testlerin listesi (tarih, görev, karar), seçilen test için Sonuç ekranı;
    `report.html` (test adı, tarih, süre, mesafe, karar, hash'ler) klasöre yazılır.
  - Kabul:
    - [x] Geçmişte tüm testler görünüyor; HTML telefonda tarayıcıda açılıyor
      _(2026-11-25, Redmi Note 10S release: Geçmiş listesi + Sonuç → "Raporu tarayıcıda aç" → Chrome)_
  - Doğrulama: Telefonda elle
  - Not: `report.html`, `result.json`'dan önce yazılıp mühüre girer (değişirse Doğrula "BOZUK").
    Açma: önbelleğe kopya + FileProvider + `MainActivity`'de `cdtp79/open` kanalı (yeni paket yok).
    T13 öncesi kayıtlarda rapor yok; sonradan eklenmez (klasöre dosya eklemek "fazla" sayılır).
  - Bağımlılık: T12
  - Dosyalar: `lib/recording/report.dart`, `lib/screens/history_screen.dart`

### Checkpoint 4
- [ ] S1–S7 simülasyon modunda sağlanıyor; tamper testi yakalıyor — **insan onayı**

---

## Faz 6b — Görsel tasarım: koyu tema (`ui-design`, robotu beklerken)

Kaynak: `SPEC-ui-design.md` (onaylı) + önizleme tuvali. Yalnız sunum değişir: `robot/`, `vision/`,
`motion/`, `tasks/`, `recording/` dosyalarına dokunulmaz; metinlerin anlamı ve ekrandaki bilgiler aynı.
Sıra: tema → Bağlantı (durum mantığı + ilk bileşenler) → kamera ekranları (en riskli: fps) → Sonuç/Geçmiş → Android kabuğu.

- [x] **T16: Koyu tema temeli** · effort: **medium** · Boyut: S
  - Açıklama: `lib/ui/theme.dart`: `AppColors` (SPEC-ui-design token'ları), `AppText` (tabular sayı
    stilleri), `appTheme()` = `ColorScheme.dark` eşlemesi + bileşen temaları (AppBar, NavigationBar,
    Card, Filled/Outlined/Text düğme, Chip, Dialog, SnackBar, ListTile, Divider, ExpansionTile,
    ProgressIndicator). `main.dart` bunu kullanır. Ekranlar henüz elden geçmez; tema her yere kendiliğinden yayılır.
  - Kabul:
    - [x] `test/ui/contrast_test.dart`: her metin rengi × her yüzey ≥ 4,5:1; `lineControl` ≥ 3:1
      (bg/surface1/surface2 üstünde; surface3'te 2,8 → orada kullanılmaz); `ink`/vurgu ve `inkDanger`/`bad` ≥ 4,5:1 (UI3)
    - [x] Uygulama telefonda koyu açılıyor, 5 sekme okunur; eski 103 test yeşil
      _(2026-11-25: kullanıcı Redmi Note 10S'ta tüm sekmeleri kontrol etti)_
      _(108 test yeşil; release APK derlendi; telefon bağlı değildi → cihaz kontrolü bekliyor)_
  - Not: Ekranlar T17–T20'de elden geçene kadar Bağlantı ve Sonuç'taki açık yeşil/kırmızı kartlar
    koyu kaplara (`okContainer`/`badContainer`) çevrildi; yoksa açık yazı açık zeminde kalıyordu.
    Alt gezinmenin üst çizgisi tema ile verilemediği için `main.dart`'ta `DecoratedBox`.
  - Doğrulama: `flutter test test/ui/`; `flutter analyze`; telefonda elle
  - Bağımlılık: yok
  - Dosyalar: `lib/ui/theme.dart`, `lib/main.dart`, `test/ui/contrast_test.dart`

- [x] **T17: Bağlantı ekranı + bağlantı durumu bileşenleri** · effort: **medium** · Boyut: M
  - Açıklama: `lib/ui/widgets.dart` başlar: `linkState(conn)` (Aranıyor / Canlı / Koptu — paket hiç
    yoksa aranıyor), `StatusPill`, `LinkPill` (500 ms'de yenilenir; SİM modunda önünde `warn` "SİM"
    rozeti), `MetricTile`, `SectionLabel`. Bağlantı ekranı önizlemedeki gibi: durum kartı (canlı /
    koptu / aranıyor + SİMÜLASYON), 2×2 metrik (Eğim ±15° çubuğu, Şarj çubuğu, Son paket, Alınan/kayıp),
    Diğer alanlar çipleri, Yakındaki cihazlar, Tanılama. Eşik yazıları `Config`'ten.
  - Kabul:
    - [x] Widget testi: her durumda pill/kart metin gösteriyor, renk tek işaret değil (UI4); SİM rozeti (UI9)
    - [x] `connection_screen_test` yeni düzende geçiyor (değer/birim ayrı aranır, anlam aynı);
      `textScaler: 1.3`'te taşma yok (UI5) _(392×873 dp; aranıyor, koptu, SİM durumları; 114 test yeşil)_
    - [x] SIM=1 ile telefonda: canlı → "Kopma taklidi" → kırmızı kart, geri gelince yeşil
      _(2026-11-25, Redmi Note 10S release SIM=1: 10 Hz canlı → koptu 0 Hz → geri yeşil; kayıp 188, kesinti 1 kez 18.9 s)_
  - Not: `linkState`/`linkPillText` saf fonksiyon (`LinkHealth` + `now`) → testli. Widget testinde
    `RobotConnection.dispose()` sahte saat bölgesinde asılı kalıyor → `tester.runAsync(robot!.dispose)`.
    Koptu durumu gerçek saatle 2,1 s beklenerek test ediliyor. İki metrik kutusu `IntrinsicHeight` ile
    eşit boy (içinde `LayoutBuilder` olamaz → eğim çubuğunda `Align`). Spec'teki UI2 grep'i
    `AppColors.`'u da yakalar → `\bColors\.` ile aranmalı. Yakındaki cihazlar mantığı aynı (bağlanınca `nearby` boşalır).
  - Doğrulama: `flutter test`; telefonda SIM=1
  - Bağımlılık: T16
  - Dosyalar: `lib/ui/widgets.dart`, `lib/screens/connection_screen.dart`, `test/ui/widgets_test.dart`,
    `test/screens/connection_screen_test.dart`

- [x] **T18: Kamera katmanı + Kalibrasyon ekranı** · effort: **medium** · Boyut: M
  - Açıklama: `CameraView`: işaret çerçevesi önce 8 px siyah hale sonra ID rengi (ID0 beyaz, ID1
    camgöbeği, ID2 pembe, ID3 mor), etiket çipi "ID1"; kamera kenarları siyah; açılamazsa ikon + mesaj.
    `HudChip`, `MarkerBadge`. Kalibrasyon: üst çubukta `LinkPill`, kamera üstünde fps ve "3/4" çipleri,
    SAHNE KONTROLÜ kartı (görünüyor / görünmüyor / tespit bozuk / son konum), BAŞLANGIÇTAN kartı.
  - Kabul:
    - [x] Basılı ID0–ID3 ile telefonda: her çerçeve kendi renginde, açık ve koyu zeminde seçiliyor
    - [x] Kalibrasyonda analiz hızı T2'deki gibi ~30 fps (çerçeve çizimi yavaşlatmıyor); `BackdropFilter` yok
      _(2026-11-25, Redmi Note 10S release SIM=1, PC ekranında `sheet_0-3.png`: 4/4, 29–30 fps, renkler ve etiketler doğru)_
  - Not: HUD yazısı beyaz karede ≥ 4,5:1 (spec'teki 7:1 yalnız koyu karede). SİM modunda başlık "Sahne Kalibrasy…" diye kısalıyor
    (SİM rozeti yer kaplıyor; gerçek modda sığıyor). Yön "-0°" → "0°" düzeltildi.
  - Doğrulama: telefonda elle (basılı işaretler); `flutter analyze`
  - Bağımlılık: T17
  - Dosyalar: `lib/screens/camera_view.dart`, `lib/screens/calibration_screen.dart`, `lib/ui/widgets.dart`

- [x] **T19: Test ekranı — görev seçimi ve kayıt** · effort: **high** · Boyut: M
  - Açıklama: Kamera alt bandında hareket ikonu + 24'lük etiket + "Eğim · Şarj" (ID0/ID1 yoksa onu
    yazar). Boşta: alt panelde 2×2 görev kartı (`taskIcon`), Yönlendirme'de 4 yön çipi, 52'lik
    Testi Başlat. Kayıtta: yanıp sönen KAYIT çipi (kare saatinden; ek zamanlayıcı yok), "video · N fps",
    56'lık kronometre, görev · komut, `bad` dolgulu Testi Bitir. Hazırlanırken/kaydederken çark + metin.
  - Kabul:
    - [x] 60 s kayıtlı testte analiz ortalaması ≥ 18 fps (T11: 19,9) — `log.jsonl` fps alanından (UI7)
      _(2026-11-25, profile derleme, SIM=1: 605 örnek, ort. 20,3 fps, en az 19, en çok 22)_
    - [x] Kronometre ±2 s (T10 ölçümü tekrar) ve hareket etiketi < 1 s'de değişiyor (S3, S4 bozulmadı)
      _(kronometre 60,45 s, videonun kendi süresi 60,68 s → 0,23 s. Etiket: sınıflandırıcı ve akış değişmedi,
      T8 ölçümü geçerli; basılı işaret elle itilerek yeniden ölçülmedi)_
    - [x] Widget/akış testleri yeşil; `grep -rn "Colors\.\|Color(0x" lib/screens` boş (UI2)
      _(119 test; grep `\bColors\.` ile boş — Geçmiş'teki son sabit renk de AppColors'a)_
  - Not: Kronometre 59,96 s'de "00:60.0" gösteriyordu (toStringAsFixed yuvarlar) → `formatClock` keser, testli.
    Cihazda bulunan, T11'den beri olan hata: kayıtta önizleme 90° dönüyor, işaret çerçeveleri kayıyordu
    (video ve analiz doğruydu). Neden: üç akış (önizleme + analiz + video) birden açılınca CameraX akış
    paylaşımına geçiyor, doku zaten dik geliyor, camerax eklentisi yine sensör açısı kadar döndürüyor.
    Ayrıca `CameraPreview` kayıt yönüyle, eklenti anlık yönle döndürüyor. Çözüm: `CameraView._Preview`
    (anlık yönle dış dönüş, kayıtta sensör dönüşü geri alınır; `Config.recordingPreviewPreRotated`, başka
    telefonda gerekirse false) + `lockCaptureOrientation(portraitUp)` (video hep dikey). Redmi'de doğrulandı.
    Ölçüm için profile derleme (AOT, run-as açık): debug derlemede Test ekranı 11 fps gösteriyor (JIT).
  - Doğrulama: telefonda SIM=1 + itilen kutu, 60 s test → `adb` ile log; `flutter test`
  - Bağımlılık: T18
  - Dosyalar: `lib/screens/test_screen.dart`, `lib/ui/widgets.dart`

### Checkpoint UI-1: kamera ekranları
- [ ] Kalibrasyon ve Test telefonda önizlemeye benziyor; kayıtta ≥ 18 fps — **insan onayı**

- [x] **T20: Sonuç ve Geçmiş ekranları** · effort: **medium** · Boyut: M
  - Açıklama: `VerdictBanner`; Sonuç: karar kartı, özet kartı (Görev / Başlangıç / Test süresi),
    ÖLÇÜMLER `MetricTile`'ları, KAYIT kartı (klasör mono, dosya çipleri, "SHA-256 ile mühürlendi"),
    Doğrula + Raporu tarayıcıda aç; Doğrula penceresi tek fonksiyona taşınır (iki ekran kullanır).
    Geçmiş: `LinkPill` + "Tüm kayıtları doğrula" düğmesi, özet sayıları (test / geçti / kaldı), gün
    başlıkları (BUGÜN / DÜN / tarih), karar hapı, SONUÇ YOK satırı, boş liste görünümü.
  - Kabul:
    - [x] Widget testi: Sonuç geçti/kaldı (ikon + metin); Geçmiş gün gruplama ve sayılar doğru;
      `textScaler: 1.3`'te taşma yok (UI5)
    - [x] Telefonda: Geçmiş → test → Sonuç → Doğrula TEMİZ; Geçmiş'ten tümünü doğrula aynı sonucu veriyor
      _(2026-11-25, profile SIM=1: ikisi de "TEMİZ: 6 test"; 125 test yeşil)_
  - Not: Cihazda bulunan: Doğrula 187 MB'ı ana isolate'te hashliyordu, ekranda bekleme işareti yoktu →
    düğmeye tekrar basılıp hesap katlandı, telemetri 10 → 5 Hz düştü, sonuç ~2,5 dk sonra geldi.
    Çözüm: `verifyAndShow` hesabı `Isolate.run`'da yapar, bu sırada kapatılamayan "Doğrulanıyor…"
    penceresi. İlk denemede "KAYITSIZ: 2026-11-25_01-09-14_sarj" çıktı: T12 öncesi (mühürsüz) bir
    geliştirme kaydı; kullanıcı onayıyla telefondan silindi. Sonuç ekranı başlangıç saatini
    gösterir (Test ekranı ve Geçmiş geçirir). `HistoryList` diskten bağımsız (testli).
  - Doğrulama: `flutter test`; telefonda elle
  - Bağımlılık: T17
  - Dosyalar: `lib/screens/result_screen.dart`, `lib/screens/history_screen.dart`, `lib/ui/widgets.dart`, `test/widget_test.dart`

- [ ] **T21: Android kabuğu + ekran görüntüleri** · effort: **medium** · Boyut: S
  - Açıklama: Adaptive ikon (API 26+): vektör ön plan (robot + ilaç artısı), `#0B0E13` arka plan,
    tek renk katman (Android 13 temalı). Açılış penceresi iki modda koyu, `values-v31`
    `windowSplashScreenBackground`. Sonra SIM=1 ile 6 ekranın görüntüsü `docs/screenshots/`'a.
  - Kabul:
    - [x] Ana ekranda yeni ikon _(MIUI başlatıcısı adaptive maskeyi uyguluyor)_
    - [ ] Temalı ikon açıkken tek renk görünüyor (UI8) — kullanıcı kontrol edecek (MIUI'de seçenek olmayabilir)
    - [x] Soğuk açılışta beyaz flaş yok (UI6)
      _(adb screenrecord ile soğuk açılış: kare parlaklığı ana ekrandan 155 → koyu pencere 29, sıçrama yok)_
    - [x] `docs/screenshots/` altında 6 ekran (Sonuç Raporu için)
      _(release SIM=1; durum çubuğu kırpıldı — MIUI demo modunu engelliyor, bildirimler rapora girmesin)_
  - Not: XML dosyaları küçük ama çok (ikon 3, stil 3, açılış 2).
    _ponytail: API 24–25 eski PNG ikonla kalır._
  - Doğrulama: telefonda elle; `flutter build apk --release`
  - Bağımlılık: T16
  - Dosyalar: `android/app/src/main/res/{mipmap-anydpi-v26,drawable,values,values-night,values-v31}/*`, `docs/screenshots/*`

### Checkpoint UI-2 (Checkpoint 4 ile birlikte)
- [ ] UI1–UI10 sağlandı: ekran görüntüleri önizlemeyle yan yana — **insan onayı**
- [ ] Aynı oturumda Checkpoint 4 (S1–S7 simülasyonda uçtan uca, tamper testi) yeni tasarımla yapılır

---

## Faz 7 — Entegrasyon (robot hazır olunca)

- [ ] **T22: Robot telemetrisi** · effort: **max** · Boyut: S
  - **Karar (2026-12-23):** Asıl kod (`Rapor/denge_robot`) WiFi/WebSocket ile yayınlıyor → BLE eklenmedi,
    uygulamaya `WifiLink` yazıldı. Robot kodu değişmeden eğim gelir. Aşağıdaki BLE notları geçersiz.
  - [x] `WifiLink` + testler (`test/robot/wifi_link_test.dart`); pil/şarj gelmezse "bilinmiyor"
  - [x] `Rapor/denge_robot_v2`: pil (GPIO35) + şarj kontağı (GPIO39) ölçümü, varsayılan kapalı; derlendi
  - [ ] Telefonda + gerçek robotta: bağlantı, eğim ≥ 1 Hz, 10 dk kopmasız
  - [ ] Ekip: iki bölücü (33k/10k) lehimlenecek; sonra v2 `config.h` pinleri açılıp yüklenecek
  - [ ] Ekip: asıl kodda eldiven (ESP-NOW) alıcısı yok → Ö2 ve Ö5 için gerekli
  - Not: Windows'ta `flutter test` için gereken VS Build Tools kaldırılmış; OpenCV testleri (16) çalışmıyor.
  - Açıklama: Ekibin haberleşme kodlarında (`Desktop/Rapor/sketch_dec17a/`, 2026-12-17) yalnız ESP-NOW
    var (eldiven → robot); robot → telefon BLE yok. Telemetri gelmezse `evaluate()` her görevi "bağlantı
    koptu" diye kaldı sayar → Ö4'ün tamamı ve Ö5 kayıtları buna bağlı. Robot koduna eklenecek tek dosya
    `telemetri_ble.h`: setup'ta `telemetriBaslat()`, loop'ta `telemetriGonder(egim, pilYuzde, sarj)`
    (millis ile 5 Hz; `delay` yok, denge döngüsünü bekletmez). Taban: `tool/fake_robot_esp32/` (hiç derlenmedi).
  - Dikkat:
    - `robot_haberlesme.ino`'daki `pitch` eldivenin (elin) eğimi; telemetriye robotun kendi eğimi gider.
      Robot eğimi, pil ve şarj bilgisi asıl robot kodunda (denge/motor); bu dosyada motorlar bile boş.
    - Robot koduna eldivendeki `WiFi.setSleep(false)` taşınmamalı: Wi-Fi ve BLE birlikteyken ESP32 modem
      uykusu ister, yoksa çöker ("Should enable WiFi modem sleep" hatası).
  - Kabul:
    - [ ] Robot kodunun kullandığı ESP32 çekirdek sürümüyle derleniyor
    - [ ] Robotta: uygulama `CDTP89-ROBOT`'a kendiliğinden bağlanıyor, eğim/pil/şarj ≥ 1 Hz; eldiven
      komutları aynı anda çalışmaya devam ediyor
  - Doğrulama: arduino-cli ile derleme (bu PC'de ESP32 araç zinciri yok → kurulur ya da EHM derler); robotta elle
  - Bağımlılık: robotun asıl kodu (denge + motor + pil + şarj algılama)
  - Dosyalar: robot kodu klasörü (`telemetri_ble.h` + asıl `.ino`'ya 2 satır)

- [ ] **T14: Gerçek robotla entegrasyon** · effort: **high** · Boyut: S
  - Açıklama: EHM ile sözleşme son kontrolü, gerçek ESP32 telemetrisi, robot üstünde ID1,
    kutuda ID2, istasyonda ID3; eşikler sahada `config.dart`'ta ayarlanır.
  - Kabul:
    - [ ] 4 görev gerçek robotla en az birer kez doğru karar veriyor
    - [ ] 10 dakikalık bağlantıda 2 s'den uzun kopma yok
  - Doğrulama: Sahada elle + log
  - Sahada bakılacaklar (2026-12-18 notu; robot, eldiven ve istasyon hazır, robot 2026-12-23'te geliyor):
    - 10 dk bağlantı testi eldiven de komut yollarken yapılır: robottaki ESP32 ESP-NOW (eldiven) ile
      BLE'yi (telefon) aynı radyoda paylaşıyor, kopma en çok burada çıkar.
    - Yönlendirme: görev 0,8–1,2 m istiyor ve robot 3 s durunca test kendiliğinden bitiyor
      (`guidanceStopHold`). GRno'da bir İLERİ/GERİ ~0,5 m; eldiven kodu (2026-12-17) ise el eğik kaldıkça
      20 Hz İLERİ yolluyor, robotun bunu nasıl yürüteceği henüz yazılmamış. Robot 0,5 m'lik parça
      yapıyorsa iki komut 3 s'den kısa arayla verilmeli ya da süre ayarlanır.
    - Bütünleşik: uygulama 5 s dengeyi başta arıyor (şartname §5.3), Ö5 metni hedefte 5 s bekleme
      diyor → akış: Başlat → 5 s bekle → eldivenle hedefe → 5 s bekle → yaklaşma bölgesi → istasyon.
    - İşaret yerleri: robot yuvadayken kamera ID3'ü görmeli ve ID1–ID3 yukarıdan bakınca < 15 cm
      (`dockMaxDistanceM`); ID1 kutunun yanında, ID2 kutunun üstünde, aralarında < 15 cm
      (`boxMaxDistanceFromRobotM`). Kamera başlangıç, hedef ve istasyonu birlikte görmeli.
    - ESP32'nin sabit MAC'iyle robot kapanıp açılınca aynı cihaza dönüyor mu (T5 notu).
  - Bağımlılık: T13, T22, robot, Açık Soru 1–2 (Faz 6b robot beklenirken biter; T14 ekranları yeni tasarımla test eder)
  - Dosyalar: `lib/config.dart`, gerekirse `lib/robot/telemetry.dart`

- [ ] **T15: Final protokolüyle prova + eşik kilidi** · effort: **medium** · Boyut: XS
  - Açıklama: Ö4 4 alt test + Ö5 4 tur prova, proje pazarı ışığında. Sonra eşikler kilitlenir (git tag).
  - Kabul:
    - [ ] Ö4'ün 4 maddesi + Ö5'in 4 turu kayıt üretti, Doğrula temiz
    - [ ] `git tag final-config`
  - Doğrulama: Prova kayıtları
  - Bağımlılık: T14

### Checkpoint 5 — Final
- [ ] Ö4 = 20/20 provada; eşikler kilitli; Sonuç Raporu için ekran görüntüleri alındı
