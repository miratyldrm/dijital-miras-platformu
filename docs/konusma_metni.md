# Sunum konuşma metni (yaklaşık 8-10 dakika)

Her slayt için kendi cümlelerinle anlatabileceğin bir taslak. Ezberlemek yerine ana fikri söyle.

## 1. Kapak (15 sn)
"Merhaba hocam, ben Mirhat Yıldırım. Veritabanı dersi için **Dijital Miras ve Zaman Kapsülü Emanet Platformu** projesini hazırladım."

## 2. Proje organizasyonu (1 dk)
"Projenin fikri şu: Kullanıcı mesaj, belge ya da erişim bilgilerini bir **kasaya** koyuyor. Belirlediği tarih gelince ya da **onay zinciri** tamamlanınca bu kasa **varislerine** teslim ediliyor.
Veritabanı olarak PostgreSQL 17 kullandım, uygulama tarafında Python Flask ve Bootstrap var. Kodlar GitHub'da, iş takibi Trello'da; ikisi de herkese açık. Projeyi tek başıma, aşama aşama geliştirdim."

## 3. Veritabanı tasarımı (1 dk)
"Sistemde 10 tablo var. `kullanici` tablosunda herkes duruyor; sahip, varis ve onaylayıcı ayrı tablo değil, `rol` ile ayrılıyor. Bir kasanın birden fazla varisi olabildiği için `kasa` ile `kullanici` arasındaki çoka-çok ilişkiyi `kasa_varis` ara tablosuyla çözdüm. `teslimat` tablosu bileşik yabancı anahtarla `kasa_varis`'e bağlı; yani teslimat sadece kasanın gerçek varisine yazılabiliyor."

## 4. Normalizasyon ve bütünlük (1 dk)
"Tablolar 3. normal formda. Varisler tek sütunda virgülle değil ayrı satırlarda tutuluyor (1NF), `yakinlik` bilgisi bileşik anahtarın tamamına bağlı (2NF), kullanıcı bilgisi tek yerde duruyor ve rol adı tekrar edilmiyor (3NF).
Veri bütünlüğü için 10 primary key, 13 foreign key, 6 unique ve 14 check kısıtı var. Bunları PostgreSQL kataloğundan sayarak doğruladım. Yani üç farklı türde, beşten fazla kısıt kullanıldı."

## 5. Performans (1,5 dk)
"Performansı 200.000 satırlık `erisim_logu` tablosunda ölçtüm. Index yokken sorgular yaklaşık 50-57 milisaniye sürüyordu. Bileşik B-tree ile kullanıcının son 30 günü sorgusu 0,28 ms'ye, kasanın son hareketleri 0,04 ms'ye indi; bu yaklaşık 190 ve 1400 kat hızlanma.
Tarih aralığı sorgusu için **BRIN** seçtim, çünkü loglar zaman sırasıyla eklenir. BRIN index'i 24 kB; B-tree'den yaklaşık 250 kat küçük, sorgu da 51 ms'den 2 ms'ye düştü."

## 6. View, UDF, Procedure (1 dk)
"7 view var; örneğin kasa özeti, onay zinciri durumu, teslimat geçmişi. 3 kullanıcı tanımlı fonksiyon var: kasanın teslime hazır olup olmadığını, kalan günü ve TC numarasını maskelemeyi hesaplıyor.
3 stored procedure iş kurallarını veritabanında tutuyor: varis ekleme, onay verme ve teslimatı başlatma. Mesela sırası gelmeyen onaylayıcı onay veremiyor, hazır olmayan kasa teslim edilemiyor."

## 7. Mimari, yetkilendirme ve maskeleme (2 dk)
"Önce mimariye bakalım. Üç katman var: tarayıcı, Flask sunucusu ve PostgreSQL. Ayrı bir API yazmadım; kullanıcı bir butona basınca Flask isteği alıyor, `psycopg` ile veritabanına gidiyor ve cevabı hazır HTML olarak döndürüyor. Yani uygulama klasik bir web sitesi gibi çalışıyor. Flask ince bir katman; asıl kurallar, yetki ve maskeleme PostgreSQL'de.
Yetki tarafında dört rol var: sahip, varis, onaylayıcı, yönetici. Roller tablolara doğrudan erişemiyor; sadece view okuyup procedure çalıştırabiliyorlar. Flask her istekte `SET LOCAL ROLE` ile kullanıcının rolüne geçiyor. Yani yetki kontrolü uygulamada değil, veritabanında yapılıyor; kodda hata olsa bile veritabanı izin vermediği veriyi döndürmüyor.
Maskeleme olarak varis, teslimattan önce kasanın içeriğini göremiyor, 'teslimata kadar gizli' yazısını görüyor. Yönetici ise e-posta, telefon ve TC numarasını maskeli görüyor."

**Canlı demo (varsa, 2 dk), kasa 2 "Banka ve Sifre Talimatlari":** varis olarak giriş yap, içeriğin gizli olduğunu göster → onaylayıcı olarak onay ver → yönetici olarak teslimatı başlat → varisle tekrar gir, içerik açık.
Demo giriş bilgileri (şifre hepsinde `demo123`):
1. `elif.demir@miras.com` (kasa 2'nin varisi): içerik "teslimata kadar gizli".
2. `gul.sahin@miras.com` (onaylayıcı): kasa 2'de sırası gelen kişi. Onayla, kasa teslime hazır olur. (Kasa 2'nin 1. adımı `murat.ozkan@miras.com` seed'de zaten onaylı, onunla girme.)
3. `yonetici@miras.com`: kasa 2 için "Teslimatı başlat".
4. `elif.demir@miras.com` ile tekrar gir: içerik açık.

Not: Demo bir kez çalıştırılınca kasa 2 teslim edilir; tekrar göstermek için `02`, `07`, `08` SQL dosyalarını sırayla yeniden çalıştır.

## 8. Bağlantılar (15 sn)
"Kaynak kod ve iş takibi bağlantıları ekranda. Dinlediğiniz için teşekkür ederim, sorularınız varsa alayım."

---

## Olası sorular ve kısa cevaplar

- **Neden BRIN?** Log tablosu zamana göre sıralı büyüyor; BRIN çok küçük yer kaplıyor ve tarih aralığı sorgusunda yeterince hızlı.
- **Neden yetki kontrolü veritabanında?** Uygulama kodundaki bir hata veriyi sızdırmasın diye. Veritabanı son savunma hattı.
- **Şifreler nasıl saklanıyor?** `pgcrypto` ile bcrypt özeti olarak, düz metin saklanmıyor.
- **Neden procedure kullandın?** Onay sırası gibi kurallar tek yerde, işlem bütünlüğüyle çalışsın diye.
- **Kasa kimin diye kontrol var mı?** Evet, `vw_benim_kasalarim` view'ı oturumdaki kullanıcıya göre filtreliyor.
- **Teslimat nasıl tetikleniyor?** Tarih gelince ya da onay zinciri tamamlanınca `fn_kasa_teslime_hazir_mi` true dönüyor; yönetici teslimatı başlatıyor.
