"""Dijital Miras Platformu - Flask on yuzu.

Onemli tasarim karari: uygulama tablolari DOGRUDAN okumaz.
Giris yapan kullanicinin rolune gore her istekte:
    SET LOCAL ROLE rol_xxx;            -> veritabani o rolun yetkisine duser
    set_config('app.kullanici_id', id) -> benim_* view'lari sadece kisinin satirini verir
Yani yetki kontrolu uygulamada degil veritabaninda yapilir; kod hata yapsa bile
veritabani izin vermedigi veriyi dondurmez.
"""
import os
import secrets
from contextlib import contextmanager
from functools import wraps

import psycopg
from psycopg import sql
from psycopg.rows import dict_row
from dotenv import load_dotenv
from flask import Flask, flash, redirect, render_template, request, session, url_for

load_dotenv()

app = Flask(__name__)
app.secret_key = os.getenv("SECRET_KEY") or secrets.token_hex(16)

# uygulama rolu -> veritabani rolu (beyaz liste: SET ROLE'a baska isim gidemez)
PG_ROL = {
    "sahip": "rol_sahip",
    "varis": "rol_varis",
    "onaylayici": "rol_onaylayici",
    "yonetici": "rol_yonetici",
}


def baglan():
    return psycopg.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=os.getenv("DB_PORT", "5432"),
        dbname=os.getenv("DB_NAME", "dijital_miras"),
        user=os.getenv("DB_USER", "postgres"),
        password=os.getenv("DB_PASSWORD"),
        row_factory=dict_row,
    )


@contextmanager
def db(rolsuz=False):
    """Bir transaction acar. Hata olursa geri alinir, yoksa commit edilir.
    rolsuz=True sadece giris dogrulama icin; diger her sey role duserek calisir."""
    with baglan() as conn:
        with conn.cursor() as cur:
            if not rolsuz:
                cur.execute(sql.SQL("SET LOCAL ROLE {}").format(sql.Identifier(session["pg_rol"])))
                cur.execute("SELECT set_config('app.kullanici_id', %s, true)", (str(session["kid"]),))
            yield cur


def rol_gerekli(rol):
    def dekor(f):
        @wraps(f)
        def sarmal(*a, **kw):
            if session.get("rol") != rol:
                return redirect(url_for("giris"))
            return f(*a, **kw)
        return sarmal
    return dekor


def hata_mesaji(e):
    return (e.diag.message_primary if getattr(e, "diag", None) else None) or str(e)


def bildirimleri_al(cur):
    cur.execute("SELECT * FROM vw_benim_bildirimlerim ORDER BY olusturma_tarihi DESC")
    return cur.fetchall()


# ----------------------------------------------------------------- giris / cikis
@app.route("/")
def anasayfa():
    if "rol" not in session:
        return redirect(url_for("giris"))
    return redirect(url_for(session["rol"]))


@app.route("/giris", methods=["GET", "POST"])
def giris():
    if request.method == "POST":
        with db(rolsuz=True) as cur:
            cur.execute("SELECT * FROM fn_giris_dogrula(%s, %s)",
                        (request.form["eposta"].strip(), request.form["sifre"]))
            u = cur.fetchone()
        if u:
            session.clear()
            session.update(kid=u["kullanici_id"], ad=u["ad_soyad"],
                           rol=u["rol_adi"], pg_rol=PG_ROL[u["rol_adi"]])
            return redirect(url_for("anasayfa"))
        flash("E-posta veya sifre hatali.", "danger")
    return render_template("giris.html")


@app.route("/cikis")
def cikis():
    session.clear()
    return redirect(url_for("giris"))


# ----------------------------------------------------------------- kasa sahibi
@app.route("/sahip")
@rol_gerekli("sahip")
def sahip():
    with db() as cur:
        cur.execute("SELECT * FROM vw_benim_kasalarim ORDER BY kasa_id")
        kasalar = cur.fetchall()
        cur.execute("SELECT * FROM vw_varis_adaylari ORDER BY ad_soyad")
        adaylar = cur.fetchall()
        bildirimler = bildirimleri_al(cur)
    return render_template("sahip.html", kasalar=kasalar, adaylar=adaylar, bildirimler=bildirimler)


@app.post("/sahip/varis-ekle")
@rol_gerekli("sahip")
def varis_ekle():
    try:
        kasa_id = int(request.form["kasa_id"])
        varis_id = int(request.form["varis_id"])
        yakinlik = request.form.get("yakinlik", "").strip() or None
        with db() as cur:
            # procedure kimlik dogrulamaz, bu yuzden "kasa benim mi?" kontrolu burada
            cur.execute("SELECT 1 FROM vw_benim_kasalarim WHERE kasa_id = %s", (kasa_id,))
            if not cur.fetchone():
                flash("Bu kasa size ait degil.", "danger")
                return redirect(url_for("sahip"))
            cur.execute("CALL sp_varis_ekle(%s::int, %s::int, %s)", (kasa_id, varis_id, yakinlik))
        flash("Varis eklendi.", "success")
    except (psycopg.Error, ValueError) as e:
        flash(hata_mesaji(e), "danger")
    return redirect(url_for("sahip"))


# ----------------------------------------------------------------- varis
@app.route("/varis")
@rol_gerekli("varis")
def varis():
    with db() as cur:
        cur.execute("SELECT * FROM vw_benim_varis_icerigim ORDER BY kasa_id, oge_id")
        icerik = cur.fetchall()
        bildirimler = bildirimleri_al(cur)
    return render_template("varis.html", icerik=icerik, bildirimler=bildirimler)


# ----------------------------------------------------------------- onaylayici
@app.route("/onaylayici")
@rol_gerekli("onaylayici")
def onaylayici():
    with db() as cur:
        cur.execute("SELECT * FROM vw_benim_onaylarim ORDER BY kasa_id")
        onaylar = cur.fetchall()
        bildirimler = bildirimleri_al(cur)
    return render_template("onaylayici.html", onaylar=onaylar, bildirimler=bildirimler)


@app.post("/onaylayici/karar")
@rol_gerekli("onaylayici")
def onay_karar():
    try:
        with db() as cur:
            # onaylayici kimligi formdan degil oturumdan alinir (taklit edilemesin)
            cur.execute("CALL sp_onay_ver(%s::int, %s::int, %s)",
                        (int(request.form["kasa_id"]), session["kid"], request.form["karar"]))
        flash("Kararin kaydedildi.", "success")
    except (psycopg.Error, ValueError) as e:
        flash(hata_mesaji(e), "danger")
    return redirect(url_for("onaylayici"))


# ----------------------------------------------------------------- yonetici
@app.route("/yonetici")
@rol_gerekli("yonetici")
def yonetici():
    with db() as cur:
        cur.execute("SELECT o.*, fn_kasa_teslime_hazir_mi(o.kasa_id) AS hazir "
                    "FROM vw_kasa_ozet o ORDER BY o.kasa_id")
        kasalar = cur.fetchall()
        cur.execute("SELECT * FROM vw_onay_zinciri_durumu ORDER BY kasa_id")
        zincirler = cur.fetchall()
        cur.execute("SELECT * FROM vw_yaklasan_teslimatlar")
        yaklasan = cur.fetchall()
        cur.execute("SELECT * FROM vw_teslimat_gecmisi ORDER BY teslim_zamani DESC")
        teslimatlar = cur.fetchall()
        cur.execute("SELECT * FROM vw_kullanici_listesi_maskeli ORDER BY kullanici_id")
        kullanicilar = cur.fetchall()
        cur.execute("SELECT * FROM vw_kullanici_aktivite ORDER BY islem_sayisi DESC")
        aktivite = cur.fetchall()
    return render_template("yonetici.html", kasalar=kasalar, zincirler=zincirler,
                           yaklasan=yaklasan, teslimatlar=teslimatlar,
                           kullanicilar=kullanicilar, aktivite=aktivite)


@app.post("/yonetici/teslimat")
@rol_gerekli("yonetici")
def teslimat_baslat():
    try:
        with db() as cur:
            cur.execute("CALL sp_teslimat_baslat(%s::int)", (int(request.form["kasa_id"]),))
        flash("Teslimat baslatildi.", "success")
    except (psycopg.Error, ValueError) as e:
        flash(hata_mesaji(e), "danger")
    return redirect(url_for("yonetici"))


if __name__ == "__main__":
    app.run(debug=True)
