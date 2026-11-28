-- =====================================================================
-- 06_procedures.sql : stored procedure'ler (CALL ile calisir, veriyi degistirir)
-- Her procedure tek bir transaction icinde calisir: ortada bir hata olursa
-- (RAISE EXCEPTION) yapilan tum degisiklikler otomatik geri alinir.
-- Iliskiyi CHECK ile yazamadigimiz is kurallari burada kontrol edilir.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Kasaya varis ekle
--    Kurallar: kasa teslim edilmemis/iptal olmamali, eklenen kisi 'varis'
--    rolunde olmali, kasa sahibi kendini varis ekleyemez, tekrar eklenemez.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_varis_ekle(
    p_kasa_id  INTEGER,
    p_varis_id INTEGER,
    p_yakinlik VARCHAR DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_sahip_id INTEGER;
    v_durum    VARCHAR;
    v_rol      VARCHAR;
BEGIN
    SELECT sahip_id, durum INTO v_sahip_id, v_durum FROM kasa WHERE kasa_id = p_kasa_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kasa bulunamadi: %', p_kasa_id;
    END IF;
    IF v_durum IN ('teslim_edildi', 'iptal') THEN
        RAISE EXCEPTION 'Bu kasaya varis eklenemez (durum: %)', v_durum;
    END IF;

    SELECT r.rol_adi INTO v_rol
    FROM kullanici u JOIN rol r ON r.rol_id = u.rol_id
    WHERE u.kullanici_id = p_varis_id AND u.aktif;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aktif kullanici bulunamadi: %', p_varis_id;
    END IF;
    IF v_rol <> 'varis' THEN
        RAISE EXCEPTION 'Kullanicinin rolu "varis" degil (rol: %)', v_rol;
    END IF;
    IF p_varis_id = v_sahip_id THEN
        RAISE EXCEPTION 'Kasa sahibi kendi kasasina varis olarak eklenemez';
    END IF;
    IF EXISTS (SELECT 1 FROM kasa_varis WHERE kasa_id = p_kasa_id AND varis_id = p_varis_id) THEN
        RAISE EXCEPTION 'Bu kisi zaten bu kasanin varisi';
    END IF;

    INSERT INTO kasa_varis (kasa_id, varis_id, yakinlik)
    VALUES (p_kasa_id, p_varis_id, p_yakinlik);

    INSERT INTO bildirim (alici_id, kasa_id, mesaj)
    VALUES (p_varis_id, p_kasa_id, 'Bir kasada varis olarak eklendiniz.');

    INSERT INTO erisim_logu (kullanici_id, kasa_id, islem)
    VALUES (v_sahip_id, p_kasa_id, 'ekle');
END;
$$;

-- ---------------------------------------------------------------------
-- 2) Onay adimina karar ver (onaylandi / reddedildi)
--    Kurallar: kasa 'onay_bekliyor' olmali, adim bu onaylayiciya ait ve
--    'bekliyor' olmali, kendinden onceki tum adimlar onaylanmis olmali.
--    Zincir tamamlaninca kasa sahibine "teslime hazir" bildirimi gider.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_onay_ver(
    p_kasa_id       INTEGER,
    p_onaylayici_id INTEGER,
    p_karar         VARCHAR)
LANGUAGE plpgsql AS $$
DECLARE
    v_sahip_id    INTEGER;
    v_kasa_durum  VARCHAR;
    v_sira        SMALLINT;
    v_adim_durum  VARCHAR;
BEGIN
    IF p_karar NOT IN ('onaylandi', 'reddedildi') THEN
        RAISE EXCEPTION 'Gecersiz karar: % (onaylandi veya reddedildi olmali)', p_karar;
    END IF;

    SELECT sahip_id, durum INTO v_sahip_id, v_kasa_durum FROM kasa WHERE kasa_id = p_kasa_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kasa bulunamadi: %', p_kasa_id;
    END IF;
    IF v_kasa_durum <> 'onay_bekliyor' THEN
        RAISE EXCEPTION 'Kasa onay beklemiyor (durum: %)', v_kasa_durum;
    END IF;

    SELECT sira, durum INTO v_sira, v_adim_durum
    FROM onay_adimi
    WHERE kasa_id = p_kasa_id AND onaylayici_id = p_onaylayici_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Bu kasada bu kullaniciya ait onay adimi yok';
    END IF;
    IF v_adim_durum <> 'bekliyor' THEN
        RAISE EXCEPTION 'Bu adim icin zaten karar verilmis (%)', v_adim_durum;
    END IF;
    IF EXISTS (SELECT 1 FROM onay_adimi
               WHERE kasa_id = p_kasa_id AND sira < v_sira AND durum <> 'onaylandi') THEN
        RAISE EXCEPTION 'Sira henuz gelmedi: once onceki adimlar onaylanmali';
    END IF;

    UPDATE onay_adimi
    SET durum = p_karar, onay_tarihi = now()
    WHERE kasa_id = p_kasa_id AND onaylayici_id = p_onaylayici_id;

    IF p_karar = 'reddedildi' THEN
        INSERT INTO bildirim (alici_id, kasa_id, mesaj)
        VALUES (v_sahip_id, p_kasa_id, 'Onay zincirinde bir adim reddedildi.');
    ELSIF fn_kasa_teslime_hazir_mi(p_kasa_id) THEN
        INSERT INTO bildirim (alici_id, kasa_id, mesaj)
        VALUES (v_sahip_id, p_kasa_id, 'Onay zinciri tamamlandi, kasa teslime hazir.');
    END IF;

    INSERT INTO erisim_logu (kullanici_id, kasa_id, islem)
    VALUES (p_onaylayici_id, p_kasa_id, 'guncelle');
END;
$$;

-- ---------------------------------------------------------------------
-- 3) Teslimati baslat
--    fn_kasa_teslime_hazir_mi true ise: her varis icin teslimat kaydi acar,
--    kasayi 'teslim_edildi', tetikleyiciyi 'tetiklendi' yapar, bildirim yollar.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_teslimat_baslat(p_kasa_id INTEGER)
LANGUAGE plpgsql AS $$
DECLARE
    v_sahip_id INTEGER;
    v_varis    RECORD;
    v_sayi     INTEGER := 0;
BEGIN
    SELECT sahip_id INTO v_sahip_id FROM kasa WHERE kasa_id = p_kasa_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Kasa bulunamadi: %', p_kasa_id;
    END IF;
    IF NOT fn_kasa_teslime_hazir_mi(p_kasa_id) THEN
        RAISE EXCEPTION 'Kasa teslime hazir degil (tarih gelmedi veya onay zinciri tamamlanmadi)';
    END IF;

    FOR v_varis IN SELECT varis_id FROM kasa_varis WHERE kasa_id = p_kasa_id LOOP
        INSERT INTO teslimat (kasa_id, varis_id) VALUES (p_kasa_id, v_varis.varis_id);
        INSERT INTO bildirim (alici_id, kasa_id, mesaj)
        VALUES (v_varis.varis_id, p_kasa_id, 'Size bir zaman kapsulu teslim edildi.');
        v_sayi := v_sayi + 1;
    END LOOP;

    IF v_sayi = 0 THEN
        RAISE EXCEPTION 'Kasanin hic varisi yok, teslimat yapilamaz';
    END IF;

    UPDATE kasa SET durum = 'teslim_edildi', teslim_tarihi = now()
    WHERE kasa_id = p_kasa_id;

    UPDATE tetikleyici SET durum = 'tetiklendi'
    WHERE kasa_id = p_kasa_id AND durum = 'bekliyor';

    INSERT INTO erisim_logu (kullanici_id, kasa_id, islem)
    VALUES (v_sahip_id, p_kasa_id, 'guncelle');

    RAISE NOTICE 'Kasa % teslim edildi, % varise teslimat olusturuldu', p_kasa_id, v_sayi;
END;
$$;
