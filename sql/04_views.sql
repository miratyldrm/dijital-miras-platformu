-- =====================================================================
-- 04_views.sql : view'lar (sanal tablolar)
-- View = kaydedilmis SELECT sorgusu. Veriyi kopyalamaz, her cagrildiginda
-- guncel veriyi hesaplar. Karmasik JOIN'leri tek isimle kullanmamizi saglar
-- ve (Adim 5'te) kullanicilara tablo yerine sadece view acarak yetki vermemizi.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Kasa ozeti: kasa listesi ekrani icin
--    Alt sorgularla sayim yapiyoruz; boylece JOIN'ler satirlari carpmaz.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_kasa_ozet AS
SELECT k.kasa_id,
       k.baslik,
       k.durum,
       s.ad || ' ' || s.soyad                                          AS sahip_adi,
       (SELECT count(*) FROM kasa_ogesi o  WHERE o.kasa_id = k.kasa_id) AS oge_sayisi,
       (SELECT count(*) FROM kasa_varis kv WHERE kv.kasa_id = k.kasa_id) AS varis_sayisi,
       t.tur                                                           AS tetikleyici_turu,
       t.durum                                                         AS tetikleyici_durumu,
       k.olusturma_tarihi
FROM kasa k
JOIN kullanici s        ON s.kullanici_id = k.sahip_id
LEFT JOIN tetikleyici t ON t.kasa_id = k.kasa_id;

-- ---------------------------------------------------------------------
-- 2) Sirasi gelmis bekleyen onaylar
--    NOT EXISTS: kendinden onceki sirada onaylanmamis adim varsa bu adim
--    henuz onaylayicinin onune dusmez (zincir sirayla ilerler).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_bekleyen_onaylar AS
SELECT a.adim_id,
       a.kasa_id,
       k.baslik        AS kasa_baslik,
       a.sira,
       a.onaylayici_id,
       u.ad || ' ' || u.soyad AS onaylayici_adi
FROM onay_adimi a
JOIN kasa k      ON k.kasa_id = a.kasa_id
JOIN kullanici u ON u.kullanici_id = a.onaylayici_id
WHERE a.durum = 'bekliyor'
  AND NOT EXISTS (
        SELECT 1 FROM onay_adimi onceki
        WHERE onceki.kasa_id = a.kasa_id
          AND onceki.sira < a.sira
          AND onceki.durum <> 'onaylandi');

-- ---------------------------------------------------------------------
-- 3) Onay zinciri durumu: kasa basina ilerleme (GROUP BY + FILTER)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_onay_zinciri_durumu AS
SELECT a.kasa_id,
       k.baslik AS kasa_baslik,
       count(*)                                    AS toplam_adim,
       count(*) FILTER (WHERE a.durum = 'onaylandi')  AS onaylanan,
       count(*) FILTER (WHERE a.durum = 'bekliyor')   AS bekleyen,
       count(*) FILTER (WHERE a.durum = 'reddedildi') AS reddedilen,
       CASE
         WHEN count(*) FILTER (WHERE a.durum = 'reddedildi') > 0 THEN 'reddedildi'
         WHEN count(*) FILTER (WHERE a.durum = 'onaylandi') = count(*) THEN 'tamamlandi'
         ELSE 'devam_ediyor'
       END AS zincir_durumu
FROM onay_adimi a
JOIN kasa k ON k.kasa_id = a.kasa_id
GROUP BY a.kasa_id, k.baslik;

-- ---------------------------------------------------------------------
-- 4) Teslimat gecmisi: yonetici raporu
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_teslimat_gecmisi AS
SELECT t.teslimat_id,
       t.teslim_zamani,
       t.durum,
       k.kasa_id,
       k.baslik               AS kasa_baslik,
       s.ad || ' ' || s.soyad AS sahip_adi,
       v.ad || ' ' || v.soyad AS varis_adi,
       kv.yakinlik
FROM teslimat t
JOIN kasa_varis kv ON kv.kasa_id = t.kasa_id AND kv.varis_id = t.varis_id
JOIN kasa k        ON k.kasa_id = t.kasa_id
JOIN kullanici s   ON s.kullanici_id = k.sahip_id
JOIN kullanici v   ON v.kullanici_id = t.varis_id;

-- ---------------------------------------------------------------------
-- 5) Yaklasan teslimatlar: aktif kasanin bekleyen tarih tetikleyicisi
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_yaklasan_teslimatlar AS
SELECT k.kasa_id,
       k.baslik,
       s.ad || ' ' || s.soyad AS sahip_adi,
       t.tetik_tarihi,
       (t.tetik_tarihi::date - current_date) AS kalan_gun
FROM tetikleyici t
JOIN kasa k      ON k.kasa_id = t.kasa_id
JOIN kullanici s ON s.kullanici_id = k.sahip_id
WHERE t.tur = 'tarih'
  AND t.durum = 'bekliyor'
  AND k.durum = 'aktif'
ORDER BY t.tetik_tarihi;

-- ---------------------------------------------------------------------
-- 6) Varisin gordugu icerik (MASKELEME)
--    Basarili teslimat kaydi yoksa icerik yerine sabit bir metin doner.
--    Varis rolune tablo degil bu view acilacagi icin ham icerige ulasamaz.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_varis_kasa_icerik AS
SELECT kv.varis_id,
       k.kasa_id,
       k.baslik AS kasa_baslik,
       o.oge_id,
       o.tur,
       o.baslik AS oge_baslik,
       CASE
         WHEN EXISTS (SELECT 1 FROM teslimat t
                      WHERE t.kasa_id  = kv.kasa_id
                        AND t.varis_id = kv.varis_id
                        AND t.durum    = 'basarili')
         THEN o.icerik
         ELSE '*** Teslimata kadar gizli ***'
       END AS icerik
FROM kasa_varis kv
JOIN kasa k       ON k.kasa_id = kv.kasa_id
JOIN kasa_ogesi o ON o.kasa_id = k.kasa_id;

-- ---------------------------------------------------------------------
-- 7) Kullanici aktivite ozeti (denetim): log tablosundan
--    LEFT JOIN: hic islemi olmayan kullanici da 0 ile listelenir.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_kullanici_aktivite AS
SELECT u.kullanici_id,
       u.ad || ' ' || u.soyad AS ad_soyad,
       r.rol_adi,
       count(l.log_id)        AS islem_sayisi,
       max(l.zaman)           AS son_erisim
FROM kullanici u
JOIN rol r             ON r.rol_id = u.rol_id
LEFT JOIN erisim_logu l ON l.kullanici_id = u.kullanici_id
GROUP BY u.kullanici_id, u.ad, u.soyad, r.rol_adi;
