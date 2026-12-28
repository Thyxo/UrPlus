#!/usr/bin/env python3
"""Laver ios/UrPlus/Resources/cities.txt (by|land|tidszone) til "Vælg en by".
Kræver: pip install babel tzdata. Tidszonernes egne byer kommer fra tzdata med danske navne (CLDR),
resten er listen EXTRA herunder. Navnene er rettet til efter iPhonens liste (skærmoptagelsen)."""
import importlib.resources as r
import pathlib
from babel import Locale

da = Locale.parse("da")
COUNTRY = {"US": "USA", "AE": "Forenede Arabiske Emirater", "PN": "Pitcairnøerne", "MM": "Burma", "CN": "Kina, fastlandet",
           "HK": "Hongkong", "MO": "Macao", "SH": "Skt. Helena, Ascension og Tristan da Cunha", "PS": "", "GS": "South Georgia",
           "CD": "Den Demokratiske Republik Congo", "CG": "Republikken Congo", "GB": "Storbritannien", "VA": "Vatikanstaten"}
CITY = {"Atikokan": "Atikokan", "Gaza": "Gaza", "Port-au-Prince": "Port-au-Prince", "Kolkata": "Kolkata", "Prag": "Prag",
        "St. Johns": "St. John's", "Addis Abeba": "Addis Ababa", "Galápagos": "Galapagosøerne",
        "Rangoon": "Yangon", "Pitcairn": "Adamstown", "St. Helena": "Jamestown", "Cocos": "Bantam Village", "Caymanøerne": "George Town",
        "Cayman": "George Town", "Guyana": "Georgetown", "South Georgia": "Grytviken", "Samoa": "Apia"}
SKIP = {"Antarctica", "Arctic"}
EXTRA = """
US America/New_York: Acton, Albany, Atlanta, Baltimore, Boston, Buffalo, Charlotte, Cincinnati, Cleveland, Columbus, Jacksonville, Miami, Orlando, Philadelphia, Pittsburgh, Raleigh, Richmond, Tampa, Washington D.C., New Salem
US America/Chicago: Austin, Dallas, Des Moines, Green Bay, Houston, Kansas City, Little Rock, Madison, Memphis, Milwaukee, Minneapolis, Nashville, New Orleans, Oklahoma City, Omaha, Saint Paul, San Antonio, St. Louis, Tulsa
US America/Denver: Albuquerque, Colorado Springs, Salt Lake City, Santa Fe
US America/Los_Angeles: Cupertino, Fresno, Las Vegas, Napa, Oakland, Portland, Sacramento, San Diego, San Francisco, San Jose, Seattle
CA America/Toronto: Montreal, Ottawa, Quebec
CA America/Edmonton: Calgary
CA America/Regina: Saskatoon
CA America/Vancouver: Victoria
MX America/Mexico_City: Acapulco, Aguascalientes, Guadalajara, León, Puebla, Querétaro, Veracruz
MX America/Cancun: Playa del Carmen
BR America/Sao_Paulo: Belo Horizonte, Brasília, Curitiba, Florianópolis, Porto Alegre, Rio de Janeiro
CO America/Bogota: Cali, Medellín
CH Europe/Zurich: Basel, Bern, Geneve, Lausanne, Lugano, Naters
DE Europe/Berlin: Bremen, Dortmund, Dresden, Düsseldorf, Essen, Flensborg, Frankfurt, Hamborg, Hannover, Köln, Leipzig, München, Nürnberg, Stuttgart
DK Europe/Copenhagen: Esbjerg, Odense, Aalborg, Aarhus
SE Europe/Stockholm: Göteborg, Malmö, Uppsala
NO Europe/Oslo: Bergen, Stavanger, Tromsø, Trondheim
FI Europe/Helsinki: Tampere, Turku
GB Europe/London: Belfast, Birmingham, Bristol, Cardiff, Edinburgh, Glasgow, Liverpool, Manchester
FR Europe/Paris: Bordeaux, Lille, Lyon, Marseille, Nantes, Nice, Strasbourg, Toulouse
ES Europe/Madrid: Barcelona, Bilbao, Málaga, Sevilla, Valencia
ES Atlantic/Canary: Las Palmas
PT Europe/Lisbon: Porto
IT Europe/Rome: Bari, Bologna, Firenze, Genoa, Milano, Napoli, Palermo, Torino, Venedig
BE Europe/Brussels: Antwerpen, Brugge
NL Europe/Amsterdam: Haag, Rotterdam, Utrecht
PL Europe/Warsaw: Gdańsk, Krakow, Wrocław
AT Europe/Vienna: Graz, Innsbruck, Salzburg
GR Europe/Athens: Thessaloniki
TR Europe/Istanbul: Ankara, Antalya, Izmir
RU Europe/Moscow: Sankt Petersborg
IN Asia/Kolkata: Ahmedabad, Bangalore, Chennai, Hyderabad, Mumbai, New Delhi, Pune
PK Asia/Karachi: Islamabad, Lahore
CN Asia/Shanghai: Beijing, Chengdu, Guangzhou, Nanjing, Shenzhen, Tianjin, Wuhan
JP Asia/Tokyo: Fukuoka, Hiroshima, Kyoto, Nagoya, Osaka, Sapporo, Yokohama
KR Asia/Seoul: Busan
VN Asia/Bangkok: Hanoi
TH Asia/Bangkok: Phuket
ID Asia/Makassar: Denpasar
IL Asia/Jerusalem: Haifa, Tel Aviv
SA Asia/Riyadh: Jeddah, Mekka, Medina
AE Asia/Dubai: Abu Dhabi
KZ Asia/Almaty: Astana
AU Australia/Sydney: Canberra
AU Australia/Brisbane: Cairns
NZ Pacific/Auckland: Christchurch, Wellington
ZA Africa/Johannesburg: Cape Town, Durban, Pretoria
MA Africa/Casablanca: Marrakech, Rabat
EG Africa/Cairo: Alexandria
CI Africa/Abidjan: Yamoussoukro
CM Africa/Douala: Yaounde
NG Africa/Lagos: Abuja
TZ Africa/Dar_es_Salaam: Dodoma
EC America/Guayaquil: Quito
US Pacific/Honolulu: Hilo
"""
rows = {}


def add(city, code, zone):
    city = CITY.get(city, city)
    land = COUNTRY.get(code, da.territories.get(code, code))
    rows.setdefault((city, land), zone)


for line in EXTRA.strip().splitlines():
    head, names = line.split(": ", 1)
    code, zone = head.split(" ")
    for n in names.split(", "):
        add(n, code, zone)
tab = (r.files("tzdata") / "zoneinfo" / "zone.tab").read_text()
for line in tab.splitlines():
    if not line or line[0] == "#":
        continue
    code, _, zone = line.split("\t")[:3]
    if zone.split("/")[0] in SKIP or zone == "America/Coyhaique":  # for ny til ældre iOS
        continue
    city = da.time_zones.get(zone, {}).get("city") or zone.split("/")[-1].replace("_", " ")
    if city.count(",") or "[" in city:
        city = city.split(",")[0]
    add(city, code, zone)

ORDER = "abcdefghijklmnopqrstuvwxyzæøå"
FOLD = str.maketrans("áàâãäçéèêëíìîïñóòôõöúùûüýśłńțș", "aaaaaceeeeiiiinooooouuuuyslnts")


def key(row):
    s = row[0].lower().replace("aa", "å" if row[1] == "Danmark" else "aa").translate(FOLD)
    return [ORDER.find(c) + 1 for c in s]


out = pathlib.Path(__file__).resolve().parent.parent / "ios/UrPlus/Resources/cities.txt"
lines = [f"{c}|{l}|{z}" for (c, l), z in sorted(rows.items(), key=lambda x: key(x[0]))]
out.write_text("\n".join(lines) + "\n", encoding="utf-8")
print(len(lines), "byer")
