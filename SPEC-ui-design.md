# Spec: Görsel Tasarım — Koyu Tema (modül `ui-design`)

> Durum: ONAYLANDI (2026-11-25) — vurgu camgöbeği `#2BD4E6`, yalnız koyu tema, robot + ilaç artısı ikonu.
> Görsel önizleme (tuval, 6 ekran + tasarım dili): https://claude.ai/artifact/FGQiPsrB5UtaddA3oPoUmr (özel)
> Kaynaklar: SPEC.md (S1–S7), mevcut ekranlar (T1–T13), Redmi Note 10S'taki bugünkü görünüm.

## Objective

Uygulama bugün varsayılan Material açık temasıyla açılıyor: düz liste satırları, hiyerarşi yok,
"çok sade" (kullanıcı, 2026-11-25). Hedef: jüriye ve takıma **ölçüm cihazı** hissi veren,
profesyonel, koyu temalı bir arayüz.

- **Kim bakıyor:** Tripoddaki telefona ~1 m'den bakan ekip üyesi ve jüri; proje pazarı salonu (aydınlık).
- **Ne değişir:** Yalnız sunum (renk, yazı, düzen, bileşen, ikon). Davranış, veri, kayıt formatı ve
  metinlerin anlamı **değişmez**; bugün ekranda görünen her bilgi yeni düzende de görünür.
- **Başarı:** Aşağıdaki UI1–UI10 kriterleri + önizlemeyle yan yana konan telefon ekran görüntülerine insan onayı.

### İlkeler
1. **Kamera ve karar önde.** Test ekranında en büyük alan kamera; Sonuç'ta en büyük öğe karar.
2. **Durum hep görünür.** Kalibrasyon, Test ve Geçmiş üst çubuğunda bağlantı hapı; Bağlantı ekranında büyük durum kartı.
3. **Renk anlam taşır ama tek başına taşımaz.** Her durumda metin ve/veya ikon da var (renk körlüğü, güneş).
4. **Tek vurgu rengi, az kullanılır:** birincil düğme, seçim, gezinme göstergesi. Ekranda tek birincil düğme.
5. **Gölge yok.** Katman = yüzey tonu + 1 px çizgi.
6. **Sayılar eşit genişlikli** (tabular): kronometre ve canlı değerler titremez.

## Token'lar (`lib/ui/theme.dart`)

Kontrastlar WCAG formülüyle ölçüldü (Yüzey 1 `#12161D` üstünde; aksi yazıyorsa belirtilen zeminde).

### Nötrler
| Ad | Hex | Kullanım | Kontrast |
|---|---|---|---|
| `bg` | `#0B0E13` | Sayfa, üst çubuk | — |
| `surface1` | `#12161D` | Kart, alt gezinme, test paneli | — |
| `surface2` | `#181D26` | Metrik kutusu iç alanı, çip, liste satırı | — |
| `surface3` | `#212835` | İkincil (tonal) düğme, basılı | — |
| `line` | `#2A3240` | Kart kenarı, ayırıcı (süs) | — |
| `lineControl` | `#606C80` | Çerçeveli düğme / seçilmemiş çip kenarı | 3,4:1 |
| `text1` | `#E7EBF0` | Başlık, değer | 15,1:1 (surface3'te 12,4) |
| `text2` | `#9BA5B4` | Açıklama, alt yazı | 7,3:1 (surface3'te 5,9) |
| `text3` | `#8893A3` | Birim, ipucu, bölüm etiketi | 5,8:1 (surface3'te 4,75) |
| `cameraBg` | `#000000` | Kamera alanının boş kenarları | — |
| `scrim` | `#0B0E13` %72 | Kamera üstü çip ve bant | metin ≥ 7:1 |

### Anlam renkleri (renk / kap / kenar)
| Ad | Renk | Kap | Kenar | Nerede | Kontrast |
|---|---|---|---|---|---|
| `ok` | `#3DD68C` | `#0F2A1F` | `#1E5A3F` | GEÇTİ, Canlı, işaret görünüyor | 9,7:1 (kabında 8,2) |
| `bad` | `#FF6B6B` | `#2E1215` | `#6B2228` | KALDI, Koptu, KAYIT noktası, Testi Bitir | 6,5:1 (kabında 6,2) |
| `warn` | `#FFB547` | `#2E2310` | `#6A4D17` | SİMÜLASYON, son konum, sonuç yok | 10,3:1 (kabında 8,8) |
| `accent` | `#2BD4E6` | `#0B272D` | `accent` %45 | Birincil düğme, seçim, gösterge | 10,1:1 |
| `ink` | `#04181C` | — | — | Vurgu dolgulu düğme ve seçili çip yazısı | vurguda 10,1:1 |
| `inkDanger` | `#1A0606` | — | — | Testi Bitir yazısı | 7,1:1 |

### Kamera işaret renkleri (vurgudan bağımsız, sabit)
| İşaret | Renk |
|---|---|
| ID0 Zemin | `#E7EBF0` |
| ID1 Robot | `#2BD4E6` |
| ID2 Kutu | `#F472B6` |
| ID3 İstasyon | `#A78BFA` |

Çizim: önce 8 px siyah %55 hale, üstüne 3,5 px işaret rengi; etiket çipi işaret renginde, yazı `bg`.
Ölçüm: renkler orta griye karşı 1,5–3,3:1 kalıyor → hale **zorunlu**. Kırmızı/yeşil işarete verilmez.

### Yazı (Roboto — Android'in kendi fontu; paketlenmez)
| Rol | Boyut / kalınlık | Not |
|---|---|---|
| Kronometre | 56 / 600 | tabular, −0,5 harf aralığı |
| Karar (GEÇTİ/KALDI) | 40 / 800 | +2 harf aralığı, `ok`/`bad` rengi |
| Metrik değeri | 28 / 600 | tabular; birim ayrı, 15 `text3` |
| Hareket etiketi | 24 / 600 | kamera bandında |
| Üst çubuk başlığı | 20 / 600 | |
| Gövde | 15 / 400 | |
| Etiket / düğme | 13–16 / 500–600 | |
| Bölüm etiketi | 12 / 600 | +1,4 harf aralığı, `text3`, **kaynakta büyük harf yazılır** |
| Hash, ham satır | 12 mono | platform `monospace` |

- Tüm canlı sayılar `FontFeature.tabularFigures()` ile.
- **`toUpperCase()` Türkçe metinde kullanılmaz** (`'Eğim'.toUpperCase()` → `EĞIM`). Büyük harfli etiketler literal yazılır.
- Ondalık ayırıcı **nokta kalır**: gerekçe metinleri ve kayıtlar (`result.json`, `log.jsonl`) noktalı; ekran onlarla tutarlı.

### Ölçüler
- Boşluk: 4 · 8 · 12 · 16 · 24 · 32. Ekran kenarı 16.
- Köşe: kutu/çip 10–12 · düğme 14 · kart 16 · alt panel üst köşeleri 20 · hap tam yuvarlak.
- Üst çubuk 64 · alt gezinme 80 (gösterge 64×32) · birincil düğme 52 · diğer düğmeler 44–48 · dokunma hedefi ≥ 48 dp.
- İkon: Material Icons, `_rounded` seti (aşağıdaki tablo). Ek ikon paketi yok.

| Yer | İkon |
|---|---|
| Bağlantı sekmesi / canlı | `bluetooth_connected_rounded` (koptu: `bluetooth_disabled_rounded`) |
| Kalibrasyon sekmesi | `center_focus_strong_rounded` |
| Test sekmesi | `play_circle_rounded` |
| Geçmiş sekmesi | `history_rounded` |
| Statik Denge / Yönlendirme / Şarj / Bütünleşik | `balance_rounded` / `navigation_rounded` / `bolt_rounded` / `layers_rounded` |
| Hareket: ileri / geri / sola / sağa / denge | `arrow_upward_rounded` / `arrow_downward_rounded` / `rotate_left_rounded` / `rotate_right_rounded` / `balance_rounded` |
| Doğrula · Rapor · Tekrar dene · Tanılama | `verified_user_rounded` · `open_in_browser_rounded` · `refresh_rounded` · `terminal_rounded` |
| Geçti · Kaldı · Uyarı | `check_circle_rounded` · `cancel_rounded` · `warning_amber_rounded` |

## Bileşenler (`lib/ui/widgets.dart`)

Yalnız en az iki ekranda kullanılanlar; her biri saf `StatelessWidget` (LinkPill hariç).

| Bileşen | Ne gösterir | Kullanan |
|---|---|---|
| `StatusPill(tone, text)` | Nokta + metin, `tone` = ok/bad/warn/neutral; kap + kenar rengi | LinkPill, Geçmiş satırı, SİM rozeti |
| `LinkPill` | `robot` bağlantısını 500 ms'de bir okur: paket hiç yok → "Aranıyor…" (nötr); > 2 s → "Koptu · 5.3 s" (bad); canlı → "Canlı · 5.0 Hz" (ok); `robot == null` → gizli | Kalibrasyon, Test, Geçmiş üst çubuğu |
| `MetricTile(icon, label, value, unit, footer?)` | Etiket, büyük tabular değer, ayrı birim, isteğe bağlı alt satır (çubuk/metin) | Bağlantı, Sonuç |
| `SectionLabel(text)` | 12/600 harf aralıklı `text3` başlık | hepsi |
| `VerdictBanner(passed, reason)` | Kap renginde kart, ikon, GEÇTİ/KALDI, gerekçe | Sonuç (ileride Geçmiş özetinde) |
| `HudChip(child)` | Kamera üstü %72 koyu perde, köşe 8 | Kalibrasyon, Test |
| `MarkerBadge(id)` | İşaret renginde çerçeveli kare + numara | Kalibrasyon |
| `taskIcon(TaskKind)` | Görev → ikon eşlemesi | Test, Sonuç, Geçmiş |

Statik eşik yazıları ("kopma eşiği 2 s", "±15°", "şart ≥ 1 Hz") `Config`'ten okunur, kodda sayı yazılmaz.

## Ekranlar

Her ekran önizlemedeki aynı adlı çizime karşılık gelir; ölçüler orada.

1. **Bağlantı** — Üst çubuk: başlık + Tekrar dene. Büyük **durum kartı**: ikon kutusu, durum etiketi
   (CANLI / BAĞLANTI KOPTU / ARANIYOR), `link.status` satırı, sağda büyük Hz. Koptuğunda kenar ve ikon
   `bad`, altında "Tekrar dene" (tonal) ve "Elle seçilen cihazı unut" (metin düğmesi). **2×2 metrik
   kutuları:** Eğim (±15° çubuğunda konum), Şarj (% + doluluk çubuğu + "Şarj oluyor"), Son paket
   (+ kopma eşiği), Alınan / kayıp (+ 2 s üstü kesinti sayısı/en uzunu). **Diğer alanlar** mono çipler.
   **Yakındaki cihazlar** (yalnız robot bulunamazken) kart satırları: UART'lı cihaz vurgulu robot ikonu,
   ad, mono adres · dBm. **Tanılama** açılır kart: ham satır mono kutuda, olay günlüğü saat (mono) + mesaj.
   SİM modunda durum kartında "SİMÜLASYON" rozeti ve "Kopma taklidi" tonal düğmesi.
2. **Kalibrasyon** — Kamera alanı (siyah kenarlı, önizleme tam görünür; kırpılmaz). Üstte HudChip'ler:
   "30 fps · 720×480", "3/4". Alt panel: SAHNE KONTROLÜ kartı (4 satır: MarkerBadge, ad, ayrıntı
   tabular, durum ikonu: görünüyor ✓ `ok` / görünmüyor kesikli halka `text3` / tespit bozuk ⚠ `warn` /
   hatırlanıyor "(son konum)" `warn`), BAŞLANGIÇTAN kartı (büyük "1.00 m · 90°" + tonal düğme).
3. **Test — görev seçimi** — Kamera alanı; altta HudChip bandı: hareket ikonu (vurgu) + hareket etiketi
   24/600 + "Eğim · Şarj" satırı; ID0/ID1 yoksa bant bunu yazar. Alt panel (`surface1`, üst köşe 20):
   GÖREV başlığı, 2×2 görev kartı (seçili: vurgu kabı + vurgu kenarı), Yönlendirme seçiliyse 4 yön çipi
   (seçili: vurgu dolgu), tam genişlik **Testi Başlat** (52). Kayıt hazırlanırken panel: çark + metin.
4. **Test — kayıt sürüyor** — Kamera neredeyse tam genişlik. HudChip'ler: yanıp sönen kırmızı nokta +
   "KAYIT", "video · 20 fps" (yedekte "JPEG yedeği"). Alt bant hareket etiketi. Panel: 56'lık kronometre,
   altında görev · komut, sağda **Testi Bitir** (`bad` dolgu, `inkDanger` yazı). Yanıp sönme kamera
   karesinin saatinden türetilir (ek zamanlayıcı yok).
5. **Sonuç** — `VerdictBanner` (ikon, 40'lık karar, gerekçe), özet kartı (Görev, Başlangıç, Test süresi;
   ikonlu satırlar), ÖLÇÜMLER 2 sütun `MetricTile`, KAYIT kartı (klasör adı mono, dosya çipleri, "SHA-256 ile
   mühürlendi"), **Doğrula (tüm kayıtlar)** birincil + **Raporu tarayıcıda aç** çerçeveli. Doğrula
   penceresi: `surface2`, TEMİZ ✓ `ok` / N sorun `bad`, sorunlar mono liste. Kayıt yoksa KAYIT kartı "yok" der.
6. **Geçmiş** — Üst çubuk: başlık + LinkPill + **Tüm kayıtları doğrula** ikon düğmesi (aynı `verifyLedger`).
   Özet satırı: N test · N geçti · N kaldı. Gün başlıkları (BUGÜN / DÜN / tarih). Satır: görev ikonu
   (karar renginde kap), görev · komut, saat · süre (tabular), karar hapı, ok. Sonuç yok satırı: `warn` ikon,
   klasör adı mono, "SONUÇ YOK" hapı, dokunulmaz. Boş liste: büyük `history` ikonu + "Henüz kayıtlı test yok".

Ortak: Alt gezinme `surface1` + üst çizgi, seçili sekme vurgu kabında gösterge. Kamera açılamazsa
kamera alanında `videocam_off` + mesaj (`text2`). SnackBar `surface3`. SİM modunda üst çubuklarda
başlığın yanında `warn` "SİM" rozeti (jüri simülasyonu gerçek sanmasın).

## Android kabuğu
- **Uygulama ikonu:** adaptive ikon (API 26+): vektör ön plan (önden iki tekerlekli robot, gövdede
  ilaç taşıma artısı; gövde vurgu, tekerlek ve artı `text1`), arka plan `#0B0E13`, tek renk katman
  (Android 13 temalı ikon). `mipmap-anydpi-v26/ic_launcher.xml` + `drawable/ic_launcher_*.xml`.
  _ponytail: API 24–25 (Android 7) eski PNG ikonla kalır; o sürümde telefon çıkarsa PNG üretilir._
- **Açılış:** `LaunchTheme`/`NormalTheme` her iki modda koyu, pencere arka planı `#0B0E13` (beyaz flaş yok);
  `values-v31` için `windowSplashScreenBackground` aynı renk.
- **Sistem çubukları:** koyu zemin, açık ikonlar (`AppBarTheme.systemOverlayStyle`).

## Kapsam dışı (YAGNI)
- Açık tema ve tema değiştirici.
- Font paketleme, ikon paketi, animasyon paketi. Yalnız 150–200 ms renk geçişi ve KAYIT noktasının yanıp sönmesi.
- `report.html` şablonu: mühürlü format, yazdırılabilir açık tasarım kalır.
- Yeni veri/özellik: canlı mesafe, eşik ipucu hesapları vb. (Yeni olan yalnız mevcut verinin sunumu:
  Geçmiş özet sayıları, gün başlıkları, Geçmiş'te "tümünü doğrula" düğmesi.)

## Tech Stack
Flutter 3.50.1 / Dart 3.14, `material_ui` (Material 3, `ThemeData` + `ColorScheme.dark` + bileşen temaları).
**Yeni paket yok.** Roboto ve Material Icons platformda/SDK'da hazır.

`ColorScheme` eşlemesi: `primary`=accent, `onPrimary`=ink, `primaryContainer`=accent kabı,
`surface`=bg, `surfaceContainerLow`/`surfaceContainer`=surface1, `surfaceContainerHigh`=surface2,
`surfaceContainerHighest`=surface3, `onSurface`=text1, `onSurfaceVariant`=text2, `outline`=lineControl,
`outlineVariant`=line, `error`=bad, `errorContainer`=bad kabı.

## Commands
```
flutter analyze
flutter test                                   # contrast + widget testleri dahil
flutter run --dart-define=SIM=1                # robotsuz tüm ekranlar
flutter build apk --release --target-platform android-arm64
adb exec-out screencap -p > docs/screenshots/<ekran>.png
grep -rn "Colors\.\|Color(0x" lib/screens       # boş olmalı (UI2)
grep -rn "toUpperCase" lib                      # boş olmalı
```

## Project Structure
```
lib/ui/theme.dart        → AppColors, AppText (tabular stiller), appTheme()
lib/ui/widgets.dart      → StatusPill, LinkPill, MetricTile, SectionLabel, VerdictBanner, HudChip, MarkerBadge, taskIcon
lib/screens/*.dart       → yalnız build metotları değişir; mantık aynı
lib/main.dart            → theme: appTheme()
android/app/src/main/res → ikon, açılış, values-v31
test/ui/                 → contrast_test.dart, widgets_test.dart
docs/screenshots/        → 6 ekranın telefondan görüntüsü (Sonuç Raporu)
```
Dokunulmayan: `robot/`, `vision/`, `motion/`, `tasks/`, `recording/` (report.html dahil).

## Code Style
```dart
// lib/ui/theme.dart — renkler tek yerde
abstract final class AppColors {
  static const bg = Color(0xFF0B0E13);
  static const surface1 = Color(0xFF12161D);
  static const ok = Color(0xFF3DD68C);
  // …
}

// ekranda: renk ve ölçü yazılmaz, bileşen ve token kullanılır
MetricTile(
  icon: Icons.speed_rounded,
  label: 'Eğim',
  value: p == null ? '–' : p.pitch.toStringAsFixed(1),
  unit: '°',
  footer: _TiltBar(p?.pitch, limit: Config.balanceMaxPitchDeg), // tek ekranda: dosyaya özel
)
```
Kod tanımlayıcıları İngilizce, arayüz metinleri Türkçe (SPEC.md ile aynı).

## Testing Strategy
- **`test/ui/contrast_test.dart`** (saf Dart, `Color.computeLuminance`): her metin rengi × her yüzey
  ≥ 4,5:1; `lineControl` ≥ 3:1; vurgu/ok/bad dolgulu düğme yazısı ≥ 4,5:1. Biri renk değiştirip okunmaz
  hale getirirse test kırılır.
- **`test/ui/widgets_test.dart`:** `StatusPill`/`LinkPill` her durumda metin gösteriyor (renk tek işaret
  değil); `VerdictBanner` geçti/kaldı metni ve ikonu; `MetricTile` değer + birim.
- **Taşma:** Bağlantı, Sonuç ve Geçmiş satırı `textScaler: 1.3` ile pump edilir; taşma hatası yok.
- **Mevcut testler:** 103 test yeşil kalır. Değer ve birim ayrı yazıldığı için `connection_screen_test`
  aramaları (`'-1.8°'` → `'-1.8'` + `'°'`) güncellenir; anlam aynı.
- **Cihazda (elle):** SIM=1 ile 6 ekranın görüntüsü önizlemeyle yan yana; kayıt sırasında analiz fps'i;
  açılışta beyaz flaş yok; ana ekranda yeni ikon.

## Boundaries
- **Always:** Renk/ölçü yalnız `lib/ui/theme.dart`'tan; durum = renk + metin/ikon; Türkçe metinler korunur;
  `flutter analyze` + `flutter test` geçmeden commit yok.
- **Ask first:** Yeni paket (font, ikon, animasyon); ekrandaki bir bilgiyi kaldırmak ya da metnin anlamını
  değiştirmek; `report.html` şablonuna dokunmak; açık tema eklemek.
- **Never:** Kamera önizlemesinin üstünde bulanıklık (`BackdropFilter`) ya da gölge; Türkçe metinde
  `toUpperCase()`; mantık dosyalarında (robot/vision/motion/tasks/recording) değişiklik; sonucu
  düzenleme yolu (SPEC.md S6 sınırı sürer).

## Success Criteria
| # | Kriter | Doğrulama |
|---|---|---|
| UI1 | 6 ekran önizlemedeki düzende (bileşenler, sıra, hiyerarşi) | Telefon ekran görüntüleri + önizleme yan yana, **insan onayı** |
| UI2 | Ekran dosyalarında sabit renk yok | `grep -rn "Colors\.\|Color(0x" lib/screens` boş |
| UI3 | Metin ≥ 4,5:1, kontrol kenarı ≥ 3:1 | `test/ui/contrast_test.dart` |
| UI4 | Hiçbir durum yalnız renkle anlatılmıyor | `test/ui/widgets_test.dart` |
| UI5 | 1,3× yazı boyutunda taşma yok (Bağlantı, Sonuç, Geçmiş) | widget testi |
| UI6 | Açılışta beyaz flaş yok | Redmi Note 10S'ta elle |
| UI7 | Kayıt sırasında analiz ortalaması ≥ 18 fps (T11: 19,9) | 60 s test, `log.jsonl` fps alanı |
| UI8 | Yeni ikon ana ekranda; Android 13 temalı ikon çalışıyor | telefonda elle |
| UI9 | SİM modunda her üst çubukta "SİM" rozeti | SIM=1 ile elle + widget testi |
| UI10 | `flutter analyze` temiz, tüm testler yeşil | komutlar |

## Open Questions
1. ~~Vurgu rengi~~ → Camgöbeği `#2BD4E6` (2026-11-25).
2. ~~Yalnız koyu tema mı?~~ → Evet; açık tema istenirse sonra.
3. ~~Uygulama ikonu~~ → Önden iki tekerlekli robot + gövdede ilaç artısı.
