# Implementation Plan: ÇDTP Grup 79 Mobil İzleme Uygulaması

Kaynak: `SPEC.md` (onaylandı). Görev listesi: `tasks/todo.md`.

## Overview

Flutter (Android öncelikli, iOS uyumlu kod) ile robotun telemetrisini BLE'den alan,
robotu kamerada ArUco işaretleriyle takip eden, seçilen görevi otomatik geçti/kaldı
değerlendiren ve değiştirilemez kayıt üreten uygulama. 7 modül, 21 task, 8 faz
(Faz 6b = koyu tema, `SPEC-ui-design.md`, robot beklenirken yapılır).
Robot hazır olana kadar her şey simülasyon modu + elle itilen işaretli kutu ile test edilir.

## Architecture Decisions

- **Mantık saf Dart, ekran ince.** Telemetri ayrıştırma, kopma tespiti, hareket sınıflandırma,
  görev değerlendirme, hash zinciri → widget'sız sınıflar, `flutter test` ile test edilir.
  Puanı belirleyen her şey test edilebilir olsun.
- **Tek arayüz, iki uygulama:** `RobotLink` → `BleLink` (gerçek) ve `SimLink` (sahte). Robotsuz geliştirmenin tek yolu bu.
- **En riskli şey önce:** ArUco (opencv_dart, FFI) Faz 1'de tek başına denenir. Çalışmazsa
  plan değişir, 10 task sonra değil.
- **Kamera iç parametreleri yaklaşık:** Şartname toleransı (0,8–1,2 m ≈ ±%20) geniş;
  ChArUco kalibrasyonu yok, telefonun görüş açısından türetilen odak uzaklığı kullanılır.
  Ölçüm hatası > %10 çıkarsa kalibrasyon eklenir.
- **State yönetimi:** Flutter'ın `ValueNotifier`/`ChangeNotifier`'ı. Ek paket yok.
- **Rapor:** HTML (bağımlılık yok). PDF istenirse sonra.
- **Görsel tasarım (Faz 6b):** Renk/ölçü tek dosyada (`lib/ui/theme.dart`), ortak bileşenler
  `lib/ui/widgets.dart`'ta; ekran dosyalarında sabit renk yok. Dikey dilim: her task bir ya da iki
  ekranı bitmiş halde teslim eder, bileşen ilk kullanıldığı task'ta yazılır. Yeni paket yok;
  kamera üstünde bulanıklık yok (fps). Mantık dosyalarına dokunulmaz.

## Effort Rehberi (her task'ın başında ayarla)

| Effort | Ne zaman | Task'lar |
|---|---|---|
| **max** | Bilinmeyen/cihaza bağlı risk **ve** doğrudan puan | T2, T5, T6, T11 |
| **high** | Puanı belirleyen mantık, testle kilitlenebilir; jürinin baktığı ekranın performansı | T3, T7, T9, T12, T14, T19 |
| **medium** | İskelet, ekran, bağlama işi | T1, T4, T8, T10, T13, T15, T16, T17, T18, T20, T21 |

**Kural (build sırasında):** Her task bittiğinde, raporun sonunda **sıradaki task'ın
effort seviyesi** açıkça yazılır: `Sıradaki: T<n> — <başlık> → effort: <seviye>`.

## Faz Özeti

| Faz | Task'lar | Çıktı |
|---|---|---|
| 1. Temel + risk denemesi | T1, T2 | Telefonda açılan iskelet; ArUco canlı tespit |
| 2. Robot bağlantısı | T3, T4, T5 | Sim + gerçek BLE ile canlı eğim/şarj, kopma uyarısı (Ö4-1) |
| 3. Görüntü | T6 | Zemin üzerinde metre cinsinden konum |
| 4. Hareket | T7, T8 | Canlı "İleri gidiyor / Sola dönüyor" (Ö4-2) |
| 5. Görev değerlendirme | T9, T10 | Otomatik geçti/kaldı (Ö4-3) |
| 6. Kayıt | T11, T12, T13 | Video + log + hash zinciri + Doğrula (Ö4-4) |
| 6b. Görsel tasarım (robotu beklerken) | T16–T21 | Koyu tema, 6 ekran önizlemedeki gibi, yeni ikon |
| 7. Entegrasyon (robot hazır olunca) | T14, T15 | Gerçek robotla prova, eşikler kilitli |

Paralel yürüyebilir: Faz 2 (T3–T5) ve Faz 3 (T6) birbirinden bağımsız.
Sıralı olmalı: T7 → T9 → T10 → T11/T12.
Faz 6b: T16 → T17 → T18 → T19 (kamera ekranları erken: en riskli kısım fps). T20 T17'den, T21 T16'dan
sonra her an yapılabilir; liste sırası T16…T21. Checkpoint 4, Faz 6b bitince yeni tasarımla birlikte yapılır.

## Risks and Mitigations

| Risk | Etki | Önlem |
|---|---|---|
| ~~`opencv_dart` ArUco cihazda çalışmaz / yavaş (< 10 fps)~~ | ✅ Kapandı (T2) | Redmi Note 10S'ta release modda 720×480 @ 30 fps, ID 0–3 doğru. B planına gerek yok |
| Kamera aynı anda önizleme + kare analizi + video kaydı yapamaz | Orta (Ö4-4) | Şartname "video **veya** zaman damgalı kayıt" diyor → 2 fps JPEG + log yedeği (T11) |
| MIUI BLE izinleri / arka plan kısıtları | Orta (Ö4-1) | ✅ İzinler Redmi Note 10S'ta doğrulandı (T5); test sırasında ekran açık (wakelock, T10) |
| Robot susar ama BLE bağlantısı açık kalır | Orta (Ö4-1) | ✅ T5: 5 s sessizlikte bağlantı yenilenir, cihazda doğrulandı |
| Robot geç hazır olur | Orta | SimLink + işaretli kutu ile tüm akış robotsuz tamamlanır; T14 sona bırakıldı |
| Arayüz sözleşmesi EHM ile kayar | Orta | Uygulama yalnız 5 alana dayanır (`t, seq, pitch, bat_pct, chg`); eksik alan çökertmez |
| Salon ışığında işaret kaçar | Orta | Mat baskı, 0,5 s son konum tutma, T15'te sahada prova |
| Yeni kamera katmanları analiz hızını düşürür | Orta (S3, Ö4-4) | Bulanıklık yok, yalnız yarı saydam perde; kamera ekranları erken (T18–T19), kabul: kayıtta ≥ 18 fps |
| Yeniden düzen eski widget testlerini kırar | Düşük | Değer/birim ayrı aranır, metin anlamı aynı kalır; her ekran task'ı kendi testini günceller |
| Türkçe büyük harf (`toUpperCase` → EĞIM) | Düşük | Büyük harfli etiketler kaynakta literal; `grep toUpperCase lib` boş |

## Open Questions (SPEC.md'den taşındı)

1. Arayüz sözleşmesi EHM ile donduruldu mu? (T5 ve T14'ten önce gerekli)
2. Robotun BLE'si ESP32'den mi? (T14)
3. ArUco işaretlerini kim basıyor? (T6 için ID0 ve ID1 yeterli, evde basılabilir)
4. iOS için Mac erişimi var mı?
