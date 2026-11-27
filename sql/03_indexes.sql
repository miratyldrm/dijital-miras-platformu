-- =====================================================================
-- 03_indexes.sql : sorgu performansi stratejileri
-- Akis: index'leri sil -> ONCE olc -> index'leri olustur -> SONRA olc
-- =====================================================================
DROP INDEX IF EXISTS ix_log_kullanici_zaman, ix_log_kasa_zaman, ix_log_zaman_brin,
                     ix_kasa_sahip_durum, ix_oge_kasa, ix_onay_onaylayici,
                     ix_bildirim_okunmamis, ix_tetik_bekleyen;

\echo ======================= ONCE (index yok) =======================

\echo --- Sorgu 1: bir kullanicinin son 30 gunluk hareketleri
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM erisim_logu
WHERE kullanici_id = 5 AND zaman >= now() - interval '30 days';

\echo --- Sorgu 2: bir kasanin son 20 hareketi
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM erisim_logu
WHERE kasa_id = 3
ORDER BY zaman DESC
LIMIT 20;

\echo --- Sorgu 3: belirli bir tarih araligindaki loglar
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(DISTINCT ip_adresi) FROM erisim_logu
WHERE zaman BETWEEN now() - interval '10 days' AND now() - interval '5 days';

-- ---------------------------------------------------------------------
-- INDEX'LER
-- ---------------------------------------------------------------------
-- Bilesik index: "kullaniciya gore filtrele + zamana gore sirala" sorgulari icin
CREATE INDEX ix_log_kullanici_zaman ON erisim_logu (kullanici_id, zaman);

-- Bilesik index (azalan): "kasanin son hareketleri" sorgusu, siralamayi index'ten alir
CREATE INDEX ix_log_kasa_zaman ON erisim_logu (kasa_id, zaman DESC);

-- BRIN index: zamana gore dizili buyuk tablolarda cok kucuk ve hizli aralik taramasi
CREATE INDEX ix_log_zaman_brin ON erisim_logu USING brin (zaman);

-- Yabanci anahtar index'leri: JOIN ve ON DELETE kontrolleri icin
CREATE INDEX ix_kasa_sahip_durum  ON kasa (sahip_id, durum);
CREATE INDEX ix_oge_kasa          ON kasa_ogesi (kasa_id);
CREATE INDEX ix_onay_onaylayici   ON onay_adimi (onaylayici_id);

-- Kismi (partial) index: sadece okunmamis bildirimleri indexler, boyutu kucuk kalir
CREATE INDEX ix_bildirim_okunmamis ON bildirim (alici_id) WHERE okundu = FALSE;

-- Kismi index: zamanlayici sadece "bekleyen" tetikleyicileri tarar
CREATE INDEX ix_tetik_bekleyen ON tetikleyici (tetik_tarihi) WHERE durum = 'bekliyor';

ANALYZE;

\echo ======================= SONRA (index var) =======================

\echo --- Sorgu 1: bir kullanicinin son 30 gunluk hareketleri
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*) FROM erisim_logu
WHERE kullanici_id = 5 AND zaman >= now() - interval '30 days';

\echo --- Sorgu 2: bir kasanin son 20 hareketi
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM erisim_logu
WHERE kasa_id = 3
ORDER BY zaman DESC
LIMIT 20;

\echo --- Sorgu 3: belirli bir tarih araligindaki loglar
EXPLAIN (ANALYZE, BUFFERS)
SELECT count(DISTINCT ip_adresi) FROM erisim_logu
WHERE zaman BETWEEN now() - interval '10 days' AND now() - interval '5 days';

\echo --- Index boyutlari (BRIN, B-tree index lere gore cok kucuk)
SELECT indexrelname AS index_adi,
       pg_size_pretty(pg_relation_size(indexrelid)) AS boyut
FROM pg_stat_user_indexes
WHERE relname = 'erisim_logu'
ORDER BY pg_relation_size(indexrelid) DESC;
