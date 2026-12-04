# İş Takip – Kurulum Rehberi

Bu rehber, uygulamayı hiç bilgisayar bilgisi gerektirmeden kurman için adım adım yazıldı. Toplam süre yaklaşık 20 dakika.

**Ne kuracağız?**
1. **Supabase**: işlerin internette saklandığı ücretsiz veritabanı. Telefon ve bilgisayar bilgileri buradan paylaşır. (Bir kez, yalnızca sen yaparsın.)
2. **Kullanıcı hesapları**: uygulamayı kullanacak en fazla 5 kişi.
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
4. Her çalışan için tekrarla (sen dahil en fazla 5 kişi).
5. Başkalarının kendi kendine hesap açamaması için: **Authentication → Sign In / Providers** sayfasında **Allow new users to sign up** seçeneğini kapat ve kaydet.

Her çalışana kendi e-posta ve şifresini ilet.

## 3. Android uygulamasını kur

1. Telefonda **`IsTakip-Android.apk`** dosyasını indir (sana gönderdiğim bağlantıdan ya da WhatsApp/e-posta ile ilettiğin dosyadan).
2. Dosyaya dokun. Telefon "Bilinmeyen kaynaklardan yükleme" uyarısı verirse **Ayarlar**'a dokun, **Bu kaynaktan izin ver**'i aç ve geri dön.
3. **Yükle** de. Google Play Protect uyarı verirse **Yine de yükle**'yi seç (uygulama Play Store'dan gelmediği için bu uyarı normaldir).
4. Uygulamayı aç (adım 5).

## 4. Windows uygulamasını kur

1. Bilgisayarda **`IsTakip-Kurulum.exe`** dosyasını indir ve çift tıkla.
2. Mavi bir "Windows bilgisayarınızı korudu" ekranı çıkarsa **Ek bilgi**'ye tıkla, sonra **Yine de çalıştır**'a bas (uygulama imzalı bir firma uygulaması olmadığı için bu uyarı normaldir).
3. **İleri → Kur** de. Yönetici şifresi gerekmez. Masaüstünde **İş Takip** kısayolu oluşur.

## 5. Uygulamayı ilk kez aç

1. İlk açılışta **Bulut bağlantısı** ekranı gelir. 1. bölümde kopyaladığın **Project URL** ve **Publishable key** bilgilerini yapıştır, **Bağlan** de.
   - Telefonda uzun metni yazmak zor olacağı için bu iki bilgiyi kendine WhatsApp/e-posta ile gönderip oradan kopyalayabilirsin.
2. Sonra kendi **e-posta ve şifrenle** giriş yap.
3. Bu ayarları her cihazda bir kez yapman yeter.

> Henüz Supabase kurmadıysan "Şimdilik bulut olmadan, yalnız bu cihazda kullan" diyerek uygulamayı deneyebilirsin. Sonradan sağ üstteki **⋮ → Bulut ayarları**'ndan bağlanabilirsin; o cihazdaki işler buluta gönderilir.

---

## Kullanım

- **Yeni iş:** sağ alttaki **+ Yeni iş** düğmesi. Müşteri adı zorunlu, diğer alanlar isteğe bağlı. Telefonda **Çek** ile fotoğraf çekebilirsin.
- **Düzenleme:** telefonda işe dokun. Bilgisayardaki tabloda istediğin hücreye tıkla, sadece o bilgiyi değiştir (Excel gibi). Tüm detaylar ve fotoğraflar için satırın sonundaki ↗ simgesine tıkla.
- **Sıralama:** tablodaki sütun başlığına tıkla.
- **Arama ve filtre:** üstteki arama kutusu, durum (Açık işler / Tümü / Bekliyor...) ve sorumlu kişi seçimi.
- **Excel'e aktar:** üstteki tablo simgesi. Ekranda görünen (filtrelenmiş) işleri `.xlsx` dosyasına kaydeder. Bilgisayarda kaydetme yerini sorar, telefonda paylaşma menüsü açılır (WhatsApp, Drive, e-posta...).
- **Teslim tarihi geçmiş** işler kırmızı görünür.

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

- **"jobs tablosu yok" hatası:** 1. bölümün 3. adımını (SQL kodu) tekrar yap.
- **"E-posta veya şifre hatalı":** Supabase'de **Authentication → Users** listesinde kişinin olduğunu kontrol et; gerekirse kişiyi silip yeniden ekle.
- **Bir hafta kimse kullanmazsa:** Supabase'in ücretsiz planı, 7 gün boyunca hiç kullanılmayan projeyi duraklatır (sana önceden e-posta gelir). Düzenli kullanımda bu olmaz. Olursa supabase.com'a gir, projeyi seç ve **Resume project** de; veriler kaybolmaz.
- **Yeni sürüm:** yeni APK ve kurulum dosyasını aynı şekilde kurman yeterli, eski bilgiler silinmez.
