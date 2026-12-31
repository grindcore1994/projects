#!/usr/bin/env python3
"""One-shot export of a selected map area using the GdeBenz website API."""

import argparse
import csv
import json
import math
import sys
from datetime import datetime, timezone
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen


SOURCE = "https://gdebenz.ru"
STATION_FIELDS = [
    "source", "fetched_at_utc", "station_id", "name", "brand", "address",
    "latitude", "longitude", "status", "fuels_now", "status_updated_raw",
]
PRICE_FIELDS = STATION_FIELDS + ["fuel", "price_rub", "price_updated_raw", "n_raw"]


def bbox_value(value):
    try:
        south, west, north, east = map(float, value.split(","))
    except ValueError as exc:
        raise argparse.ArgumentTypeError("Формат: юг,запад,север,восток") from exc
    if not (-90 <= south < north <= 90 and -180 <= west < east <= 180):
        raise argparse.ArgumentTypeError("Некорректные границы координат")
    return south, west, north, east


def fetch_stations(bbox):
    query = urlencode(dict(zip(("lat1", "lon1", "lat2", "lon2"), bbox)))
    url = SOURCE + "/api/stations?" + query
    request = Request(url, headers={
        "Accept": "application/json",
        "User-Agent": "GdeBenzAuthorizedExport/0.1",
    })
    with urlopen(request, timeout=30) as response:
        raw = response.read()
        metadata = {
            "requested_url": url,
            "response_url": response.geturl(),
            "http_status": response.status,
        }
    payload = json.loads(raw)
    if isinstance(payload, list):
        stations = payload
    elif isinstance(payload, dict) and isinstance(payload.get("stations"), list):
        if payload.get("fetching") or payload.get("truncated") or payload.get("has_more"):
            raise ValueError("API сообщил о неполной выдаче; уменьшите область и повторите позже")
        stations = payload["stations"]
    else:
        raise ValueError("Неожиданный формат API: ожидался массив станций")
    return stations, raw, metadata


def normalize(stations, bbox, fetched_at):
    south, west, north, east = bbox
    rows, prices, seen = [], [], set()
    for station in stations:
        if not isinstance(station, dict) or station.get("osm_id") in (None, ""):
            raise ValueError("Неожиданный формат станции: нет osm_id")
        station_id = str(station["osm_id"])
        lat, lon = float(station["lat"]), float(station["lon"])
        if not (math.isfinite(lat) and math.isfinite(lon)):
            raise ValueError("Невалидные координаты станции " + station_id)
        # The server can redirect to a larger, rounded map rectangle.
        if not (south <= lat <= north and west <= lon <= east):
            continue
        if station_id in seen:
            continue
        seen.add(station_id)
        row = {
            "source": SOURCE,
            "fetched_at_utc": fetched_at,
            "station_id": station_id,
            "name": station.get("name"),
            "brand": station.get("brand"),
            "address": station.get("addr"),
            "latitude": lat,
            "longitude": lon,
            "status": station.get("status"),
            "fuels_now": station.get("fuels_now", station.get("fuelsNow")),
            "status_updated_raw": station.get("updated", station.get("last_at")),
        }
        rows.append(row)
        current = station.get("prices_now", station.get("pricesNow"))
        if current is None:
            current = {}
        if not isinstance(current, dict):
            raise ValueError("Неожиданный формат цен станции " + station_id)
        for fuel, price in current.items():
            if not isinstance(price, dict):
                raise ValueError("Неожиданный формат цены станции " + station_id)
            amount = price.get("p")
            if amount is None:
                continue
            if isinstance(amount, bool) or not isinstance(amount, (int, float)) or not math.isfinite(amount) or amount <= 0:
                raise ValueError("Невалидная цена станции " + station_id)
            prices.append({
                **row, "fuel": str(fuel), "price_rub": amount,
                "price_updated_raw": price.get("t"), "n_raw": price.get("n"),
            })
    rows.sort(key=lambda row: row["station_id"])
    prices.sort(key=lambda row: (row["station_id"], row["fuel"]))
    return rows, prices


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def csv_value(value):
    # Keep user-supplied station names inert when opened in a spreadsheet.
    if isinstance(value, str) and value.lstrip().startswith(("=", "+", "-", "@")):
        return "'" + value
    return value


def write_csv(path, fields, rows):
    with path.open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=fields, delimiter=";")
        writer.writeheader()
        writer.writerows({k: csv_value(v) for k, v in row.items()} for row in rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bbox", required=True, type=bbox_value,
                        help="юг,запад,север,восток; например 55.70,37.55,55.80,37.65")
    parser.add_argument("--output", type=Path, default=Path("exports"), help="Каталог снимков")
    args = parser.parse_args()
    try:
        stations, raw, metadata = fetch_stations(args.bbox)
        now = datetime.now(timezone.utc)
        fetched_at = now.isoformat()
        rows, prices = normalize(stations, args.bbox, fetched_at)
        snapshot = args.output / now.strftime("%Y%m%dT%H%M%S%fZ")
        snapshot.mkdir(parents=True, exist_ok=False)
        (snapshot / "raw.json").write_bytes(raw)
        write_json(snapshot / "stations.json", rows)
        write_json(snapshot / "prices.json", prices)
        write_csv(snapshot / "stations.csv", STATION_FIELDS, rows)
        write_csv(snapshot / "prices.csv", PRICE_FIELDS, prices)
        write_json(snapshot / "manifest.json", {
            **metadata, "source": SOURCE, "fetched_at_utc": fetched_at,
            "bbox_south_west_north_east": args.bbox,
            "received_stations": len(stations), "exported_stations": len(rows),
            "exported_prices": len(prices),
            "source_timestamp_timezone": "unknown; timestamps preserved verbatim",
            "coverage": "Single map request; completeness for large areas is not verified",
        })
        print(f"АЗС: {len(rows)}; цен: {len(prices)}; получено записей: {len(stations)}")
        print(snapshot.resolve())
    except HTTPError as exc:
        print(f"Ошибка HTTP {exc.code}; повторные запросы не выполнялись.", file=sys.stderr)
        if exc.code == 429:
            print("Retry-After: " + str(exc.headers.get("Retry-After", "не указан")), file=sys.stderr)
        return 1
    except (URLError, TimeoutError, OSError, ValueError, KeyError, TypeError) as exc:
        print(f"Выгрузка не завершена: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
