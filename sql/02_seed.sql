-- =====================================================================
-- 02_seed.sql : ornek veri (demo senaryosu + performans testi icin log)
-- Tum demo kullanicilarinin sifresi: demo123 (bcrypt ile ozetlenir)
-- Rol id'leri: 1=sahip 2=varis 3=onaylayici 4=yonetici
-- =====================================================================
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Tekrar calistirilabilsin diye verileri temizle, sayaclari sifirla
TRUNCATE erisim_logu, bildirim, teslimat, onay_adimi, tetikleyici,
         kasa_varis, kasa_ogesi, kasa, kullanici RESTART IDENTITY CASCADE;

-- ---------------------------------------------------------------------
-- KULLANICILAR  (id 1 yonetici, 2-6 sahip, 7-14 varis, 15-18 onaylayici)
-- ---------------------------------------------------------------------
INSERT INTO kullanici (rol_id, ad, soyad, eposta, sifre_hash, telefon, tc_no)
SELECT v.rol_id, v.ad, v.soyad, v.eposta,
       crypt('demo123', gen_salt('bf')),
       '0555' || lpad(v.n::text, 7, '0'),
       '1' || lpad(v.n::text, 10, '0')
FROM (VALUES
  ( 1, 4, 'Ayse',   'Yonetici', 'yonetici@miras.com'),
  ( 2, 1, 'Mehmet', 'Demir',    'mehmet.demir@miras.com'),
  ( 3, 1, 'Fatma',  'Kaya',     'fatma.kaya@miras.com'),
  ( 4, 1, 'Ali',    'Celik',    'ali.celik@miras.com'),
  ( 5, 1, 'Zeynep', 'Arslan',   'zeynep.arslan@miras.com'),
  ( 6, 1, 'Hasan',  'Yildiz',   'hasan.yildiz@miras.com'),
  ( 7, 2, 'Elif',   'Demir',    'elif.demir@miras.com'),
  ( 8, 2, 'Can',    'Demir',    'can.demir@miras.com'),
  ( 9, 2, 'Deniz',  'Kaya',     'deniz.kaya@miras.com'),
  (10, 2, 'Ece',    'Kaya',     'ece.kaya@miras.com'),
  (11, 2, 'Burak',  'Celik',    'burak.celik@miras.com'),
  (12, 2, 'Selin',  'Arslan',   'selin.arslan@miras.com'),
  (13, 2, 'Kerem',  'Arslan',   'kerem.arslan@miras.com'),
  (14, 2, 'Naz',    'Yildiz',   'naz.yildiz@miras.com'),
  (15, 3, 'Murat',  'Ozkan',    'murat.ozkan@miras.com'),
  (16, 3, 'Gul',    'Sahin',    'gul.sahin@miras.com'),
  (17, 3, 'Orhan',  'Tas',      'orhan.tas@miras.com'),
  (18, 3, 'Pinar',  'Aydin',    'pinar.aydin@miras.com')
) AS v(n, rol_id, ad, soyad, eposta)
ORDER BY v.n;

-- ---------------------------------------------------------------------
-- KASALAR (8 adet, farkli durumlarda)
-- ---------------------------------------------------------------------
INSERT INTO kasa (sahip_id, baslik, aciklama, durum, olusturma_tarihi, teslim_tarihi) VALUES
 (2, 'Aile Fotograflari ve Anilar',  'Cocuklugumdan bugune fotograflar',      'aktif',         now() - interval '60 days',  now() + interval '200 days'),
 (2, 'Banka ve Sifre Talimatlari',   'Hesap erisim bilgileri',                'onay_bekliyor', now() - interval '45 days',  NULL),
 (3, 'Cocuklarima Mektuplar',        'Her yas gunu icin ayri mektup',         'aktif',         now() - interval '90 days',  now() + interval '400 days'),
 (3, 'Zaman Kapsulu 2025',           'Gelecege mesajlar',                     'teslim_edildi', now() - interval '400 days', now() - interval '30 days'),
 (4, 'Kripto Cuzdan Erisimi',        'Cuzdan kurtarma ifadesi talimati',      'onay_bekliyor', now() - interval '20 days',  NULL),
 (5, 'Is Belgeleri',                 'Sirket ortakligi belgeleri',            'taslak',        now() - interval '5 days',   NULL),
 (6, 'Dogum Gunu Surprizi',          'Torun icin 18. yas hediyesi',           'aktif',         now() - interval '30 days',  now() + interval '90 days'),
 (6, 'Eski Notlar',                  'Vazgecilen kasa',                       'iptal',         now() - interval '120 days', NULL);

-- ---------------------------------------------------------------------
-- KASA OGELERI
-- ---------------------------------------------------------------------
INSERT INTO kasa_ogesi (kasa_id, tur, baslik, icerik) VALUES
 (1, 'belge',           'Aile albumu',            'drive.example/aile-albumu'),
 (1, 'mesaj',           'Sevgili ailem',          'Bu fotograflar sizin icin biriktirildi.'),
 (2, 'erisim_talimati', 'Banka hesabi',           'Hesap bilgileri kasadaki kagit zarfta.'),
 (2, 'erisim_talimati', 'E-posta hesabi',         'Kurtarma telefonu: ailedeki son numara.'),
 (3, 'mesaj',           '18. yas mektubu',        'Canim cocugum, 18 yasina girdin...'),
 (3, 'mesaj',           '25. yas mektubu',        'Hayata atildigin gunun kutlu olsun.'),
 (4, 'mesaj',           'Gelecege selam',         '2025 yilindan selamlar!'),
 (5, 'erisim_talimati', 'Cuzdan talimati',        'Kurtarma ifadesi guvenli yerde saklidir.'),
 (6, 'belge',           'Ortaklik sozlesmesi',    'drive.example/ortaklik'),
 (7, 'mesaj',           'Dogum gunun kutlu olsun','Bu hediye senin icin hazirlandi.'),
 (8, 'mesaj',           'Taslak not',             'Vazgectim.');

-- ---------------------------------------------------------------------
-- KASA - VARIS
-- ---------------------------------------------------------------------
INSERT INTO kasa_varis (kasa_id, varis_id, yakinlik) VALUES
 (1,  7, 'es'),       (1,  8, 'cocuk'),
 (2,  7, 'es'),
 (3,  9, 'cocuk'),    (3, 10, 'cocuk'),
 (4, 11, 'arkadas'),
 (5, 12, 'kardes'),   (5, 13, 'kardes'),
 (6, 14, 'es'),
 (7,  8, 'torun'),
 (8, 14, 'es');

-- ---------------------------------------------------------------------
-- TETIKLEYICILER
-- ---------------------------------------------------------------------
INSERT INTO tetikleyici (kasa_id, tur, tetik_tarihi, durum) VALUES
 (1, 'tarih', now() + interval '200 days', 'bekliyor'),
 (2, 'onay',  NULL,                        'bekliyor'),
 (3, 'tarih', now() + interval '400 days', 'bekliyor'),
 (4, 'tarih', now() - interval '30 days',  'tetiklendi'),
 (5, 'onay',  NULL,                        'bekliyor'),
 (7, 'tarih', now() + interval '90 days',  'bekliyor');

-- ---------------------------------------------------------------------
-- ONAY ADIMLARI
-- Kasa 2: 1. adim onayli, 2. adim bekliyor (zincir yari yolda)
-- Kasa 5: uc adim da bekliyor
-- ---------------------------------------------------------------------
INSERT INTO onay_adimi (kasa_id, onaylayici_id, sira, durum, onay_tarihi) VALUES
 (2, 15, 1, 'onaylandi', now() - interval '3 days'),
 (2, 16, 2, 'bekliyor',  NULL),
 (5, 15, 1, 'bekliyor',  NULL),
 (5, 16, 2, 'bekliyor',  NULL),
 (5, 17, 3, 'bekliyor',  NULL);

-- ---------------------------------------------------------------------
-- TESLIMAT (sadece teslim edilmis kasa 4)
-- ---------------------------------------------------------------------
INSERT INTO teslimat (kasa_id, varis_id, teslim_zamani, durum) VALUES
 (4, 11, now() - interval '30 days', 'basarili');

-- ---------------------------------------------------------------------
-- BILDIRIMLER
-- ---------------------------------------------------------------------
INSERT INTO bildirim (alici_id, kasa_id, mesaj, okundu) VALUES
 (16, 2, 'Onayinizi bekleyen bir kasa var.',        FALSE),
 (15, 5, 'Onayinizi bekleyen bir kasa var.',        FALSE),
 (11, 4, 'Size bir zaman kapsulu teslim edildi.',   TRUE),
 (7,  1, 'Bir kasada varis olarak eklendiniz.',     TRUE);

-- ---------------------------------------------------------------------
-- EROSIM LOGU : 200 bin rastgele satir (performans testi icin)
-- ---------------------------------------------------------------------
-- ORDER BY zaman: gercek loglar zamana gore sirayla eklenir. Satirlar fiziksel
-- olarak zaman sirasinda yazilirsa BRIN index (blok bazli aralik ozeti) calisir.
INSERT INTO erisim_logu (kullanici_id, kasa_id, islem, zaman, ip_adresi)
SELECT kullanici_id, kasa_id, islem, zaman, ip_adresi
FROM (
    SELECT 1 + floor(random() * 18)::int AS kullanici_id,
           1 + floor(random() * 8)::int  AS kasa_id,
           (ARRAY['giris','goruntule','ekle','guncelle','sil'])[1 + floor(random() * 5)::int] AS islem,
           now() - (random() * interval '365 days') AS zaman,
           ('10.0.' || floor(random() * 255)::int || '.' || floor(random() * 255)::int)::inet AS ip_adresi
    FROM generate_series(1, 200000)
) AS t
ORDER BY zaman;

ANALYZE;
