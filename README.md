# ÇDTP89 İzleme

İki tekerlekli denge robotunu telefondan izleyen Android uygulaması (YTÜ ÇDTP, Grup 89, Flutter).

- Robottan eğim, şarj ve durum bilgisini WiFi üzerinden alır.
- Kamerayla ArUco işaretlerini okur, robotun yerini ve yönünü metre cinsinden bulur.
- Seçilen görevi (statik denge, yönlendirme, şarj, bütünleşik) geçti/kaldı diye değerlendirir.
- Her testi video, günlük ve SHA-256 zinciriyle kaydeder. Kayıt sonradan değişirse "Doğrula" bunu yakalar.

<p>
  <img src="docs/screenshots/1_baglanti.png" width="200" alt="Bağlantı ekranı">
  <img src="docs/screenshots/3_test.png" width="200" alt="Test ekranı">
  <img src="docs/screenshots/5_sonuc.png" width="200" alt="Sonuç ekranı">
  <img src="docs/screenshots/6_gecmis.png" width="200" alt="Geçmiş ekranı">
</p>

## İndir ve kur

APK'lar: **[son sürüm](https://github.com/enes-ozbilgin/denge-robot/releases/latest)**. Android 7.0 veya üstü, 64 bit (arm64) telefon gerekir.

| Dosya | Ne zaman |
|---|---|
| `CDTP89_wifi.apk` | Normal sürüm. Robot WiFi ile yayın yapar. |
| `CDTP89_ble.apk` | Yedek. Yalnız robotta BLE'li kod yüklüyse çalışır. |

İkisi aynı telefona yan yana kurulabilir.

Telefonu robotun `DengeRobotu` ağına ya da robotla aynı WiFi ağına bağlayın; uygulama robotu kendisi bulur. Bulamazsa Bağlantı ekranındaki "Robot adresi"ne robotun IP adresini yazın.

## Geliştirmeye başla

Gerekenler:

- Flutter 3.50.1 (denenen sürüm; en az Dart 3.14)
- Android Studio → SDK Manager → SDK Tools: **NDK 28.2.13676358** ve **CMake 4.1.2**. OpenCV kaynaktan derlenir, bu yüzden ilk derleme uzun sürer.
- Kamera için gerçek bir telefon. Robot gerekmez: simülasyon modu sahte veri üretir.

```bash
git clone https://github.com/enes-ozbilgin/denge-robot.git
cd denge-robot
flutter pub get
flutter run --dart-define=SIM=1   # robotsuz (simülasyon)
flutter run                       # gerçek robotla (WiFi)
```

Değişiklikleri ayrı bir dalda yapıp pull request açın. Göndermeden önce:

```bash
flutter analyze
flutter test
```

Windows'ta `flutter test` için Visual Studio Build Tools ("C++ ile masaüstü geliştirme") gerekir, yoksa testler hiç başlamaz.

## Kod nerede

| Yer | İçinde ne var |
|---|---|
| `lib/config.dart` | Bütün eşikler ve adresler |
| `lib/robot/` | Robot bağlantısı: `WifiLink`, `BleLink`, `SimLink` (hepsi `RobotLink`), gelen satırı okuyan `Telemetry` |
| `lib/vision/` | ArUco tespiti ve zeminde konum |
| `lib/motion/` | Hareket ve yön sınıflandırma |
| `lib/tasks/` | Görevlerin geçti/kaldı kuralları |
| `lib/recording/` | Video, günlük, SHA-256 zinciri, HTML rapor |
| `lib/screens/`, `lib/ui/` | Ekranlar; tema ve ortak bileşenler |
| `test/` | Aynı klasör düzeninde testler |
| `markers/` | Basılacak işaretler (`print_id*.svg`, %100 ölçek): 0 zemin, 1 robot, 2 kutu, 3 istasyon |
| `tool/` | BLE denemek için sahte robot (PC ya da ESP32), işaret üretici |
| `SPEC.md`, `SPEC-*.md`, `tasks/` | Kararlar, robot ↔ telefon sözleşmesi, yapılacaklar |

### Örnek: robottan gelen yeni bir bilgiyi göstermek

Robot saniyede 25 kez bir JSON satırı yollar (WebSocket, port 81):

```json
{"y":"t","t":123456,"s":"DENGE","arm":1,"a":-2.30,"e":1.20,"r":0.4,"h":0.10,"v":0.012,"w":0.001,"vr":0.000,"ul":12,"ur":11,"d":85,"ob":0,"hi":0.10,"kb":0.02,"lt":900,"rssi":-55}
```

| Alan | Anlamı |
|---|---|
| `s` | Durum: `KAPALI`, `BEKLIYOR`, `DENGE`, `DUSTU`, `TEST` |
| `e` | Dik duruştan sapma (derece); uygulamadaki eğim budur |
| `v`, `d`, `rssi` | Hız (m/s), engele uzaklık (cm, okunmuyorsa -1), WiFi gücü |
| `bat_v`, `bat_pct`, `chg` | Pil gerilimi, pil yüzdesi, şarj oluyor mu (robotta ölçüm devresi takılınca gelir) |
| `ir`, `ya`, `yo` | İstasyona yanaşma: görülen IR (1 sol, 2 sağ, 3 ikisi), adım, yön (robotta yanaşma kodu varsa gelir) |

`lib/robot/wifi_link.dart` içindeki `RobotFrames.convert`, uygulamanın kullanacağı alanları seçer. Oraya eklenen alan Bağlantı ekranındaki "Diğer alanlar" kartında kendiliğinden görünür.

## Kurallar (şartnameden)

- Telefondan robota hareket komutu gönderilmez.
- Kayıtlı sonuçları düzenleyen bir özellik eklenmez.
- Eşikler yalnız `lib/config.dart` içinde durur ve final değerlendirmesi başladıktan sonra değişmez.

## Bilinen eksikler

- Robot henüz pil ve şarj bilgisi göndermiyor. Bu yüzden Şarj ve Bütünleşik görevler şimdilik "kaldı" çıkar.
- iOS projesi duruyor ama hiç derlenmedi.
- Robotun, eldivenin ve şarj istasyonunun kodları bu depoda değil.

## Yeni sürüm yayınlamak

`pubspec.yaml` içindeki sürümü artırın, sonra:

```bash
flutter build apk --release --target-platform android-arm64                                  # WiFi
flutter build apk --release --target-platform android-arm64 --dart-define=BLE=1 -P planb=1   # BLE
```

İkisi de `build/app/outputs/flutter-apk/app-release.apk` dosyasına yazar; ikinciyi derlemeden önce ilkini kopyalayın. APK'ları GitHub'da **Releases → Draft a new release** ile ekleyin.

APK, derlendiği bilgisayarın debug anahtarıyla imzalanır. Telefonda başka bilgisayarda derlenmiş bir sürüm varsa Android yenisini üstüne kurmaz. Önce eskisini kaldırmak gerekir, bu da telefondaki test kayıtlarını siler.
