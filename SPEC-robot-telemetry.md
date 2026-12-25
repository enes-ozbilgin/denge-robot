# Spec: Robot → Telefon Telemetrisi (modül `robot-telemetry`)

> Durum: **UYGULANMADI** (2026-12-23). Asıl robot kodu telemetriyi zaten WiFi/WebSocket ile yayınlıyor;
> BLE dosyası yerine uygulama WiFi'yi okuyor (SPEC.md "Arayüz Sözleşmesi"). Aşağısı BLE'ye dönülürse diye duruyor.
> Kaynaklar: SPEC.md "Robot ↔ Telefon Arayüz Sözleşmesi" (değişmez), ekibin haberleşme kodları
> (`sketch_dec17a`, 2026-12-17; bu depoda değil), `tool/fake_robot_esp32/`.

## Objective

Uygulama robotun eğimini, pil yüzdesini ve şarj durumunu robottan kablosuz bekliyor (Ö4-1); hiç veri
gelmezse her görevi "bağlantı koptu" diye kaldı sayıyor (GRno §3.2). Ekibin robot kodu bugün eldivenden
ESP-NOW ile komut **alıyor** ama hiçbir şey **yayınlamıyor**.

Hedef: robotun ESP32'sine eklenen **tek, ayrı bir dosya** (`telemetri_ble.h`). Ekibin kodunda hiçbir
satır silinmez ya da değişmez; yalnız şu 3 satır **eklenir**, onları da ekip ekler:

    #include "telemetri_ble.h"                            // en üste
    telemetriBaslat();                                     // setup() sonuna
    telemetriGonder(robotEgimi, pilYuzdesi, sarjOluyor);   // loop() içine, her turda

Üç değeri (robotun kendi eğimi °, pil %, şarj oluyor mu) ekibin kodu verir; nerede olduklarını onlar bilir.
Dikkat: `robot_haberlesme.ino`'daki `pitch` eldivenin (elin) eğimi, robotun değil.

## Kararlar

| Seçenek | Sonuç |
|---|---|
| Yalnız uygulamayı değiştirmek | **Olmaz.** Robot hiçbir şey yayınlamıyor; telefon yayınlanmayanı alamaz. Telefonlar ESP-NOW konuşamaz (Android uygulamalara ham Wi-Fi çerçevesi vermez); dinleyebilseler bile o paketlerde eldivenin el açısı var, robotun eğimi/pili/şarjı yok. Şartname de bu bilgiyi robottan kablosuz ister (Ö4-1). |
| Robotta Wi-Fi erişim noktası + UDP | Robot kodu yine gerekir; üstüne uygulamaya yeni bağlantı katmanı ve ESP-NOW'un kanal 1'iyle uğraş. Daha çok iş. |
| Robota ikinci ESP32 + eğim sensörü | Ekibin koduna hiç dokunmaz; ama ek parça, montaj ve pil/şarj bilgisi için robot devresine kablo. **B planı.** |
| **Ayrı dosya + 3 satır, BLE** | **Seçilen.** Uygulama tarafı bitti ve cihazda denendi (T5); robotta ek kütüphane yok (ESP32'nin kendi BLE'si). |

## Davranış

- Sözleşme SPEC.md'deki gibi: ad `CDTP89-ROBOT`, servis `6e400001-…`, notify `6e400003-…`.
- Reklamda yalnız ad: uygulama ada göre buluyor (`isOurRobot`); 128 bit UUID ile ad aynı 31 bayta sığmıyor.
- Satır: `{"t":<ms>,"seq":<n>,"pitch":<°>,"bat_pct":<%>,"chg":<0|1>}\n`, yalnız zorunlu 5 alan.
- 5 Hz. `seq` bağlı değilken de artar (telefon kayıp paketi sayar).
- Satır 20 baytlık parçalarla gider: telefon MTU'yu büyütmese de kesilmez (uygulama birleştiriyor, T5'te denendi).
- Telefon kopunca reklam 0,5 s sonra yeniden başlar.
- `telemetriGonder` hiç beklemez (`delay` yok, `millis` ile zamanlanır): denge döngüsü yavaşlamaz.

## Tech Stack

- ESP32-WROOM-32, Arduino ESP32 çekirdeği (ekibin sürümü, Açık Soru 3), dahili `BLEDevice` kütüphanesi. Ek kütüphane yok.
- Kart: "ESP32 Dev Module". Wi-Fi (ESP-NOW) + BLE birlikte varsayılan 1,2 MB uygulama alanını büyük
  ihtimalle aşar → **Partition Scheme: Huge APP (3MB No OTA/1MB SPIFFS)**; R2 derlemesinde ölçülür.

## Commands

    arduino-cli core install esp32:esp32@<ekibin sürümü>
    arduino-cli compile --fqbn esp32:esp32:esp32:PartitionScheme=huge_app tool/fake_robot_esp32
    arduino-cli compile --fqbn esp32:esp32:esp32:PartitionScheme=huge_app <scratchpad>/robot_kopya
    arduino-cli upload -p COM<n> --fqbn esp32:esp32:esp32:PartitionScheme=huge_app <klasör>   # robota: yalnız ekibin onayıyla

## Project Structure

    tool/fake_robot_esp32/
      telemetri_ble.h        → robota kopyalanan tek dosya
      fake_robot_esp32.ino   → aynı dosyayı sahte değerlerle kullanan deneme robotu
                               (içindeki BLE kodu çıkar, yerine bu dosya)
    Rapor/sketch_dec17a/     → ekibin kodu: yalnız okunur, denemeler kopyada

## Code Style

Arduino C++, Türkçe adlar (ekibin koduyla aynı dil), kullanım dosyanın başında. Değişkenler `static`
(dosya bir kez include edilir; çekirdek 2.x C++11 derliyor, `inline` değişken kullanılmaz).

    // Robot → telefon telemetrisi (ÇDTP Grup 89). Bu dosyayı robot kodunun klasörüne koyun, 3 satır ekleyin:
    //   #include "telemetri_ble.h"                            (en üste)
    //   telemetriBaslat();                                     (setup() sonuna)
    //   telemetriGonder(robotEgimi, pilYuzdesi, sarjOluyor);   (loop() içine, her turda; 5 Hz'i kendisi ayarlar)
    // Dikkat: koda WiFi.setSleep(false) eklemeyin; Wi-Fi ve BLE birlikteyken ESP32 hata verip yeniden başlayabilir.
    void telemetriBaslat();
    void telemetriGonder(float egimDerece, int pilYuzde, bool sarjOluyor);

## Testing Strategy

1. Derleme: deneme robotu (modül tek başına) ve `robot_haberlesme.ino`'nun **kopyası** + 3 satır
   (ESP-NOW ile birlikte; boyut).
2. Boş bir ESP32 varsa Çarşambadan önce: deneme robotu → telefon (5 Hz, parça birleştirme, kopunca geri
   bağlanma, `telemetriGonder` süresi seri ekranda).
3. Robotta (T14): bağlantı, eldiven komut yollarken 10 dk; eldivenin seri ekranında "ULASMADI" oranı.

Firmware için test çerçevesi yok (YAGNI); satır biçimini uygulamanın mevcut testleri (`test/robot/`) kapsıyor.

## Boundaries

- **Always:** Bizim kod yalnız `telemetri_ble.h`'de; teslimden önce derlenir; sözleşme SPEC.md'deki gibi.
- **Ask first:** 3 satırın eklenmesi (ekip ekler ya da onların onayıyla biz, kopyada); ekibin kodunda
  başka bir şey gerekirse (ör. `WiFi.setSleep(false)` varsa, partition ayarı) önce ekibe söylenir, karar
  onların; bu PC'ye arduino-cli kurmak; robota yükleme; ek alan (`bat_v`, `mode` …) ya da kütüphane.
- **Never:** Ekibin kodunda satır silmek, değiştirmek ya da biçimlendirmek; `eldiven_haberlesme.ino`'ya
  dokunmak; asıl dosyalarına yazmak; telefondan robota komut göndermek (şartname §5.1).

## Success Criteria

| # | Kriter | Doğrulama |
|---|---|---|
| R1 | Ekibin dosyaları bit bit aynı kalır | SHA-256 (aşağıda); asıl robot kodu gelince onun özeti de eklenir |
| R2 | Ekibin çekirdek sürümünde ESP-NOW ile birlikte derleniyor, seçilen bölüme sığıyor | `arduino-cli compile` (kopya + 3 satır) |
| R3 | Uygulama `CDTP89-ROBOT`'a kendiliğinden bağlanıyor; eğim, pil, şarj ≥ 1 Hz (hedef 5) | Bağlantı ekranı |
| R4 | `telemetriGonder` en kötü < 1 ms (denge döngüsü 5 ms) | deneme robotunda `micros()` |
| R5 | 10 dk, eldiven komut yollarken: 2 s'den uzun kopma yok, robot komutlara tepki veriyor | Bağlantı ekranı "kesinti 0"; eldiven seri ekranı |
| R6 | Telefon kopunca ≤ 5 s'de kendiliğinden yeniden bağlanıyor | uygulamayı kapat-aç |

R1 özetleri (2026-12-18, `sha256sum`):

    d489cfd4b75eb111c887d261f1b3c500a8eac5835c15dcf9c5c38b3ed848ba79  eldiven_haberlesme.ino
    cb9660c4f62f87076d5486c83425830243606a276d235cb2aad0bdb4430b507e  robot_haberlesme.ino

## Open Questions

1. Robotun **asıl** kodunda (denge + motor) BLE zaten var mı? Varsa bu modüle gerek yok; yalnız
   sözleşmeye uyuyor mu bakılır.
2. Asıl kodda robotun eğimi, pil (yüzde mi, yalnız gerilim mi?) ve "şarj oluyor" hangi değişkende?
   Şarj nasıl anlaşılıyor?
3. Ekibin ESP32 çekirdek sürümü (Arduino IDE → Kart Yöneticisi → esp32)?
4. Asıl kodda `WiFi.setSleep(false)` var mı; hangi Partition Scheme kullanılıyor?
5. 3 satırı kim ekler: arkadaşın (önerilen) mı, onun onayıyla biz mi?
6. Bu PC'ye arduino-cli + ESP32 çekirdeği kurulsun mu (derleme ve robota yükleme için, birkaç GB)?
7. Elinde boş bir ESP32 var mı (Çarşambadan önce deneme için)?
