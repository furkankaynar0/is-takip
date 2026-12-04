# DMK Takip – Kurulum Rehberi

Bu rehber, uygulamayı hiç bilgisayar bilgisi gerektirmeden kurman için adım adım yazıldı. Toplam süre yaklaşık 20 dakika.

> Telefonda çok eski (32 bit) bir model kullanıyorsan ve kurulum olmuyorsa `DMKTakip-Android-eski-telefonlar.apk` dosyasını dene.

**Ne kuracağız?**
1. **Supabase**: işlerin internette saklandığı ücretsiz veritabanı. Telefon ve bilgisayar bilgileri buradan paylaşır. (Bir kez, yalnızca sen yaparsın.)
2. **Kullanıcı hesapları**: uygulamayı kullanacak en fazla 20 kişi.
3. **Android uygulaması** (telefonlara).
4. **Windows uygulaması** (bilgisayara).

---

## 1. Supabase'i kur (bir kez)

1. https://supabase.com adresine git, sağ üstten **Start your project** de. GitHub hesabınla ya da e-postanla ücretsiz kaydol.
2. **New project** düğmesine bas:
   - **Name:** `is-takip`
   - **Database Password:** güçlü bir şifre yaz ve bir yere not et (uygulamada kullanılmaz ama ileride gerekebilir).
   - **Region:** `Central EU (Frankfurt)` (Türkiye'ye en yakını).
   - **Create new project** de. Proje 1-2 dakikada hazır olur.
3. Sol menüden **SQL Editor**'ü aç. Sana gönderdiğim **`kurulum.sql`** dosyasını Not Defteri ile aç, içindeki her şeyi kopyala, SQL Editor'deki boş alana yapıştır ve sağ alttaki **Run** düğmesine bas. Altta "Success" yazısını görmelisin.
4. Uygulamanın bağlanması için iki bilgiye ihtiyacın var. Sayfanın üstündeki **Connect** düğmesine bas (ya da sol menüde **Project Settings → API Keys**):
   - **Project URL**: `https://xxxxxxxx.supabase.co` gibi bir adres.
   - **Publishable key**: `sb_publishable_` ile başlayan uzun bir metin.

   Bu ikisini bir yere kopyala. ⚠️ "secret" ya da "service_role" yazan anahtarı **kullanma**, onu kimseyle paylaşma.

## 2. Kullanıcıları ekle

1. Sol menüden **Authentication → Users**'a git.
2. **Add user → Create new user** de.
3. Kişinin e-postasını ve bir şifre yaz, **Auto Confirm User** kutusunu işaretli bırak, **Create user** de.
4. Her çalışan için tekrarla (sen dahil en fazla 20 kişi).
5. Başkalarının kendi kendine hesap açamaması için: **Authentication → Sign In / Providers** sayfasında **Allow new users to sign up** seçeneğini kapat ve kaydet.

Her çalışana kendi e-posta ve şifresini ilet.

## 3. Android uygulamasını kur

1. Telefonda **`DMKTakip-Android.apk`** dosyasını indir (sana gönderdiğim bağlantıdan ya da WhatsApp/e-posta ile ilettiğin dosyadan).
2. Dosyaya dokun. Telefon "Bilinmeyen kaynaklardan yükleme" uyarısı verirse **Ayarlar**'a dokun, **Bu kaynaktan izin ver**'i aç ve geri dön.
3. **Yükle** de. Google Play Protect uyarı verirse **Yine de yükle**'yi seç (uygulama Play Store'dan gelmediği için bu uyarı normaldir).
4. Uygulamayı aç (adım 5).

## 4. Windows uygulamasını kur

1. Bilgisayarda **`DMKTakip-Kurulum.exe`** dosyasını indir ve çift tıkla.
2. Mavi bir "Windows bilgisayarınızı korudu" ekranı çıkarsa **Ek bilgi**'ye tıkla, sonra **Yine de çalıştır**'a bas (uygulama imzalı bir firma uygulaması olmadığı için bu uyarı normaldir).
3. **İleri → Kur** de. Yönetici şifresi gerekmez. Masaüstünde **DMK Takip** kısayolu oluşur.

## 5. Uygulamayı ilk kez aç

1. İlk açılışta **Bulut bağlantısı** ekranı gelir. 1. bölümde kopyaladığın **Project URL** ve **Publishable key** bilgilerini yapıştır, **Bağlan** de.
   - Telefonda uzun metni yazmak zor olacağı için bu iki bilgiyi kendine WhatsApp/e-posta ile gönderip oradan kopyalayabilirsin.
2. Sonra kendi **e-posta ve şifrenle** giriş yap.
3. Bu ayarları her cihazda bir kez yapman yeter.

> Henüz Supabase kurmadıysan "Şimdilik bulut olmadan, yalnız bu cihazda kullan" diyerek uygulamayı deneyebilirsin. Sonradan sağ üstteki **⋮ → Bulut ayarları**'ndan bağlanabilirsin; o cihazdaki işler buluta gönderilir.

---

## Kullanım

Uygulamada dört sayfa var: **İşler**, **Cariler**, **Mesajlar** ve **Üyeler** (bilgisayarda solda, telefonda altta).

### Cariler
- Her müşteri bir **cari numarasıyla** kaydedilir (yeni caride sıradaki numara otomatik gelir, istersen değiştirebilirsin).
- Cariler sayfasında arama kutusuna numarayı yazıp **Enter**'a basınca o cari açılır.
- Cari kartında o müşterinin tüm işleri listelenir, **Bu cariye yeni iş** ile doğrudan iş açabilirsin.
- Cari kartındaki **yazıcı simgesi** o carinin tüm işlerinin dökümünü **PDF, Excel ya da Word** olarak verir.
- Cariler sayfasındaki **⇅ simgesi**:
  - **Carileri yedekle (Excel):** tüm carileri bir `.xlsx` dosyasına kaydeder.
  - **Excel'den içe aktar:** böyle bir dosyayı (ya da kendi listeni) geri yükler. İlk satır başlık olmalı: **Cari No**, **Ad / Ünvan**, isteğe bağlı Telefon, E-posta, Adres, Vergi No, Not. Aynı numaralı cari varsa güncellenir, yoksa eklenir.

### İşler
- **+ Yeni iş** → **Cari No** kutusuna numarayı yaz: müşteri adı ve telefonu kendiliğinden gelir. Numarayı bilmiyorsan **Cari seç**, cari yoksa **Yeni cari**.
- Her işin üç sekmesi var:
  - **Bilgiler:** iş tanımı, ücret kalemleri, tarihler, durum, sorumlu.
    - **Ücret** kutusunda önce para birimini seç (**TL**, **Dolar**, **Euro**). Her kalem için ad, **adet** ve **birim ücret** yaz; satır tutarı ve en alttaki **TOPLAM** kendiliğinden hesaplanır. **Kalem ekle** ile yeni satır açılır.
    - İşler listesinde her işin adedi ve toplamı, en altta da listedeki işlerin para birimine göre toplamı görünür.
  - **Revizyonlar:** müşterinin istediği her değişiklik ayrı kayıt olarak (R1, R2...) tarih ve kaydeden kişiyle saklanır.
  - **Dosyalar:** fotoğraf, PDF, çizim (DWG/STEP), Excel... her türlü dosya. Eklenen dosyalar buluta **yedeklenir** ve diğer cihazlara iner. Fotoğraflar küçültülür, çizim gibi sıkışabilen dosyalar buluta sıkıştırılarak yüklenir (cihazda normal açılır), böylece ücretsiz alan daha uzun yeter. Dosyaya dokununca açılır.
- Bir işe dokununca önce **sade görünüm** açılır: cari no, iş tanımı, tarihler, en altta revizyonlar ve dosyalar. Değiştirmek için sağ üstteki **Düzenle**'ye bas.
- Bilgisayardaki tabloda hücreye **çift tıklayarak** sadece o bilgiyi değiştirebilirsin (Excel gibi). Sütun başlığına tıklayınca sıralanır.
- Teslim tarihi geçmiş işler kırmızı görünür.
- İş ekranındaki **yazıcı simgesi** o işin çıktısını (bilgiler, revizyonlar, dosya listesi) **PDF, Excel ya da Word** olarak verir.

### Mesajlar ve Üyeler
- **Mesajlar:** tüm ekibin ortak sohbeti. Bu sayfa açıkken mesajlar birkaç saniyede gelir; başka sayfadayken menüde okunmamış sayısı görünür. Kendi mesajına uzun basarak (bilgisayarda sağ tık) silebilirsin.
- **Üyeler:** uygulamaya giriş yapmış herkes (ad, görev, telefon, son giriş). Kendi satırındaki kalemle adını, görevini ve telefonunu düzenle; mesajlarda bu ad görünür.
- Yeni üye eklemek için 2. bölümdeki gibi Supabase'de kullanıcı aç. Kişi ilk girişinde listeye düşer.
- İkisi de bulut bağlantısı ister; "Sadece bu cihaz" modunda kapalıdır.

### Çöp kutusu
- Silinen iş, cari, revizyon, mesaj ve dosyalar hemen yok olmaz: **⋮ → Çöp kutusu**'na gider ve **30 gün** bekler.
- Çöp kutusunda **Geri al** ile geri getirebilir, **Kalıcı sil** ya da **Boşalt** ile hemen silebilirsin.
- 30 günü dolanlar bulut dahil her yerden kendiliğinden silinir.

### Komple yedek
- **⋮ → Yedek al / geri yükle → Yedek al:** tüm işler, cariler, revizyonlar, mesajlar ve **eklenen dosyalar** tek bir `.zip` dosyasına kaydedilir. Bunu ara sıra bir USB belleğe ya da Google Drive'a koy.
- **Yedek dosyası seç:** bir yedeği geri yükler. Yedekteki kayıtlar mevcut olanların üstüne yazılır, yedekte olmayan yeni kayıtlara dokunulmaz. Geri yüklenen bilgiler buluta ve diğer cihazlara da gider.

### Excel'e aktarma
Her sayfanın üstündeki tablo simgesi o sayfayı `.xlsx` dosyasına kaydeder. Bilgisayarda kaydetme yerini sorar, telefonda paylaşma menüsü açılır.

### Tema
Sağ üstteki **⋮ → Tema** ile **Açık** (kahve tonları), **Koyu** (siyah) ya da **Cihaza göre** seçebilirsin.

### Senkron simgesi (sağ üst bulut)

| Simge | Anlamı |
|---|---|
| ☁️✓ | Her şey eşit, sorun yok |
| 🔄 | Eşitleniyor |
| 📶✗ | İnternet yok. Değişiklikler cihazda saklanır, internet gelince kendiliğinden gönderilir |
| ⚠️ | Hata. Simgeye dokununca açıklamasını gösterir |
| ☁️✗ | Bulut kapalı, sadece bu cihaz |

Simgeye dokunmak hemen eşitlemeyi başlatır. Normalde uygulama her dakika ve her değişiklikten sonra kendiliğinden eşitler. Aynı iş iki cihazda değiştirilirse **en son yapılan değişiklik** geçerli olur.

---

## Sorun giderme

- **"records tablosu yok" hatası:** 1. bölümün 3. adımını (SQL kodu) tekrar yap.
- **"E-posta veya şifre hatalı":** Supabase'de **Authentication → Users** listesinde kişinin olduğunu kontrol et; gerekirse kişiyi silip yeniden ekle.
- **Bir hafta kimse kullanmazsa:** Supabase'in ücretsiz planı, 7 gün boyunca hiç kullanılmayan projeyi duraklatır (sana önceden e-posta gelir). Düzenli kullanımda bu olmaz. Olursa supabase.com'a gir, projeyi seç ve **Resume project** de; veriler kaybolmaz.
- **Yeni sürüm:** yeni APK ve kurulum dosyasını aynı şekilde kurman yeterli, eski bilgiler silinmez.
