# make_inserts.py
# pip install pandas requests python-dateutil

import time, requests, pandas as pd
from dateutil import parser as dp

CSV_PATH = "export_2025_08_12-17_28_05.csv"  # tu archivo
SQL_OUT  = "clientes_inserts_mysql.sql"

TABLE = "clientes"

# Campos que generaremos para la tabla MySQL
# Usamos direccion libre y coordenadas_gps ("lat,lon")
COLUMNS = [
    "nombre", "latitud", "longitud", "coordenadas_gps", "telefono",
    "observaciones", "municipio", "direccion", "created_at"
]

UA = "reverse-geocoder-ulises/1.0 (contacto: example@email.com)"
NOMINATIM_URL = "https://nominatim.openstreetmap.org/reverse"

def esc(v: str) -> str:
    if v is None: return "NULL"
    s = str(v).replace("\\", "\\\\").replace("'", "''").strip()
    return f"'{s}'"

def geocode(lat, lon):
    if pd.isna(lat) or pd.isna(lon):
        return {}
    params = {
        "format": "jsonv2",
        "lat": lat,
        "lon": lon,
        "addressdetails": 1
    }
    r = requests.get(NOMINATIM_URL, params=params, headers={"User-Agent": UA}, timeout=20)
    r.raise_for_status()
    j = r.json()
    addr = j.get("address", {})
    # Normalizamos a tus campos (omitimos estado geográfico)
    return {
        "municipio": addr.get("county") or addr.get("city") or addr.get("town") or addr.get("municipality"),
        "colonia":   addr.get("neighbourhood") or addr.get("suburb") or addr.get("quarter") or addr.get("residential"),
        "calle":     addr.get("road") or addr.get("pedestrian") or addr.get("footway"),
        "numero":    addr.get("house_number")
    }

def build_direccion(geo: dict) -> str:
    """Devuelve 'calle numero, colonia' según disponibilidad."""
    parts = []
    calle = geo.get("calle")
    numero = geo.get("numero")
    colonia = geo.get("colonia")
    if calle and numero:
        parts.append(f"{calle} {numero}")
    elif calle:
        parts.append(calle)
    if colonia:
        parts.append(colonia)
    return ", ".join(parts) if parts else None

def main():
    df = pd.read_csv(CSV_PATH)

    rows_sql = []
    for i, row in df.iterrows():
        nombre = row.get("Title")
        lat    = row.get("Latitude")
        lon    = row.get("Longitude")
        tel    = row.get("Phone number")
        obs    = row.get("Description")
        ts_raw = row.get("Timestamp")

        # Parse timestamp -> 'YYYY-MM-DD HH:MM:SS'
        created_at = None
        if pd.notna(ts_raw):
            try:
                created_at = dp.parse(str(ts_raw)).strftime("%Y-%m-%d %H:%M:%S")
            except Exception:
                created_at = None

        # Reverse geocode (respetar rate limit de Nominatim: 1 req/seg)
        geo = {}
        try:
            geo = geocode(lat, lon)
            time.sleep(1.1)
        except Exception as e:
            geo = {}

        # Construcciones auxiliares para MySQL
        coords = None
        if pd.notna(lat) and pd.notna(lon):
            coords = f"{lat},{lon}"

        direccion = build_direccion(geo)

        values = [
            esc(nombre),
            "NULL" if pd.isna(lat) else str(lat),
            "NULL" if pd.isna(lon) else str(lon),
            esc(coords) if coords else "NULL",
            esc(tel) if pd.notna(tel) else "NULL",
            esc(obs) if pd.notna(obs) else "NULL",
            esc(geo.get("municipio")) if geo.get("municipio") else "NULL",
            esc(direccion) if direccion else "NULL",
            esc(created_at) if created_at else "NOW()"
        ]

        sql = f"INSERT INTO {TABLE} ({', '.join(COLUMNS)}) VALUES ({', '.join(values)});"
        rows_sql.append(sql)

    with open(SQL_OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(rows_sql))

    print(f"Listo: se generaron {len(rows_sql)} INSERTs en {SQL_OUT}")

if __name__ == "__main__":
    main()
