"""yemekhane.bogazici.edu.tr ana sayfasindan gunun menusunu cekip data/menu.json'a yazar.

Sadece Python'un kendi kutuphanelerini kullanir, kurulum gerektirmez.
Menu bulunamazsa hata ile biter; GitHub o zaman e-posta gonderir.
"""
import html
import json
import os
import re
import sys
import urllib.request
from datetime import datetime, timezone, timedelta

KAYNAK = "https://yemekhane.bogazici.edu.tr/tr"
OGUNLER = {"1": "Kahvaltı", "2": "Öğle", "3": "Akşam"}
TR_SAATI = timezone(timedelta(hours=3))


def sayfayi_indir(url):
    istek = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (menu-bot)"})
    with urllib.request.urlopen(istek, timeout=30) as yanit:
        return yanit.read().decode("utf-8", errors="replace")


def temizle(metin):
    return html.unescape(re.sub(r"<[^>]+>", "", metin)).strip()


PARCA = re.compile(
    r'<h3>(?P<kart>.*?)</h3>'
    r'|<span class="meal-time">(?P<saat>.*?)</span>'
    r'|<span class="menu-type">(?P<bolum>.*?)</span>'
    r'|<a href="[^"]*/calendar/[^/"]+/(?P<id>\d+)"[^>]*>(?P<ad>.*?)</a>'
    r'|(?P<kcal>\d+)\s*kcal',
    re.S,
)


def ogunu_ayikla(parca_html):
    kartlar = []
    kart = bolum = son_yemek = None
    for m in PARCA.finditer(parca_html):
        if m.group("kart") is not None:
            kart = {"baslik": temizle(m.group("kart")), "saat": None, "bolumler": []}
            kartlar.append(kart)
            bolum = son_yemek = None
        elif m.group("saat") is not None and kart:
            kart["saat"] = temizle(m.group("saat")).replace("—", "-").replace(" ", "") or None
        elif m.group("bolum") is not None and kart:
            bolum = {"ad": temizle(m.group("bolum")), "yemekler": []}
            kart["bolumler"].append(bolum)
            son_yemek = None
        elif m.group("id") is not None and bolum is not None:
            son_yemek = {"id": int(m.group("id")), "ad": temizle(m.group("ad")), "kcal": None}
            bolum["yemekler"].append(son_yemek)
        elif m.group("kcal") is not None and son_yemek is not None and son_yemek["kcal"] is None:
            son_yemek["kcal"] = int(m.group("kcal"))
    # Bos bolum ve kartlari at
    for k in kartlar:
        k["bolumler"] = [b for b in k["bolumler"] if b["yemekler"]]
    return [k for k in kartlar if k["bolumler"]]


def menuyu_ayikla(sayfa):
    tarih = re.search(r'id="v12MenuDatePicker"[^>]*value="(\d{4}-\d{2}-\d{2})"', sayfa)
    tarih = tarih.group(1) if tarih else datetime.now(TR_SAATI).strftime("%Y-%m-%d")
    izgara = sayfa.find("v12-content-grid")
    if izgara < 0:
        raise SystemExit("Menu alani bulunamadi; yemekhane sitesinin yapisi degismis olabilir.")
    bolumler = re.split(r'(?=<div class="menu-column)', sayfa[izgara:])[1:]
    ogunler = []
    for b in bolumler:
        no = re.search(r'data-meal="(\d)"', b)
        if not no:
            continue
        b = b.split("</section>")[0]
        ogunler.append({"no": int(no.group(1)), "ad": OGUNLER.get(no.group(1), no.group(1)),
                        "kartlar": ogunu_ayikla(b)})
    return {
        "tarih": tarih,
        "cekildi": datetime.now(TR_SAATI).isoformat(timespec="minutes"),
        "kaynak": KAYNAK,
        "ogunler": ogunler,
    }


def main():
    girdi = sys.argv[1] if len(sys.argv) > 1 else None
    sayfa = open(girdi, encoding="utf-8").read() if girdi else sayfayi_indir(KAYNAK)
    menu = menuyu_ayikla(sayfa)
    yemek_sayisi = sum(len(b["yemekler"]) for o in menu["ogunler"] for k in o["kartlar"] for b in k["bolumler"])
    if yemek_sayisi == 0:
        raise SystemExit("Hic yemek bulunamadi; yemekhane sitesinin yapisi degismis olabilir.")

    os.makedirs("data/gecmis", exist_ok=True)
    eski = None
    if os.path.exists("data/menu.json"):
        with open("data/menu.json", encoding="utf-8") as f:
            eski = json.load(f)
    if eski and eski.get("tarih") == menu["tarih"] and eski.get("ogunler") == menu["ogunler"]:
        print(f"{menu['tarih']} menusu degismemis, dosya yazilmadi.")
        return
    metin = json.dumps(menu, ensure_ascii=False, indent=1)
    for yol in ("data/menu.json", f"data/gecmis/{menu['tarih']}.json"):
        with open(yol, "w", encoding="utf-8") as f:
            f.write(metin + "\n")
    print(f"{menu['tarih']}: {yemek_sayisi} yemek yazildi.")


if __name__ == "__main__":
    main()
