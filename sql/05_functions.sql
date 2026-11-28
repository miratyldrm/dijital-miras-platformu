-- =====================================================================
-- 05_functions.sql : kullanici tanimli fonksiyonlar (UDF)
-- UDF bir DEGER dondurur ve SELECT icinde cagrilabilir.
-- (Islem yapan -kayit ekleyen/guncelleyen- kodlar 06'daki procedure'lerde.)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) Kasa teslime hazir mi?
--    Sartlar: kasa 'aktif' veya 'onay_bekliyor' durumunda olmali ve
--      (a) tarih tetikleyicisinin tarihi gelmis/gecmis olmali, VEYA
--      (b) onay zincirinde en az 1 adim olmali ve hepsi onaylanmis olmali.
--    STABLE: ayni sorgu icinde ayni girdiye ayni sonucu verir, veri degistirmez.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_kasa_teslime_hazir_mi(p_kasa_id INTEGER)
RETURNS BOOLEAN
LANGUAGE sql STABLE AS $$
    SELECT COALESCE((
        SELECT k.durum IN ('aktif', 'onay_bekliyor')
           AND (
                EXISTS (SELECT 1 FROM tetikleyici t
                        WHERE t.kasa_id = k.kasa_id
                          AND t.tur = 'tarih'
                          AND t.durum = 'bekliyor'
                          AND t.tetik_tarihi <= now())
             OR (    EXISTS (SELECT 1 FROM onay_adimi a WHERE a.kasa_id = k.kasa_id)
                 AND NOT EXISTS (SELECT 1 FROM onay_adimi a
                                 WHERE a.kasa_id = k.kasa_id
                                   AND a.durum <> 'onaylandi'))
           )
        FROM kasa k
        WHERE k.kasa_id = p_kasa_id
    ), FALSE);   -- kasa yoksa NULL yerine FALSE don
$$;

-- ---------------------------------------------------------------------
-- 2) Tarih tetikleyicisine kac gun kaldi? (tetikleyici yoksa NULL)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_kalan_gun(p_kasa_id INTEGER)
RETURNS INTEGER
LANGUAGE sql STABLE AS $$
    SELECT (min(t.tetik_tarihi)::date - current_date)
    FROM tetikleyici t
    WHERE t.kasa_id = p_kasa_id
      AND t.tur = 'tarih'
      AND t.durum = 'bekliyor';
$$;

-- ---------------------------------------------------------------------
-- 3) TC kimlik no maskeleme: 12345678901 -> 123******01
--    IMMUTABLE: sadece girdisine bagli, ayni girdi her zaman ayni cikti.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_tc_maskele(p_tc TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    SELECT left(p_tc, 3) || repeat('*', greatest(length(p_tc) - 5, 0)) || right(p_tc, 2);
$$;
