# Dijital Miras ve Zaman Kapsülü Emanet Platformu

Veritabanı dersi projesi. Kullanıcıların mesaj, belge ve erişim talimatlarını bir **kasaya** koyduğu; belirlenen tarihte ya da **onay zinciri** tamamlandığında **varislerine** teslim edilmesini sağlayan bir emanet sistemi.

- **Veritabanı:** PostgreSQL 17 (RDBMS)
- **Uygulama:** Python + Flask (geliştirme aşamasında)

## Bağlantılar

- GitHub: https://github.com/miratyldrm/dijital-miras-platformu
- Trello (iş takibi): https://trello.com/b/kbMqzJyk/dijital-miras-platformu

## ER Diyagramı

Varlık-ilişki diyagramı ve normalizasyon notları: [docs/er_diagram.md](docs/er_diagram.md)

## Tablolar (10)

`rol`, `kullanici`, `kasa`, `kasa_ogesi`, `kasa_varis`, `tetikleyici`, `onay_adimi`, `teslimat`, `bildirim`, `erisim_logu`

Kasa durum akışı: `taslak → aktif → onay_bekliyor → teslim_edildi` (veya `iptal`)

## Kurulum

```bash
# 1) Veritabanını oluştur
psql -U postgres -c "CREATE DATABASE dijital_miras ENCODING 'UTF8';"

# 2) Sırayla çalıştır
psql -U postgres -d dijital_miras -f sql/01_schema.sql    # tablolar ve kısıtlar
psql -U postgres -d dijital_miras -f sql/02_seed.sql      # örnek veri (şifre: demo123)
psql -U postgres -d dijital_miras -f sql/03_indexes.sql   # index'ler ve performans ölçümü
```

## Performans sonuçları (200.000 satırlık `erisim_logu`)

| Sorgu | Index yok | Index var | Strateji |
|---|---|---|---|
| Kullanıcının son 30 günü | 53,9 ms | 0,28 ms | Bileşik B-tree |
| Kasanın son 20 hareketi | 57,1 ms | 0,04 ms | Bileşik azalan B-tree |
| Tarih aralığı | 51,0 ms | 2,18 ms | BRIN (24 kB, B-tree'ye göre ~250 kat küçük) |

## İlerleme

- [x] Şema, kısıtlar, anahtar stratejisi
- [x] Örnek veri, index'ler, performans ölçümü
- [ ] Stored procedure, view, kullanıcı tanımlı fonksiyon
- [ ] Roller, yetkilendirme ve maskeleme
- [ ] Flask ön yüzü
