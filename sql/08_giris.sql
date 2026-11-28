-- =====================================================================
-- 08_giris.sql : Flask uygulamasinin ihtiyac duydugu iki nesne
-- (07_roles.sql'den SONRA calistirin; 07 yeniden calistirilirsa bunu da tekrarlayin)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Giris dogrulama. Sifre karsilastirmasi (crypt) veritabaninda yapilir,
--    boylece uygulama sifre_hash sutununu hic gormez.
--    SECURITY DEFINER: kullanici tablosunu fonksiyonun sahibi okur.
--    Eslesme yoksa 0 satir doner (yanlis sifre ile olmayan e-posta ayirt edilmez).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_giris_dogrula(p_eposta TEXT, p_sifre TEXT)
RETURNS TABLE (kullanici_id INTEGER, ad_soyad TEXT, rol_adi VARCHAR)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
    SELECT u.kullanici_id, (u.ad || ' ' || u.soyad)::text, r.rol_adi
    FROM kullanici u
    JOIN rol r ON r.rol_id = u.rol_id
    WHERE u.eposta = p_eposta
      AND u.aktif
      AND u.sifre_hash = crypt(p_sifre, u.sifre_hash);
$$;
REVOKE ALL ON FUNCTION fn_giris_dogrula(TEXT, TEXT) FROM PUBLIC;

-- ---------------------------------------------------------------------
-- 2) Varis adaylari: kasa sahibi "varis ekle" formunda kisi secebilsin diye.
--    Sadece id ve ad gorunur; TC, e-posta, sifre yok.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_varis_adaylari AS
SELECT u.kullanici_id, (u.ad || ' ' || u.soyad)::text AS ad_soyad
FROM kullanici u
JOIN rol r ON r.rol_id = u.rol_id
WHERE r.rol_adi = 'varis' AND u.aktif;

GRANT SELECT ON vw_varis_adaylari TO rol_sahip;
