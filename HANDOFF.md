# HANDOFF – Hareket Oyunları (Kinect v2 / webcam ile çocuk hareket oyunları)

Bu dosya, işi devralacak bir yapay zekâ ajanı ya da geliştirici içindir. Önce bunu, sonra
`docs/GAME_API.md`'yi oku.

## Ne bu?
TV karşısında ayakta oynanan, Kinect tarzı hareket oyunları koleksiyonu. Hedef kitle 4 ve 8
yaşındaki çocuklar, yetişkinler de oynayabilir (algılama boya göre ölçeklenir). Arayüz
Türkçe. Menüde el imleciyle gezilir (eli düğmenin üstünde tutunca seçer). Oyundan çıkış:
**iki eli başın üstünde birleştirip 2 sn tutmak**, soru sormadan menüye döner (klavyede Esc).

## Kurulum (Windows laptop)
1. **Godot 4.8** (standart sürüm, .NET değil): https://godotengine.org/download
2. **Kinect v2** kullanılacaksa: *Kinect for Windows SDK 2.0* (Microsoft) kurulmalı.
   Kinect v2 için USB 3.0 + Kinect Windows adaptörü gerekir.
3. **Webcam** kullanılacaksa: Python 3.12 ve `pip install mediapipe==0.10.21 opencv-python pygrabber`
   (paketlemede taşınabilir Python ile `CameraBridge/python/` altına konacak – bkz. Kalan işler).
4. .NET 8 SDK (sadece KinectBridge'i yeniden derlemek için).

## Klasör yapısı
```
game/                 Godot projesi (project.godot)
  core/               altyapı (tüm oyunlar kullanır)
    kinect/           kinect_input.gd (autoload "Kinect"): kaynaklar, birleştirme, simülatör
                      body_state.gd (oyuncunun gövdesi, filtreler, otomatik boy/taban ölçümü)
                      skeleton_rig.gd + virtual_child.gd (kamerasız test için sanal çocuk)
    gestures/         şerit, zıplama, eğilme, el imleci, çıkış hareketi algılayıcıları
    ui/               overlay (imleç, çıkış halkası, uyarılar, onay penceresi), HoverButton, tema
    motion_game.gd    tüm oyunların taban sınıfı (bölüm akışı, HUD, sonuç ekranı)
    game_manager.gd   oyun kayıt/geçiş (autoload "Games"), config.gd ayarlar (autoload "Config")
  scenes/             boot, ana menü, kalibrasyon ("Hareket Ayarı"), ayarlar (kamera seçimi)
  games/<id>/         her oyun kendi klasöründe; info.tres ile menüde otomatik görünür
  tests/              hareket isabet testleri (test_runner.tscn)
  assets/             Kenney CC0 modeller/sesler, OpenGameArt CC0 müzikler (assets/audio/CREDITS.md)
bridge/KinectBridge/  C# (.NET Framework 4.8) – Kinect v2 iskeletini UDP 127.0.0.1:7777'ye yollar
bridge/CameraBridge/  Python – MediaPipe Pose ile webcam iskeleti, aynı paket biçimi ("src":"camN")
tools/                lint.sh, shot.sh (ekran görüntüsü), kenney_get.sh, oga_get.py
docs/GAME_API.md      oyun yazma rehberi (kurallar, API, test yöntemi)
```

## Mimari özeti
- Köprü programları iskeleti JSON/UDP ile yollar (paket biçimi `bridge/KinectBridge/Program.cs` başında).
  Oyun açılınca seçilen köprüleri kendisi başlatır, kapanınca durdurur.
- `Kinect` autoload: kaynakları toplar, zemine hizalar, birden çok kamerayı birleştirir
  (Kinect varsa referans; diğerleri öteleme ile hizalanıp eklem eklem ağırlıklı ortalanır),
  aktif oyuncuyu seçer ve `Kinect.body` (BodyState) olarak verir.
- Algılayıcılar boy ve kaynak gürültüsüne göre eşik ayarlar; kalibrasyon adım/zıplama
  büyüklüğünü profile kaydeder (`user://settings.cfg`).
- Kamera önizlemesi: köprüler `port+1`'e (7778) ~10/sn küçük görüntü yollar ("HOPV" paketi, biçim
  `Program.cs` başında). Webcam: aynalı JPEG + çizilmiş iskelet; Kinect: 256x212 kodlu derinlik +
  oyuncu silueti (`core/ui/camera_view.gdshader` renklendirir). `CameraView` (core/ui) bunu gösterir:
  kalibrasyon ekranında büyük, ana menüde küçük kutu. Görüntü yoksa çizgi film figürü çizer.
- Gecikme: CameraBridge'de ayrı okuma iş parçacığı hep en yeni kareyi işler (eskiden sürücü kuyruğu
  2-3 sn gecikme yaratıyordu); yavaş PC'de MediaPipe otomatik hafif modele geçer. Kinect varken
  webcam sadece Kinect'in göremediği eklemleri tamamlar. `Quality` autoload'u oyun sırasında FPS
  düşükse 3B çözünürlüğü/gölgeleri azaltır (Ayarlar > Görüntü). FPS 30'un altındaysa `MotionGame`
  oyun mantığını alt adımlarla çalıştırır (oyun yavaşlamaz).
- El imleci: ham el ekleminden tek hafif filtre; kutu kalçanın biraz üstünden başın üstüne kadar,
  ekranın her yerine (alt düğmeler dahil) yetişir. Onay penceresi açıkken imleç oyunda da çalışır.
  HoverButton: 1 sn bekleme, kenarda titremeye tolerans, imleçte dolum halkası.
- Köprüler `--parent-pid` ile oyun kapanınca kendileri de kapanır.
- 2026-12-20 (2. tur, kullanıcı laptop kamerasıyla "tepki geç" dedi): MediaPipe'ın kendi yumuşatması
  kapalı (`--smooth` ile açılır; oyun filtresi yeterli), tam model 30 kare/sn'ye yetişemezse hafif
  modele geçer, köprü Windows'ta yüksek öncelikte. Köprü saniyede bir hızını yollar
  (`"st"`: cf kamera kare/sn, pf işlenen kare/sn, pm işlem ms, lm yakalama→gönderim ms, m model);
  kalibrasyondaki kamera kutusunda ve F3'te görünür. Şerit değişiminde hızlı yana harekette erken
  algılama (`LaneTracker.EARLY`), BodyState One Euro beta'ları yükseltildi. Vsync = mailbox.
  Sanal testlerde oyun içi algı hareketin kendisinden sonra ~0,1 sn; gerçek gecikme kamera/PC hızında.
  Çıkış hareketi artık soru sormadan menüye döner (2 sn tutmak yeterli). El imleci kutusu küçültüldü
  (daha az el hareketiyle tüm ekran).
- Oyunlar `MotionGame`'den türer: `_game_ready`, `_start_level`, `_game_process` + sinyaller
  (`lane_changed`, `jumped`, `crouch_started/ended`), `hand_screen()`, `difficulty()`.

## Oyunlar (hepsi 10 bölüm)
| id | Ad | Not |
|---|---|---|
| sehir_kosusu | Şehir Koşusu | 3 şerit koşu; ortak motor games/kosu_ortak |
| kar_kosusu | Karlı Dağ Kaçışı | kızak; rampada kollar açık = hareket bonusu |
| balon_patlat | Balon Patlat | elle dokun; renk görevi, yıldız/altın balon |
| meyve_dilimle | Meyve Dilimle | eli savurarak uçan meyveleri kes (özgün tasarım); kodla üretilmiş 3B meyveler, kesilince içi görünür |
| kaleci | Minik Kaleci | 3B saha, eldivenle kurtarma |
| sekil_duvari | Şekil Duvarı | 13 poz, duvardaki deliğe uy |
| dans | Dans Partisi | ritme senkron poz kartları (beats.json) |
| kus | Kuş Gibi Uç | kol çırparak uç, halkalar, yuvaya in |
`games/ornek` gizli örnek oyundur.

## Çalıştırma ve test
```
godot --path game                                  # oyun (Kinect/webcam ayarlardan)
godot --path game -- --sim                         # kamerasız simülatör (F2 aç/kapat)
   ←/→ şerit · Boşluk zıpla · ↓ eğil · fare = sağ el · G eli indir · H çıkış hareketi · F kanat · F3 bilgi
godot --headless --path game --import              # ilk açılış / varlık ekleyince
tools/lint.sh                                      # tüm betikleri ayrıştırma kontrolü
godot --headless --path game res://tests/test_runner.tscn -- --trials=100   # hareket isabeti
godot --headless --path game res://games/<id>/tests/<test>.tscn             # oyun testleri
tools/shot.sh /tmp/a.png 8 --goto=game:<id> --sim-actions=right,jump,crouch   # ekran görüntüsü (Linux/Xvfb)
```
Oyun testleri: sehir_kosusu/tests/test_sehir_kosusu, kar_kosusu/tests/test_kar_kosusu,
balon_patlat/tests/test_balon_patlat, meyve_dilimle/tests/test_meyve_dilimle, kaleci/tests/test_kaleci, sekil_duvari/tests/test_poses
ve test_level, dans/tests/test_poses ve test_dans, kus/tests/test_flap ve test_kus.
Son durumda hepsi geçiyor; isabet testi Kinect / tek webcam / Kinect+webcam / iki webcam için
çocuk ve yetişkin boylarında %99-100, yanlış alarm 0 (sanal veriyle).

KinectBridge derleme: `dotnet build bridge/KinectBridge -c Release -o build/windows/KinectBridge`.
Windows paketi (Linux'ta da çalışır): `tools/package_windows.sh` → `build/HareketOyunlari-Windows.zip`
(Godot 4.8 Windows export şablonları + .NET 8 SDK gerekir).
Gerçek veriyi kaydetmek için: `KinectBridge.exe --record kayit.jsonl`, oynatmak için
`godot --path game -- --replay=kayit.jsonl` (gerçek çocuk verisiyle eşik ayarı için çok faydalı).

## Kalan işler (öncelik sırasıyla)
1. **Windows paketi:** hazır (`tools/package_windows.sh`). Webcam için Python'u paketin içine gömmek
   (şu an `kamera_kur.bat` ile bir kez kurulum gerekiyor) ileride yapılabilir.
2. **Gerçek kamerayla deneme:** Kinect ve webcam ile kalibrasyon + her oyun; eşikler sanal
   veriyle ayarlandı, gerçek kayıtlarla (`--record`/`--replay`) ince ayar gerekebilir.
   Özellikle: dans "eller belde" / "kol aşağı" ayrımı, kuş kanat çırpma eşiği, küçük zıplamalar.
3. **Performans ölçümü** gerçek laptopta (hedef 60 fps; gerekirse dans'ta glow, koşularda gölge kapat).
4. İyileştirmeler: koşu karakteri arkadan sade görünüyor; kalecide vuran karakter kale
   direğinin arkasında kısmen kalıyor; Türkçe sesli yönlendirme yok.
5. Hız ayarı (2026-12-20, kullanıcı "çok yavaş" dedi): koşu 11.5→20 m/sn (eskiden 9→19), balon
   170→285 px/sn, şekil duvarı/kaleci/kuş biraz hızlandı. Gerçek denemeden sonra tekrar bakılmalı.

## Meyve Dilimle (2026-12-20)
- Meyveler hazır model değil: `md_mesh.gd` 11 meyve + altın elma, buz kristali, gökkuşağı yıldızı,
  diken topu üretir. `md_fruit.gdshader` kabuğu ve kesik yüzü çizer: kesik yarım, kesme düzleminin
  arkasındaki arka yüzleri gösterir; gölgelendirici bakış ışınının düzlemi kestiği noktada meyvenin
  içini (kabuk, çekirdek, dilimler) boyar. Böylece her yönden kesim gerçek bir kesit gibi görünür.
  Kesim bilgisi örnek başına (`instance uniform cut`), malzeme türe göre paylaşılır.
- El izi, meyve suyu, kıvılcım, yazılar 2B ve havuzlu (tek çizim). Kesmek için el hızı eşiği
  (`_thresh`, bölüm ve yaşa göre); 1. bölümde (4-5 yaşta 3. bölüme kadar) dokunmak da keser.
- Testteki "bot çocuk" (`bot_play`) yavaş, geç tepki veren, ekranın ortasına uzanabilen bir çocukla
  bölümlerin bitirilebildiğini denetler. Menü 9+ kartta 5 sütuna geçer.
- `tests/preview.tscn`: tüm meyveleri bütün ve kesik çizer (/tmp/md_preview.png), görsel ayar için.

## Kurallar (değiştirme)
- Hiçbir oyun "iki el başın üstünde birleşik" pozu istememeli (çıkış hareketi).
- Sadece CC0/lisanslı varlık; kaynakları CREDITS.md'ye yaz.
- Her oyun sadece kendi `games/<id>/` klasöründe; çekirdek değişikliği dikkatle.
