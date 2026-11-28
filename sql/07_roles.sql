-- =====================================================================
-- 07_roles.sql : yetkilendirme (roller, GRANT) ve maskeleme
--
-- Fikir: "en az yetki" ilkesi. Her rol sadece ihtiyaci olan nesneye erisir.
--   * Roller TABLOLARA hic dokunamaz; sadece VIEW okur ve PROCEDURE calistirir.
--   * View'lar sahibinin (postgres) yetkisiyle calisir, bu yuzden rol tabloyu
--     goremese de view uzerinden yalnizca view'in izin verdigi satir/sutunu gorur.
--   * "Ben kimim?" bilgisini uygulama oturum degiskeniyle verir:
--       SET app.kullanici_id = '7';   (Flask giris yapan kullanici icin set eder)
--     benim_* view'lari bu degere gore sadece kisinin kendi satirlarini dondurur.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0) Tekrar calistirilabilsin: varsa rolleri ve verilen yetkileri temizle
-- ---------------------------------------------------------------------
DO $$
DECLARE r TEXT;
BEGIN
    FOREACH r IN ARRAY ARRAY['rol_yonetici','rol_sahip','rol_varis','rol_onaylayici'] LOOP
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('DROP OWNED BY %I', r);   -- once verilen yetkileri sil
            EXECUTE format('DROP ROLE %I', r);
        END IF;
    END LOOP;
END $$;

-- ---------------------------------------------------------------------
-- 1) Roller (NOLOGIN: dogrudan giris yapilmaz; uygulama SET ROLE ile kullanir)
-- ---------------------------------------------------------------------
CREATE ROLE rol_yonetici  NOLOGIN;
CREATE ROLE rol_sahip     NOLOGIN;
CREATE ROLE rol_varis     NOLOGIN;
CREATE ROLE rol_onaylayici NOLOGIN;

-- ---------------------------------------------------------------------
-- 2) "Aktif kullanici" fonksiyonu: oturum degiskenini okur
--    current_setting(..., true): degisken hic set edilmemisse hata yerine NULL doner
--    NULL ile karsilastirma hicbir satiri eslestirmez -> kimlik yoksa veri yok.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_aktif_kullanici()
RETURNS INTEGER
LANGUAGE sql STABLE AS $$
    SELECT nullif(current_setting('app.kullanici_id', true), '')::integer;
$$;

-- ---------------------------------------------------------------------
-- 3) Kisiye ozel view'lar (security_barrier: kullanicinin filtresi bizim
--    WHERE kosulumuzdan once calistirilip veri sizdirmasin diye)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_benim_kasalarim WITH (security_barrier) AS
SELECT kasa_id, baslik, aciklama, durum, olusturma_tarihi, teslim_tarihi
FROM kasa
WHERE sahip_id = fn_aktif_kullanici();

CREATE OR REPLACE VIEW vw_benim_varis_icerigim WITH (security_barrier) AS
SELECT kasa_id, kasa_baslik, oge_id, tur, oge_baslik, icerik   -- icerik teslimata kadar maskeli
FROM vw_varis_kasa_icerik
WHERE varis_id = fn_aktif_kullanici();

CREATE OR REPLACE VIEW vw_benim_onaylarim WITH (security_barrier) AS
SELECT adim_id, kasa_id, kasa_baslik, sira
FROM vw_bekleyen_onaylar
WHERE onaylayici_id = fn_aktif_kullanici();

CREATE OR REPLACE VIEW vw_benim_bildirimlerim WITH (security_barrier) AS
SELECT bildirim_id, kasa_id, mesaj, okundu, olusturma_tarihi
FROM bildirim
WHERE alici_id = fn_aktif_kullanici();

-- ---------------------------------------------------------------------
-- 4) Maskeli kullanici listesi (yonetici icin)
--    sifre_hash hic gosterilmez; TC, telefon ve e-posta kismen gizlenir.
--    fn_tc_maskele genel bir "bas 3 + son 2 harf disinda * yap" fonksiyonudur.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_kullanici_listesi_maskeli AS
SELECT u.kullanici_id,
       u.ad,
       u.soyad,
       regexp_replace(u.eposta, '^(.{2}).*(@.*)$', '\1***\2') AS eposta,
       fn_tc_maskele(u.telefon)                               AS telefon,
       fn_tc_maskele(u.tc_no)                                 AS tc_no,
       r.rol_adi,
       u.aktif
FROM kullanici u
JOIN rol r ON r.rol_id = u.rol_id;

-- ---------------------------------------------------------------------
-- 5) Procedure'ler SECURITY DEFINER: sahibinin yetkisiyle calisir.
--    Boylece rol, procedure'un dokundugu tablolara yetki almadan sadece
--    CALL yapabilir. search_path sabitlenir (guvenlik icin standart onlem).
-- ---------------------------------------------------------------------
ALTER PROCEDURE sp_varis_ekle(INTEGER, INTEGER, VARCHAR)
    SECURITY DEFINER SET search_path = public, pg_temp;
ALTER PROCEDURE sp_onay_ver(INTEGER, INTEGER, VARCHAR)
    SECURITY DEFINER SET search_path = public, pg_temp;
ALTER PROCEDURE sp_teslimat_baslat(INTEGER)
    SECURITY DEFINER SET search_path = public, pg_temp;

-- Procedure'ler ve view'lar bu fonksiyonu rol yetkisiyle cagirdigi icin o da
-- SECURITY DEFINER olmali (rol tetikleyici/onay_adimi tablosuna erisemez).
-- Sadece true/false dondurur, tablo icerigi sizmaz.
ALTER FUNCTION fn_kasa_teslime_hazir_mi(INTEGER)
    SECURITY DEFINER SET search_path = public, pg_temp;

-- Varsayilan olarak herkes calistirabilir (PUBLIC); once herkesten alip sonra verelim
REVOKE ALL ON PROCEDURE sp_varis_ekle(INTEGER, INTEGER, VARCHAR) FROM PUBLIC;
REVOKE ALL ON PROCEDURE sp_onay_ver(INTEGER, INTEGER, VARCHAR)   FROM PUBLIC;
REVOKE ALL ON PROCEDURE sp_teslimat_baslat(INTEGER)              FROM PUBLIC;

-- ---------------------------------------------------------------------
-- 6) GRANT'ler: hangi rol neyi gorur / calistirir
-- ---------------------------------------------------------------------
-- Yonetici: raporlar ve maskeli liste. Ham icerik (kasa_ogesi) yok.
GRANT SELECT ON vw_kasa_ozet, vw_onay_zinciri_durumu, vw_teslimat_gecmisi,
                vw_yaklasan_teslimatlar, vw_kullanici_aktivite,
                vw_kullanici_listesi_maskeli
      TO rol_yonetici;
GRANT EXECUTE ON PROCEDURE sp_teslimat_baslat(INTEGER) TO rol_yonetici;

-- Sahip: kendi kasalari, bildirimleri; varis ekleyebilir
GRANT SELECT ON vw_benim_kasalarim, vw_benim_bildirimlerim TO rol_sahip;
GRANT EXECUTE ON PROCEDURE sp_varis_ekle(INTEGER, INTEGER, VARCHAR) TO rol_sahip;

-- Varis: sadece (maskeli) icerigi ve bildirimleri
GRANT SELECT ON vw_benim_varis_icerigim, vw_benim_bildirimlerim TO rol_varis;

-- Onaylayici: kendi bekleyen onaylari, bildirimleri; karar verebilir
GRANT SELECT ON vw_benim_onaylarim, vw_benim_bildirimlerim TO rol_onaylayici;
GRANT EXECUTE ON PROCEDURE sp_onay_ver(INTEGER, INTEGER, VARCHAR) TO rol_onaylayici;
