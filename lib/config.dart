/// Saha eşikleri ve arayüz sözleşmesi — kaynak: SPEC.md.
///
/// Hepsi burada, kodun içinde sayı yok. Sahada ayarlanır, final
/// değerlendirmesi başladıktan sonra DEĞİŞTİRİLMEZ (şartname §4.1).
abstract final class Config {
  // --- Robot ↔ telefon (WiFi, WebSocket; ekibin denge_robot kodu) ---
  static const robotSsid = 'DengeRobotu';
  // Robotun kendi ağındaki adresi; robot ev ağına bağlıysa mDNS adı.
  static const robotHosts = ['192.168.4.1', 'denge.local'];
  static const robotPort = 81;
  static const wifiConnectTimeout = Duration(seconds: 3);
  // Robot 25 Hz yollar; uygulamaya ≤ 10 Hz yeter (GRno hedefi 5 Hz).
  static const telemetryMinInterval = Duration(milliseconds: 100);

  // --- Robot ↔ telefon (BLE, Nordic UART tarzı; GRno §3.1.3) — yalnız BLE=1 ile derlenince ---
  static const robotName = 'CDTP89-ROBOT';
  // Adında bu geçen cihaza kendiliğinden bağlanılır.
  static const robotNameKey = 'CDTP89';
  static const serviceUuid = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';
  static const commandUuid = '6e400002-b5a3-f393-e0a9-e50e24dcca9e'; // write
  static const telemetryUuid = '6e400003-b5a3-f393-e0a9-e50e24dcca9e'; // notify
  static const staleAfter = Duration(seconds: 2); // şartname: kopma ≤ 2 s
  // Bağlı ama bu kadar veri yoksa bağlantı yenilenir (5 Hz'de 25 paket).
  static const reconnectAfterSilence = Duration(seconds: 5);
  static const minTelemetryHz = 1.0; // şartname: 1 Hz

  // --- ArUco (DICT_4X4_50) ---
  static const markerFloor = 0,
      markerRobot = 1,
      markerBox = 2,
      markerStation = 3;
  static const markerSizeM = {
    markerFloor: 0.15,
    markerRobot: 0.09,
    markerBox: 0.045,
    markerStation: 0.09,
  };
  static const markerHold = Duration(milliseconds: 500); // kaybolunca son konum

  // --- Zemin konumu (T6) ---
  // Telefonun yatay görüş açısı (Redmi Note 10S ana kamera ≈ 67°) → odak uzaklığı.
  // ±%10 hata, 1 m ölçümde ≤ %3 hata yapar (pose_test). Kalibrasyon ekranındaki
  // "kamera yüksekliği" tripodun gerçek yüksekliğinden çok farklıysa düzeltilir.
  static const cameraHfovDeg = 67.0;
  // Üstel ortalama zaman sabitleri: ID0 köşeleri (kamera sabit) ve işaret pozları.
  static const floorSmoothing = Duration(milliseconds: 500);
  static const poseSmoothing = Duration(milliseconds: 100);
  // ID0 görüntüde bundan çok kayarsa tripod oynadı: eskiyle karıştırmadan yenile.
  static const floorJumpPx = 20.0;
  // İşaretin köşeleri kareye bundan kötü uyuyorsa (piksel, RMS) tespit bozuk.
  static const maxReprojectionPx = 2.0;

  // --- Hareket sınıflandırma ---
  static const movingSpeedMps = 0.03; // altı = durgun
  static const turningRateDps = 15.0; // üstü = dönüyor
  static const staticTurnRateDps = 10.0;
  static const staticPitchDeg = 5.0;
  static const recoveryPitchDeg = 8.0; // üstü = toparlanma
  // Eğim bundan hızlı değişirse (°/s) de toparlanma.
  static const recoveryPitchRateDps = 25.0;
  // Hız ve dönüş hızı bu kadarlık konum geçmişinden hesaplanır.
  static const motionWindow = Duration(milliseconds: 500);

  // --- Görev değerlendirme ---
  static const balanceDuration = Duration(seconds: 30);
  static const balanceMaxDriftM = 0.10;
  static const balanceMaxPitchDeg = 15.0;
  static const distanceMinM = 0.8, distanceMaxM = 1.2;
  static const turnToleranceDeg = 20.0;
  static const dockMaxDistanceM = 0.15;
  static const dockMaxGap = Duration(seconds: 5);
  static const integratedStartBalance = Duration(seconds: 5);
  // Bütünleşik görevde "hedefe hareket" sayılması için başlangıçtan en az uzaklaşma.
  static const integratedMinTravelM = 0.5;
  // Yönlendirme: robot hareket edip bu kadar durunca test kendiliğinden biter.
  static const guidanceStopHold = Duration(seconds: 3);

  // --- Kayıt (T11) ---
  // false: video yerine yalnız JPEG karesi (video kaydı analizi < 8 fps'e düşürürse).
  static const recordVideo = true;
  static const jpegInterval = Duration(milliseconds: 500); // JPEG yedeği: 2 fps
  // Kayıtta önizleme + analiz + video üç akışı birden açamayan telefonda CameraX
  // akış paylaşımına geçer: önizleme dokusu zaten dik gelir, eklenti yine de
  // sensör açısı kadar döndürür (Redmi Note 10S'ta doğrulandı, 2026-11-25).
  // Başka telefonda kayıtta önizleme 90° dönük görünürse false yapılır.
  static const recordingPreviewPreRotated = true;
  static const boxMaxDistanceFromRobotM = 0.15; // uzaklaşırsa "kutu düştü"
}
