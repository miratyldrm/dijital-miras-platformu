# Dijital Miras ve Zaman Kapsülü Emanet Platformu

Veritabanı dersi projesi. Kullanıcıların mesaj, belge ve erişim talimatlarını bir **kasaya** koyduğu; belirlenen tarihte ya da **onay zinciri** tamamlandığında **varislerine** teslim edilmesini sağlayan bir emanet sistemi.

- **Veritabanı:** PostgreSQL 17 (RDBMS)
- **Uygulama:** Python + Flask + psycopg, Bootstrap arayüz

## Bağlantılar

- GitHub: https://github.com/miratyldrm/dijital-miras-platformu
- Trello (iş takibi): https://trello.com/b/kbMqzJyk/dijital-miras-platformu

## ER Diyagramı

Varlık-ilişki diyagramı ve normalizasyon notları: [docs/er_diagram.md](docs/er_diagram.md)

![ER diyagramı](docs/er_diyagram.png)

## Tablolar (10)

`rol`, `kullanici`, `kasa`, `kasa_ogesi`, `kasa_varis`, `tetikleyici`, `onay_adimi`, `teslimat`, `bildirim`, `erisim_logu`

Kasa durum akışı: `taslak → aktif → onay_bekliyor → teslim_edildi` (veya `iptal`)

## Veritabanı nesneleri

| Nesne | Dosya | İçerik |
|---|---|---|
| Tablolar (10) + kısıtlar | `01_schema.sql` | PK/FK, UNIQUE, CHECK, NOT NULL |
| Örnek veri | `02_seed.sql` | 18 kullanıcı, 8 kasa, 200.000 log satırı |
| Index'ler | `03_indexes.sql` | B-tree, BRIN, partial index |
| View (7) | `04_views.sql` | kasa özeti, onay zinciri, teslimat geçmişi, maskeli varis içeriği vb. |
| UDF (3) | `05_functions.sql` | `fn_kasa_teslime_hazir_mi`, `fn_kalan_gun`, `fn_tc_maskele` |
| Stored procedure (3) | `06_procedures.sql` | `sp_varis_ekle`, `sp_onay_ver`, `sp_teslimat_baslat` |
| Roller ve maskeleme | `07_roles.sql` | 4 rol, GRANT, `benim_*` view'ları, maskeli kullanıcı listesi |
| Giriş | `08_giris.sql` | `fn_giris_dogrula`, `vw_varis_adaylari` |

## Yetkilendirme ve maskeleme

Roller: `rol_yonetici`, `rol_sahip`, `rol_varis`, `rol_onaylayici` (hepsi `NOLOGIN`).
Roller tablolara hiç dokunamaz; yalnızca view okur ve procedure çalıştırır (en az yetki ilkesi).
Flask her istekte `SET LOCAL ROLE` ile giriş yapan kullanıcının rolüne düşer ve
`app.kullanici_id` oturum değişkenini ayarlar. Böylece `vw_benim_*` view'ları sadece kişinin
kendi satırlarını döndürür. Yetki kontrolü uygulamada değil **veritabanında** yapılır.
Maskeleme: varis, kasa teslim edilmeden içeriği göremez; TC kimlik numaraları `fn_tc_maskele` ile maskelenir.

## Kurulum

```bash
# 1) Veritabanını oluştur
psql -U postgres -c "CREATE DATABASE dijital_miras ENCODING 'UTF8';"

# 2) SQL dosyalarını SIRAYLA çalıştır
for f in sql/0*.sql; do psql -U postgres -d dijital_miras -f "$f"; done
```

> Not: `07_roles.sql` tekrar çalıştırılırsa yetkiler silinir; ardından `08_giris.sql` da tekrar çalıştırılmalıdır.
> Demo verisini sıfırlamak için `02_seed.sql`'i yeniden çalıştırın, sonra 07 ve 08'i çalıştırın.

```bash
# 3) Flask uygulaması
python -m venv .venv
.venv\Scripts\activate            # Windows
pip install -r requirements.txt
copy .env.example .env             # .env içine postgres şifresini yaz
python app.py                      # http://127.0.0.1:5000
```

### Demo giriş bilgileri (şifre hepsinde `demo123`)

| Rol | E-posta |
|---|---|
| Yönetici | yonetici@miras.com |
| Kasa sahibi | mehmet.demir@miras.com |
| Varis | elif.demir@miras.com |
| Onaylayıcı | gul.sahin@miras.com (kasa 2'de sırası gelen) |

Demo akışı (kasa 2): `elif.demir` içeriği gizli görür → `gul.sahin` onaylar → `yonetici` teslimatı başlatır → `elif.demir` içeriği açık görür.
Onay zinciri sıralıdır: kasa 2'de `murat.ozkan` 1. adımı seed'de zaten onayladı, sıra `gul.sahin`'dedir.

## Performans sonuçları (200.000 satırlık `erisim_logu`)

| Sorgu | Index yok | Index var | Strateji |
|---|---|---|---|
| Kullanıcının son 30 günü | 53,9 ms | 0,28 ms | Bileşik B-tree |
| Kasanın son 20 hareketi | 57,1 ms | 0,04 ms | Bileşik azalan B-tree |
| Tarih aralığı | 51,0 ms | 2,18 ms | BRIN (24 kB, B-tree'ye göre ~250 kat küçük) |

## İlerleme

- [x] Şema, kısıtlar, anahtar stratejisi
- [x] Örnek veri, index'ler, performans ölçümü
- [x] Stored procedure, view, kullanıcı tanımlı fonksiyon
- [x] Roller, yetkilendirme ve maskeleme
- [x] Flask ön yüzü
- [x] Uçtan uca test ve sunum
