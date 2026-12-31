#!/usr/bin/env python3
"""Полный бак РФ — local-first web app and Telegram bot backend."""

from __future__ import annotations

import hashlib
import html
import hmac
import base64
import json
import os
import secrets
import math
import re
import threading
import time
from concurrent.futures import ThreadPoolExecutor
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from http import cookies
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from zoneinfo import ZoneInfo

from storage import connect, init_db as storage_init_db

ROOT = Path(__file__).parent
STATIC = ROOT / "static"
BASE_URL = os.getenv("BASE_URL", "http://127.0.0.1:8080")
BOT_USERNAME = os.getenv("BOT_USERNAME", "PolnyBakRF_bot")
PAYMENT_MODE = os.getenv("PAYMENT_MODE", "mock")
TELEGRAM_BOT_TOKEN = os.getenv("TELEGRAM_BOT_TOKEN", "")
TELEGRAM_WEBHOOK_SECRET = os.getenv("TELEGRAM_WEBHOOK_SECRET", "")
CRON_SECRET = os.getenv("CRON_SECRET", "")
PAYMENT_WEBHOOK_SECRET = os.getenv("PAYMENT_WEBHOOK_SECRET", "")
LAVA_API_KEY = os.getenv("LAVA_API_KEY", "")
LAVA_OFFER_ID = os.getenv("LAVA_OFFER_ID", "")
LAVA_WEBHOOK_SECRET = os.getenv("LAVA_WEBHOOK_SECRET", "")
LAVA_API_URL = os.getenv("LAVA_API_URL", "https://gate.lava.top").rstrip("/")
GEOCODER_CONTACT = os.getenv("GEOCODER_CONTACT", "")
FREQUENCY_SECONDS = {"сразу": 300, "раз в час": 3600, "дважды в день": 43200}
_station_cache = {}
_station_cache_lock = threading.Lock()
_comment_cache = {}
_comment_cache_lock = threading.Lock()
_geocode_request_lock = threading.Lock()
PLANS = {
    "day": {"title": "24 часа", "price": 99, "seconds": 86400},
    "week": {"title": "7 дней", "price": 199, "seconds": 604800},
    "month": {"title": "30 дней", "price": 399, "seconds": 2592000},
}

PUBLIC_PAGES = {
    "/": ("Полный бак — найдём топливо без очередей", "Карта АЗС с отметками водителей о топливе и очередях. Проверьте ситуацию рядом и выберите маршрут."),
    "/privacy": ("Политика конфиденциальности — Полный бак", "Какие данные нужны карте, анонимному профилю, чату, уведомлениям и оплате в сервисе Полный бак."),
    "/terms": ("Условия использования — Полный бак", "Правила работы карты АЗС, пользовательских отметок, чата и платного доступа в сервисе Полный бак."),
    "/faq": ("Частые вопросы — Полный бак", "Ответы о поиске топлива, геопозиции, актуальности отметок и анонимном профиле."),
}
APP_PAGES = {"/account", "/bot", "/notify", "/chat", "/advertise"}


def site_origin():
    """One configured origin for canonical and sitemap; never infer it from Host."""
    candidate = os.getenv("SITE_URL") or BASE_URL
    parsed = urllib.parse.urlsplit(candidate)
    if parsed.scheme not in ("http", "https") or not parsed.netloc or parsed.username or parsed.password:
        return None
    return f"{parsed.scheme}://{parsed.netloc}".rstrip("/")


def analytics_config():
    script = os.getenv("ANALYTICS_SCRIPT_URL", "").strip()
    domain = os.getenv("ANALYTICS_DOMAIN", "").strip()
    parsed = urllib.parse.urlsplit(script)
    if parsed.scheme != "https" or not parsed.netloc or parsed.username or parsed.password or not domain:
        return None
    return script, domain, f"https://{parsed.netloc}"


def page_html(path):
    page = (STATIC / "react/index.html").read_text(encoding="utf-8")
    title, description = PUBLIC_PAGES.get(path, ("Полный бак", "Карта АЗС и сведения о топливе."))
    page = re.sub(r"<title>.*?</title>", f"<title>{html.escape(title)}</title>", page, count=1, flags=re.S)
    origin = site_origin()
    canonical = f"{origin}{path}" if origin and path in PUBLIC_PAGES else None
    meta = [f'<meta name="description" content="{html.escape(description, quote=True)}" />']
    if origin:
        meta.append(f'<meta name="pb-site-origin" content="{html.escape(origin, quote=True)}" />')
    if canonical:
        meta.extend((
            f'<link rel="canonical" href="{html.escape(canonical, quote=True)}" />',
            f'<meta property="og:url" content="{html.escape(canonical, quote=True)}" />',
        ))
    if path in PUBLIC_PAGES:
        meta.extend((
            '<meta property="og:type" content="website" />',
            f'<meta property="og:title" content="{html.escape(title, quote=True)}" />',
            f'<meta property="og:description" content="{html.escape(description, quote=True)}" />',
            '<meta name="twitter:card" content="summary_large_image" />',
            f'<meta name="twitter:title" content="{html.escape(title, quote=True)}" />',
            f'<meta name="twitter:description" content="{html.escape(description, quote=True)}" />',
        ))
        # TODO: supply an approved 1200x630 preview and set SOCIAL_IMAGE_URL.
        image = os.getenv("SOCIAL_IMAGE_URL", "").strip()
        parsed_image = urllib.parse.urlsplit(image)
        if parsed_image.scheme == "https" and parsed_image.netloc and not parsed_image.username and not parsed_image.password:
            safe_image = html.escape(image, quote=True)
            meta.extend((f'<meta property="og:image" content="{safe_image}" />', '<meta property="og:image:width" content="1200" />', '<meta property="og:image:height" content="630" />', f'<meta name="twitter:image" content="{safe_image}" />'))
    else:
        meta.append('<meta name="robots" content="noindex,follow" />')
    analytics = analytics_config()
    if analytics:
        meta.extend((f'<meta name="pb-analytics-script" content="{html.escape(analytics[0], quote=True)}" />', f'<meta name="pb-analytics-domain" content="{html.escape(analytics[1], quote=True)}" />'))
    return page.replace("</head>", "    " + "\n    ".join(meta) + "\n  </head>", 1).encode("utf-8")


def now() -> int:
    return int(time.time())


def init_db():
    storage_init_db(now())


def station_fallback():
    return [
      {"osm_id":"demo-1","name":"Орбита","brand":"Роснефть","lat":55.751,"lon":37.618,"addr":"Моховая улица, 12","status":"yes","fuels_now":"92,95,ДТ","updated":"8 минут назад","prices_now":{"92":{"p":65.2,"t":"сегодня, 07:40"},"95":{"p":71.9,"t":"сегодня, 07:40"},"ДТ":{"p":80.4,"t":"сегодня, 07:40"}}},
      {"osm_id":"demo-2","name":"Садовое кольцо","brand":"Лукойл","lat":55.746,"lon":37.602,"addr":"Смоленский бульвар, 4","status":"queue","fuels_now":"95,100,ДТ","updated":"14 минут назад","prices_now":{"95":{"p":73.1,"t":"сегодня, 07:25"},"100":{"p":99.4,"t":"вчера, 21:10"}}},
      {"osm_id":"demo-3","name":"Таганская","brand":"Газпромнефть","lat":55.738,"lon":37.653,"addr":"Нижегородская улица, 2","status":"low","fuels_now":"92,95","updated":"21 минуту назад","prices_now":{"92":{"p":64.8,"t":"сегодня, 07:19"},"95":{"p":71.2,"t":"сегодня, 07:19"}}},
      {"osm_id":"demo-4","name":"Северная","brand":"Татнефть","lat":55.773,"lon":37.625,"addr":"Олимпийский проспект, 16","status":"no","fuels_now":"","updated":"32 минуты назад","prices_now":{}},
      {"osm_id":"demo-5","name":"Хамовники","brand":"Нефтьмагистраль","lat":55.726,"lon":37.574,"addr":"Лужнецкая набережная, 10","status":None,"fuels_now":"","updated":"давно не обновляли","prices_now":{"95":{"p":70.7,"t":"3 дня назад"}}},
    ]


def enrich_station(item):
    """Normalize community records without inventing queue or freshness data."""
    public_fields = ("osm_id", "id", "name", "brand", "addr", "lat", "lon", "status", "fuels_now", "updated", "prices_now")
    station = {key: item[key] for key in public_fields if key in item}
    identity = str(station.get("osm_id") or station.get("id") or f'{station.get("lat")}:{station.get("lon")}')
    station["osm_id"] = identity
    station["status"] = station.get("status") if station.get("status") in ("yes", "queue", "low", "no") else "none"
    station["updated"] = str(station.get("updated") or "по последним отметкам")
    status = station["status"]
    if status == "queue":
        queue_level, queue_minutes, risk = 3, None, "queue"
        station["situation_summary"] = "Водители отмечают очередь. Время и размер уточняйте по отметкам."
    elif status == "low":
        queue_level, queue_minutes, risk = 2, None, "ending"
        station["situation_summary"] = "По последним отметкам топливо заканчивается."
    elif status == "no":
        queue_level, queue_minutes, risk = 0, None, "out"
        station["situation_summary"] = "Последние отметки сообщают, что топлива нет."
    elif status == "yes":
        queue_level, queue_minutes, risk = 0, None, "available"
        station["situation_summary"] = "Водители подтверждают наличие топлива."
    else:
        queue_level, queue_minutes, risk = 0, None, "unknown"
        station["situation_summary"] = "Ожидаем новую отметку водителя."
    station["queue_level"] = queue_level
    station["queue_state"] = "reported" if status == "queue" else "unknown"
    station["queue_range"] = None
    station["queue_reported_at"] = None
    station["queue_minutes"] = queue_minutes
    station["queue_label"] = {"queue":"очередь по отметкам","low":"топливо заканчивается","no":"топлива нет","yes":"наличие по отметкам"}.get(status,"нет оценки")
    station["signal"] = risk
    station["pulse"] = risk in ("ending", "delivery", "out")
    station["summary_kind"] = "Сводка текущей ситуации"
    return station


def queue_evidence(comments):
    """Use explicit, recent queue reports; fuel availability alone cannot clear a queue."""
    reports = []
    for item in comments:
        try:
            stamp = datetime.fromisoformat(str(item.get("created_at") or "").replace("Z", "+00:00"))
            if stamp.tzinfo is None:
                stamp = stamp.replace(tzinfo=timezone.utc)
            age = now() - stamp.timestamp()
        except ValueError:
            continue
        if not (-300 <= age <= 3 * 3600):
            continue
        detail = str(item.get("detail") or "").casefold()
        if re.search(r"без очереди|очереди нет|нет очереди|очередь\s*0\b", detail):
            state = "clear"
        elif item.get("status") == "queue" or re.search(r"очеред[ьиью]", detail):
            state = "reported"
        else:
            continue
        match = re.search(r"очеред[ьиью]\s*(?:≈|~)?\s*(\d+)(?:\s*[–—-]\s*(\d+))?\s*маш", detail)
        span = [int(match.group(1)), int(match.group(2) or match.group(1))] if match else None
        reports.append((stamp.timestamp(), state, span, item.get("created_at")))
    if not reports:
        return None
    _, state, span, updated = max(reports, key=lambda report: report[0])
    return {"queue_state":state,"queue_range":span if state == "reported" else None,"queue_reported_at":updated}


def add_recent_queue_reports(stations, bbox=None):
    if bbox:
        south, west, north, east = bbox
        if north - south > 0.15 or east - west > 0.25:
            return
        center_lat, center_lon = (south + north) / 2, (west + east) / 2
        stations = sorted(stations, key=lambda station: distance_km(center_lat, center_lon, station["lat"], station["lon"]))[:8]
    def check(station):
        try:
            return queue_evidence(fetch_station_comments(station["osm_id"], timeout=2)["comments"])
        except (RuntimeError, KeyError, TypeError):
            return None
    with ThreadPoolExecutor(max_workers=8) as executor:
        for station, evidence in zip(stations, executor.map(check, stations)):
            if evidence:
                station.update(evidence)
                if evidence["queue_state"] == "reported":
                    station["queue_label"] = "очередь по свежей отметке водителя"
                    station["signal"] = "queue"
                else:
                    station["queue_label"] = "по свежей отметке очереди нет"
                    if station["status"] == "queue":
                        station["signal"] = "unknown"


def parse_bbox(params):
    try:
        south = max(-85.0, float(params.get("south", [55.70])[0]))
        west = max(-180.0, float(params.get("west", [37.55])[0]))
        north = min(85.0, float(params.get("north", [55.80])[0]))
        east = min(180.0, float(params.get("east", [37.68])[0]))
    except (TypeError, ValueError):
        raise ValueError("invalid_bbox")
    if south >= north or west >= east:
        raise ValueError("invalid_bbox")
    if north - south > 3 or east - west > 5:
        raise ValueError("zoom_in")
    return south, west, north, east


def distance_km(lat1, lon1, lat2, lon2):
    a, b = math.radians(float(lat1)), math.radians(float(lat2))
    delta_lat, delta_lon = b - a, math.radians(float(lon2) - float(lon1))
    return 12742 * math.asin(min(1, math.sqrt(math.sin(delta_lat / 2) ** 2 + math.cos(a) * math.cos(b) * math.sin(delta_lon / 2) ** 2)))


def recommend_stations(lat, lon, fuel):
    """Rank nearby confirmed options without claiming live road travel times."""
    latitude_span = 0.18
    longitude_span = min(0.3, latitude_span / max(0.35, math.cos(math.radians(lat))))
    stations, _ = fetch_stations((max(-85, lat-latitude_span), max(-180, lon-longitude_span), min(85, lat+latitude_span), min(180, lon+longitude_span)))
    candidates = []
    for station in stations:
        status = station.get("status")
        if status not in ("yes", "queue", "low"):
            continue
        available = {part.strip() for part in str(station.get("fuels_now") or "").split(",")}
        if fuel not in available:
            continue
        try:
            distance = distance_km(lat, lon, station["lat"], station["lon"])
        except (ValueError, KeyError, TypeError):
            continue
        if distance > 30:
            continue
        candidates.append((distance, station))
    candidates.sort(key=lambda item: item[0])
    checked = [station for _, station in candidates[:12]]
    add_recent_queue_reports(checked)
    ranked = []
    for distance, station in candidates[:12]:
        status = station["status"]
        queue_state = station.get("queue_state", "unknown")
        queue = queue_state != "clear" and (queue_state == "reported" or status == "queue")
        penalty = 9 if queue else 14 if status == "low" else 0
        reason = "Водители сообщают об очереди" if queue else "Топливо есть, свежей отметки об очереди нет" if queue_state == "clear" else "Топливо отмечено как доступное; очередь уточняется"
        ranked.append((distance + penalty, distance, {"station_id": station["osm_id"], "brand": station.get("brand") or station.get("name") or "АЗС", "name": station.get("name") or station.get("brand") or "АЗС", "address": station.get("addr") or "Адрес уточняется", "lat": station["lat"], "lon": station["lon"], "distance_km": round(distance, 1), "status": status, "queue_state": queue_state, "fuel": fuel, "reason": reason}))
    ranked.sort(key=lambda item: (item[0], item[1]))
    return [item[2] for item in ranked[:3]]


def valid_chat_city(value):
    city = " ".join(str(value or "").split())[:60]
    return city if 2 <= len(city) <= 60 and all(ch.isalpha() or ch in " -" for ch in city) else None


def recovery_code():
    raw = "PB" + base64.b32encode(secrets.token_bytes(20)).decode().rstrip("=")
    return "-".join([raw[:2]] + [raw[index:index + 4] for index in range(2, len(raw), 4)])


def recovery_hash(value):
    raw = re.sub(r"[\s-]", "", str(value or "")).upper()
    if not re.fullmatch(r"PB[A-Z2-7]{32}", raw):
        return None
    return hashlib.sha256(raw.encode()).hexdigest()


def fetch_stations(bbox=None):
    south, west, north, east = bbox or (55.70, 37.55, 55.80, 37.68)
    cache_key = ":".join(f"{value:.3f}" for value in (south, west, north, east))
    with _station_cache_lock:
        cached = _station_cache.get(cache_key)
        if cached and cached[0] > now():
            return cached[1], "live-cache"
    query = urllib.parse.urlencode({"lat1": south, "lon1": west, "lat2": north, "lon2": east})
    url = f"https://gdebenz.ru/api/stations?{query}"
    try:
        req = urllib.request.Request(url, headers={"Accept":"application/json","User-Agent":"PolnyBakRF/0.2 authorized integration"})
        with urllib.request.urlopen(req, timeout=4) as response:
            data = json.load(response)
        if isinstance(data, list):
            items = [enrich_station(item) for item in data if south <= float(item.get("lat", 999)) <= north and west <= float(item.get("lon", 999)) <= east]
            add_recent_queue_reports(items, (south, west, north, east))
            with _station_cache_lock:
                _station_cache[cache_key] = (now() + 30, items)
            return items, "live"
    except Exception:
        pass
    return [], "unavailable"


def fetch_station_comments(station_id, timeout=5):
    with _comment_cache_lock:
        cached = _comment_cache.get(station_id)
        if cached and cached[0] > now():
            return cached[1]
    url = f"https://gdebenz.ru/api/comments/{urllib.parse.quote(station_id, safe='')}/recent?limit=12"
    request = urllib.request.Request(url, headers={"Accept":"application/json","User-Agent":"PolnyBakRF/0.3 authorized integration"})
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            raw = json.load(response)
    except Exception as exc:
        raise RuntimeError("comments_unavailable") from exc
    comments = []
    for item in raw if isinstance(raw, list) else []:
        status = str(item.get("status") or "")
        if status not in ("yes", "queue", "low", "no"):
            continue
        comments.append({"status":status,"detail":str(item.get("detail") or "Свежая отметка водителя")[:280],"created_at":str(item.get("created_at") or "")[:32],"on_site":bool(item.get("on_site")),"reliable":bool(item.get("author_reliable") or item.get("svc"))})
    counts = {status: sum(1 for item in comments if item["status"] == status) for status in ("yes", "queue", "low", "no")}
    counts["queue"] = sum(1 for item in comments if item["status"] == "queue" or (re.search(r"очеред[ьиью]", item["detail"], re.I) and not re.search(r"без очереди|очереди нет|нет очереди|очередь\s*0\b", item["detail"], re.I)))
    evidence = queue_evidence(comments)
    if comments:
        latest = comments[0]
        if evidence and evidence["queue_state"] == "reported":
            queue_comment = next((item for item in comments if item["created_at"] == evidence["queue_reported_at"]), None)
            summary = f"Свежая отметка об очереди: {queue_comment['detail'] if queue_comment else 'водители сообщают об очереди'}. Наличие топлива оценивается отдельно."
        elif counts["queue"]:
            summary = f"В последних {len(comments)} отметках очередь упомянули {counts['queue']} раз. Последняя ситуация: {latest['detail']}."
        elif latest["status"] == "no": summary = f"Последняя отметка сообщает, что топлива нет: {latest['detail']}."
        elif latest["status"] == "low": summary = f"По последней отметке топливо заканчивается: {latest['detail']}."
        else: summary = f"Последние водители подтверждают наличие топлива. Свежая отметка: {latest['detail']}."
    else:
        summary = "Текущий статус получен с карты, новые текстовые отметки ещё загружаются."
    queue_ranges = []
    for item in comments:
        match = re.search(r"очередь\s*(?:≈|~)?\s*(\d+)(?:\s*[–—-]\s*(\d+))?\s*маш", item["detail"], re.I)
        if match:
            queue_ranges.append([int(match.group(1)), int(match.group(2) or match.group(1))])
    latest_status = comments[0]["status"] if comments else "none"
    earlier = [item["status"] for item in comments[1:5]]
    if latest_status == "yes" and any(status in ("no", "low") for status in earlier):
        prediction = {"kind":"delivery","title":"Ранний сигнал: топливо появилось","text":"Свежая отметка сменила дефицит на наличие. Сейчас шанс успеть до роста очереди выше обычного.","confidence":"средняя"}
    elif latest_status == "low":
        prediction = {"kind":"ending","title":"Риск скорого дефицита","text":"Последняя отметка сообщает о малом остатке. Вероятность ухудшения ситуации повышена.","confidence":"средняя"}
    elif len(queue_ranges) >= 2:
        avg = round(sum((low + high) / 2 for low, high in queue_ranges[:3]) / min(3, len(queue_ranges)))
        prediction = {"kind":"queue","title":"Очередь держится","text":f"Несколько свежих сообщений подтверждают очередь, ориентир — около {avg} машин. Это оценка по сообщениям водителей, а не спутниковые данные.","confidence":"выше средней"}
    elif latest_status == "queue":
        prediction = {"kind":"queue","title":"Есть ранний сигнал очереди","text":"Очередь подтверждена свежей отметкой. Данных для оценки её динамики пока недостаточно.","confidence":"низкая"}
    else:
        prediction = {"kind":"stable","title":"Ситуация выглядит стабильной","text":"Свежие сообщения не показывают резкого ухудшения. Продолжаем следить за изменениями.","confidence":"средняя"}
    result = {"comments":comments[:8],"summary":summary,"counts":counts,"queue_ranges":queue_ranges[:3],"queue_evidence":evidence,"prediction":prediction}
    with _comment_cache_lock:
        _comment_cache[station_id] = (now() + 90, result)
    return result


def geocode(query):
    normalized = " ".join(query.casefold().split())
    with connect() as db:
        row = db.execute("SELECT result,fetched_at FROM geocode_cache WHERE query=?", (normalized,)).fetchone()
        if row and row["fetched_at"] > now() - 30 * 86400:
            return json.loads(row["result"]), True
    with connect() as db:
        db.execute("INSERT INTO rate_limits(key,next_allowed_at) VALUES('nominatim',0) ON CONFLICT(key) DO NOTHING")
        slot = db.execute("UPDATE rate_limits SET next_allowed_at=CASE WHEN next_allowed_at>? THEN next_allowed_at+2 ELSE ? END WHERE key='nominatim' RETURNING next_allowed_at", (now(), now()+2)).fetchone()
    delay = slot["next_allowed_at"] - 2 - time.time()
    if delay > 0:
        time.sleep(delay)
    with _geocode_request_lock:
        params = {"q": query, "format": "jsonv2", "limit": 5, "countrycodes": "ru", "addressdetails": 1}
        if GEOCODER_CONTACT:
            params["email"] = GEOCODER_CONTACT
        request = urllib.request.Request(
            "https://nominatim.openstreetmap.org/search?" + urllib.parse.urlencode(params),
            headers={"Accept": "application/json", "User-Agent": f"PolnyBakRF/0.2 ({GEOCODER_CONTACT or BASE_URL})"},
        )
        try:
            with urllib.request.urlopen(request, timeout=8) as response:
                raw = json.load(response)
        except urllib.error.HTTPError as exc:
            raise RuntimeError("geocoder_rate_limited" if exc.code == 429 else "geocoder_unavailable") from exc
    result = [{"lat": float(x["lat"]), "lon": float(x["lon"]), "label": x.get("display_name", query), "type": x.get("type", "")} for x in raw[:5]]
    with connect() as db:
        db.execute("INSERT INTO geocode_cache(query,result,fetched_at) VALUES(?,?,?) ON CONFLICT(query) DO UPDATE SET result=excluded.result,fetched_at=excluded.fetched_at", (normalized, json.dumps(result, ensure_ascii=False), now()))
    return result, False


def telegram_send(chat_id, reply):
    if not TELEGRAM_BOT_TOKEN:
        return False
    buttons = reply.get("buttons") or []
    payload = {"chat_id": chat_id, "text": reply["text"]}
    if buttons:
        if any(isinstance(button, dict) for button in buttons):
            payload["reply_markup"] = {"inline_keyboard": [[button] for button in buttons if isinstance(button, dict)]}
        else:
            payload["reply_markup"] = {"keyboard": [[label] for label in buttons], "resize_keyboard": True}
    request = urllib.request.Request(
        f"https://api.telegram.org/bot{TELEGRAM_BOT_TOKEN}/sendMessage",
        data=json.dumps(payload, ensure_ascii=False).encode(),
        headers={"Content-Type": "application/json"}, method="POST")
    with urllib.request.urlopen(request, timeout=8) as response:
        return response.status == 200


def get_session(handler):
    jar = cookies.SimpleCookie(handler.headers.get("Cookie"))
    sid = jar.get("pb_session")
    sid = sid.value if sid else ""
    with connect() as db:
        row = db.execute("SELECT * FROM sessions WHERE id=?", (sid,)).fetchone() if sid else None
        if not row:
            sid = secrets.token_urlsafe(24)
            db.execute("INSERT INTO sessions(id,created_at,account_id) VALUES(?,?,?)", (sid, now(), sid))
            row = db.execute("SELECT * FROM sessions WHERE id=?", (sid,)).fetchone()
            handler._new_sid = sid
        elif not row["account_id"]:
            db.execute("UPDATE sessions SET account_id=? WHERE id=?", (sid, sid))
            row = db.execute("SELECT * FROM sessions WHERE id=?", (sid,)).fetchone()
        session = dict(row)
        account = db.execute("SELECT MAX(access_until) AS access_until FROM sessions WHERE account_id=?", (session["account_id"],)).fetchone()
        session["access_until"] = account["access_until"] or 0
    return session


def activate_payment(db, payment):
    if payment["status"] == "refunded":
        return
    session = db.execute("SELECT account_id FROM sessions WHERE id=?", (payment["session_id"],)).fetchone()
    account = db.execute("SELECT MAX(access_until) AS access_until FROM sessions WHERE account_id=?", (session["account_id"],)).fetchone()
    end = max(now(), account["access_until"] or 0) + PLANS[payment["plan"]]["seconds"]
    db.execute("UPDATE payments SET status='succeeded' WHERE id=?", (payment["id"],))
    db.execute("UPDATE sessions SET access_until=?, autopay=? WHERE id=?", (end, payment["recurring"], payment["session_id"]))
    db.execute("UPDATE subscriptions SET access_until=?, autopay=?, updated_at=? WHERE session_id=?", (end, payment["recurring"], now(), payment["session_id"]))


def revoke_payment(db, payment):
    db.execute("UPDATE payments SET status='refunded',refunded_at=? WHERE id=?", (now(), payment["id"]))
    db.execute("UPDATE sessions SET access_until=0,autopay=0 WHERE id=?", (payment["session_id"],))
    db.execute("UPDATE subscriptions SET access_until=0,autopay=0,updated_at=? WHERE session_id=?", (now(), payment["session_id"]))


def lava_request(path, method="GET", payload=None):
    if not LAVA_API_KEY:
        raise RuntimeError("lava_api_key_missing")
    body = json.dumps(payload).encode() if payload is not None else None
    request = urllib.request.Request(
        f"{LAVA_API_URL}{path}", data=body, method=method,
        headers={"X-Api-Key": LAVA_API_KEY, "Accept": "application/json", "Content-Type": "application/json", "User-Agent": "PolnyBakRF/0.3"},
    )
    try:
        with urllib.request.urlopen(request, timeout=12) as response:
            return json.load(response)
    except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError, ValueError) as exc:
        raise RuntimeError("lava_request_failed") from exc


def create_lava_invoice(payment, email):
    if not LAVA_OFFER_ID:
        raise RuntimeError("lava_offer_missing")
    return_url = f"{BASE_URL.rstrip('/')}/?payment={urllib.parse.quote(payment['id'])}"
    payload = {
        "email": email,
        "offerId": LAVA_OFFER_ID,
        "currency": "RUB",
        "amount": payment["amount"],
        "buyerLanguage": "RU",
        "periodicity": "ONE_TIME",
        "successful_return_url": return_url,
        "failure_return_url": return_url,
        "cancel_return_url": return_url,
    }
    result = lava_request("/api/v3/invoice", "POST", payload)
    if not result.get("id") or not result.get("paymentUrl"):
        raise RuntimeError("lava_invalid_response")
    return result


def sync_lava_payment(db, payment):
    if not payment["provider_id"] or payment["status"] not in ("pending", "expired"):
        return payment["status"]
    try:
        invoice = lava_request(f"/api/v1/invoices/{urllib.parse.quote(payment['provider_id'])}")
    except RuntimeError:
        return payment["status"]
    remote = str(invoice.get("status", "")).upper()
    if remote == "COMPLETED":
        activate_payment(db, payment)
        return "succeeded"
    if remote == "FAILED":
        db.execute("UPDATE payments SET status='failed' WHERE id=?", (payment["id"],))
        return "failed"
    return payment["status"]


def create_bot_payment(telegram_id, plan):
    with connect() as db:
        subscription = db.execute("SELECT * FROM subscriptions WHERE telegram_id=?", (telegram_id,)).fetchone()
        if not subscription:
            return None
        key = f"bot:{telegram_id}:{plan}:{now() // 60}"
        payment = db.execute("SELECT * FROM payments WHERE idempotency_key=?", (key,)).fetchone()
        if not payment:
            pid = "pb_" + secrets.token_hex(12); plan_data = PLANS[plan]
            db.execute("INSERT INTO payments(id,session_id,plan,amount,status,created_at,expires_at,idempotency_key,provider_id,recurring,refunded_at) VALUES(?,?,?,?,?,?,?,?,?,?,NULL) ON CONFLICT(idempotency_key) DO NOTHING", (pid,subscription["session_id"],plan,plan_data["price"],"pending",now(),now()+900,key,None,0))
            payment = db.execute("SELECT * FROM payments WHERE idempotency_key=?", (key,)).fetchone()
    return {"id": payment["id"], "url": f"{BASE_URL.rstrip('/')}/mock/checkout/{payment['id']}"}


def access_url(session_id, expires):
    signature = hmac.new(secret(), f"{session_id}.{expires}".encode(), hashlib.sha256).hexdigest()[:24]
    return f"/access/{session_id}.{expires}.{signature}"


def is_night(config):
    if not config.get("night"):
        return False
    try:
        hour = datetime.now(ZoneInfo(config.get("timezone", "Europe/Moscow"))).hour
    except Exception:
        hour = datetime.now(ZoneInfo("Europe/Moscow")).hour
    return hour >= 23 or hour < 7


def subscription_bbox(config):
    location = config.get("location") or {}
    lat, lon = float(location["lat"]), float(location["lon"])
    radius = min(max(float(config.get("radius_km", 15)), 2), 80)
    lat_delta = radius / 111.0
    lon_delta = radius / max(20.0, 111.0 * math.cos(math.radians(lat)))
    return lat - lat_delta, lon - lon_delta, lat + lat_delta, lon + lon_delta


def run_notifications(run_key):
    stats = {"subscriptions": 0, "skipped": 0, "candidates": 0, "sent": 0, "dry_run": 0, "errors": 0}
    with connect() as db:
        inserted = db.execute("INSERT INTO cron_runs(run_key,started_at) VALUES(?,?) ON CONFLICT(run_key) DO NOTHING", (run_key, now()))
        if inserted.rowcount == 0:
            return {"duplicate": True, "run_key": run_key}
        subscriptions = db.execute("SELECT * FROM subscriptions WHERE active=1 AND access_until>?", (now(),)).fetchall()
    for subscription in subscriptions:
        stats["subscriptions"] += 1
        try:
            config = json.loads(subscription["config"])
            interval = FREQUENCY_SECONDS.get(config.get("frequency"), 3600)
            if is_night(config) or subscription["last_sent_at"] + interval > now():
                stats["skipped"] += 1
                continue
            stations, _ = fetch_stations(subscription_bbox(config))
            wanted = {str(x).replace("АИ-", "") for x in config.get("fuels", [])}
            matched = [station for station in stations if station.get("status") in ("yes", "queue", "low") and wanted.intersection(set(str(station.get("fuels_now", "")).split(",")))]
            delivered = False
            for station in matched[:3]:
                fingerprint = json.dumps({"status": station.get("status"), "fuels": station.get("fuels_now"), "updated": station.get("updated"), "prices": station.get("prices_now")}, sort_keys=True, ensure_ascii=False)
                station_id = str(station.get("osm_id") or station.get("id") or "unknown")
                delivery_key = hashlib.sha256(f'{subscription["telegram_id"]}:{station_id}:{fingerprint}'.encode()).hexdigest()
                with connect() as db:
                    intended_status = "reserved" if TELEGRAM_BOT_TOKEN else "dry_run"
                    inserted = db.execute("INSERT INTO notification_deliveries VALUES(?,?,?,?,?,?) ON CONFLICT(idempotency_key) DO NOTHING", (delivery_key, subscription["telegram_id"], station_id, fingerprint, intended_status, now()))
                    if inserted.rowcount == 0 and TELEGRAM_BOT_TOKEN:
                        inserted = db.execute("UPDATE notification_deliveries SET delivery_status='reserved',created_at=? WHERE idempotency_key=? AND delivery_status IN ('dry_run','failed')", (now(), delivery_key))
                    if inserted.rowcount == 0: continue
                stats["candidates"] += 1
                fuels = ", ".join(sorted(wanted.intersection(set(str(station.get("fuels_now", "")).split(",")))))
                try: situation = fetch_station_comments(station_id)
                except RuntimeError: situation = {}
                prediction = situation.get("prediction") or {}
                signal = f"\n\nПрогноз: {prediction.get('title')}\n{prediction.get('text')}" if prediction else ""
                reply = {"text": f"Свежая отметка: {station.get('brand') or station.get('name') or 'АЗС'}\n{station.get('addr') or 'Адрес не указан'}\nТопливо: {fuels}. Статус: {station.get('status')}.{signal}"}
                try:
                    delivery_status = "sent" if TELEGRAM_BOT_TOKEN and telegram_send(subscription["telegram_id"], reply) else "dry_run"
                except Exception:
                    with connect() as db: db.execute("UPDATE notification_deliveries SET delivery_status='failed' WHERE idempotency_key=?", (delivery_key,))
                    stats["errors"] += 1
                    continue
                if delivery_status == "sent":
                    with connect() as db: db.execute("UPDATE notification_deliveries SET delivery_status=? WHERE idempotency_key=?", (delivery_status, delivery_key))
                stats[delivery_status] += 1
                delivered = delivered or delivery_status == "sent"
            with connect() as db:
                db.execute("UPDATE subscriptions SET last_checked_at=?,last_sent_at=? WHERE telegram_id=?", (now(), now() if delivered else subscription["last_sent_at"], subscription["telegram_id"]))
        except Exception:
            stats["errors"] += 1
    with connect() as db:
        db.execute("UPDATE cron_runs SET completed_at=?,stats=? WHERE run_key=?", (now(), json.dumps(stats), run_key))
    return {"duplicate": False, "run_key": run_key, "mode": "live" if TELEGRAM_BOT_TOKEN else "dry-run", "stats": stats}


class App(BaseHTTPRequestHandler):
    server_version = "PolnyBakRF/0.2"

    def log_message(self, fmt, *args):
        print("[%s] %s" % (self.log_date_time_string(), fmt % args))

    def send_headers(self, status=200, content_type="application/json; charset=utf-8", no_store=False):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "strict-origin-when-cross-origin")
        self.send_header("Permissions-Policy", "geolocation=(self), camera=(), microphone=()")
        if urllib.parse.urlsplit(self.path).path in APP_PAGES or urllib.parse.urlsplit(self.path).path.startswith(("/api/", "/access/", "/mock/")):
            self.send_header("X-Robots-Tag", "noindex, nofollow")
        analytics = analytics_config()
        analytics_origin = " " + analytics[2] if analytics else ""
        self.send_header("Content-Security-Policy", f"default-src 'self'; script-src 'self'{analytics_origin}; style-src 'self' 'unsafe-inline'; font-src 'self' data:; img-src 'self' data: blob: https://*.tile.openstreetmap.org https://*.tile.openstreetmap.fr{analytics_origin}; connect-src 'self' https://*.tile.openstreetmap.fr{analytics_origin}; worker-src 'self' blob:; frame-ancestors 'none'")
        if no_store:
            self.send_header("Cache-Control", "no-store")
        elif re.fullmatch(r"/react/assets/[^/]+-[A-Za-z0-9_-]{8,}\.(?:js|css|woff2)", urllib.parse.urlsplit(self.path).path):
            self.send_header("Cache-Control", "public, max-age=31536000, immutable")
        if getattr(self, "_new_sid", None):
            secure = "; Secure" if BASE_URL.startswith("https://") else ""
            self.send_header("Set-Cookie", f"pb_session={self._new_sid}; Path=/; HttpOnly; SameSite=Lax; Max-Age=3456000{secure}")
        self.end_headers()

    def redirect(self, target, status=302):
        self.send_response(status)
        self.send_header("Location", target)
        self.send_header("Cache-Control", "no-store")
        if getattr(self, "_new_sid", None):
            secure = "; Secure" if BASE_URL.startswith("https://") else ""
            self.send_header("Set-Cookie", f"pb_session={self._new_sid}; Path=/; HttpOnly; SameSite=Lax; Max-Age=3456000{secure}")
        self.end_headers()

    def send_json(self, data, status=200, no_store=False):
        body = json.dumps(data, ensure_ascii=False).encode()
        self.send_headers(status, no_store=no_store)
        self.wfile.write(body)

    def body(self):
        size = int(self.headers.get("Content-Length", 0))
        if size < 0 or size > 1_000_000:
            raise ValueError("body too large")
        return json.loads(self.rfile.read(size) or b"{}")

    def do_GET(self):
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path
        params = urllib.parse.parse_qs(parsed.query)
        if path == "/robots.txt":
            origin = site_origin()
            lines = ["User-agent: *", "Disallow: /api/", "Disallow: /account", "Disallow: /bot", "Disallow: /notify", "Disallow: /chat", "Disallow: /advertise", "Disallow: /access/", "Disallow: /mock/"]
            if origin:
                lines.append(f"Sitemap: {origin}/sitemap.xml")
            self.send_headers(200, "text/plain; charset=utf-8")
            self.wfile.write(("\n".join(lines) + "\n").encode()); return
        if path == "/sitemap.xml":
            origin = site_origin()
            if not origin:
                self.send_error(503, "SITE_URL or BASE_URL is required"); return
            urls = "".join(f"<url><loc>{html.escape(origin + page)}</loc></url>" for page in PUBLIC_PAGES)
            self.send_headers(200, "application/xml; charset=utf-8")
            self.wfile.write((f'<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{urls}</urlset>').encode()); return
        if path == "/api/auth/state":
            session = get_session(self)
            alias = "Водитель " + hashlib.sha256(session["account_id"].encode()).hexdigest()[:6].upper()
            self.send_json({"authenticated":True,"name":alias,"provider":"anonymous","recovery_available":os.getenv("DEMO_EPHEMERAL_STORAGE") != "1"},no_store=True); return
        if path == "/api/advertise/state":
            self.send_json({"available":os.getenv("DEMO_EPHEMERAL_STORAGE") != "1"},no_store=True); return
        if path == "/api/account/recovery":
            session = get_session(self)
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
                self.send_json({"available":False,"has_key":False},no_store=True); return
            with connect() as db:
                row = db.execute("SELECT created_at FROM recovery_keys WHERE account_id=?",(session["account_id"],)).fetchone()
            self.send_json({"available":True,"has_key":bool(row)},no_store=True); return
        if path == "/api/chat":
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
                self.send_json({"available":False,"messages":[]},no_store=True); return
            city = valid_chat_city(params.get("city", [""])[0])
            if not city:
                self.send_json({"error":"invalid_city"},400,no_store=True); return
            with connect() as db:
                rows = db.execute("SELECT id,display_name,body,created_at FROM chat_messages WHERE city=? ORDER BY created_at DESC LIMIT 50",(city,)).fetchall()
            self.send_json({"city":city,"messages":[dict(row) for row in reversed(rows)]},no_store=True); return
        if path == "/api/location":
            try:
                lat = float(self.headers.get("x-vercel-ip-latitude", ""))
                lon = float(self.headers.get("x-vercel-ip-longitude", ""))
                if not (-85 <= lat <= 85 and -180 <= lon <= 180):
                    raise ValueError
                city = urllib.parse.unquote(self.headers.get("x-vercel-ip-city", "")) or "Ваш район"
                self.send_json({"lat": lat, "lon": lon, "label": city, "precision": "city"}, no_store=True)
            except (TypeError, ValueError):
                self.send_json({"available":False}, no_store=True)
            return
        if path == "/api/stations":
            session = get_session(self)
            try:
                bbox = parse_bbox(params)
            except ValueError as exc:
                self.send_json({"error": str(exc)}, 422, no_store=True); return
            items, source_state = fetch_stations(bbox)
            self.send_json({"stations":items,"available":source_state!="unavailable","fetched_at":now(),"access":{"paid":session["access_until"] > now(),"until":session["access_until"]}}, no_store=True)
            return
        if path == "/api/geocode":
            query = " ".join(params.get("q", [""])[0].split())[:160]
            if len(query) < 3:
                self.send_json({"error": "query_too_short"}, 400); return
            try:
                results, cached = geocode(query)
                self.send_json({"results": results, "cached": cached}, no_store=True)
            except RuntimeError as exc:
                self.send_json({"error": str(exc)}, 503, no_store=True)
            return
        if path.startswith("/api/station-comments/"):
            station_id = urllib.parse.unquote(path.rsplit("/", 1)[-1])[:100]
            if not station_id or not all(ch.isalnum() or ch in "_-:" for ch in station_id):
                self.send_json({"error":"invalid_station"},400,no_store=True); return
            try:
                result = dict(fetch_station_comments(station_id))
                session = get_session(self)
                if session["access_until"] <= now():
                    result.pop("prediction", None)
                    result["prediction_locked"] = True
                self.send_json(result,no_store=True)
            except RuntimeError: self.send_json({"error":"comments_unavailable"},503,no_store=True)
            return
        if path == "/api/cron/notifications":
            expected = f"Bearer {CRON_SECRET}"
            if not CRON_SECRET or not hmac.compare_digest(self.headers.get("Authorization", ""), expected):
                self.send_json({"error": "cron_unauthorized"}, 401); return
            run_key = params.get("run", [str(now() // 300)])[0][:100]
            self.send_json(run_notifications(run_key), no_store=True); return
        if path == "/api/access/state":
            session = get_session(self)
            checkout_available = os.getenv("DEMO_EPHEMERAL_STORAGE") != "1" and (PAYMENT_MODE == "mock" and not os.getenv("VERCEL") or PAYMENT_MODE == "lava" and bool(LAVA_API_KEY and LAVA_OFFER_ID))
            self.send_json({"paid":session["access_until"] > now(),"until":session["access_until"],"autopay":bool(session["autopay"]),"telegram_linked":bool(session["telegram_id"]),"plans":PLANS,"checkout_available":checkout_available,"notify_available":os.getenv("DEMO_EPHEMERAL_STORAGE") != "1" and bool(TELEGRAM_BOT_TOKEN)}, no_store=True)
            return
        if path.startswith("/api/pay/status/"):
            session = get_session(self); pid = path.rsplit("/",1)[-1]
            with connect() as db:
                row = db.execute("SELECT * FROM payments WHERE id=? AND session_id=?", (pid,session["id"])).fetchone()
                if row and PAYMENT_MODE == "lava":
                    sync_lava_payment(db, row)
                    row = db.execute("SELECT * FROM payments WHERE id=?", (pid,)).fetchone()
            if not row: self.send_json({"error":"payment_not_found"},404,no_store=True); return
            status = "expired" if row["status"] == "pending" and row["expires_at"] < now() else row["status"]
            if status == "expired" and row["status"] != status:
                with connect() as db: db.execute("UPDATE payments SET status='expired' WHERE id=?",(pid,))
            self.send_json({"id":pid,"status":status,"paid":status=="succeeded","access_until":session["access_until"]},no_store=True); return
        if path == "/api/account":
            session = get_session(self)
            alias = "Водитель " + hashlib.sha256(session["account_id"].encode()).hexdigest()[:6].upper()
            self.send_json({"name":alias,"access_until":session["access_until"],"active":session["access_until"]>now(),"autopay":bool(session["autopay"]),"telegram_linked":bool(session["telegram_id"]),"recovery_available":os.getenv("DEMO_EPHEMERAL_STORAGE") != "1"},no_store=True); return
        if path.startswith("/mock/checkout/"):
            pid=path.rsplit("/",1)[-1]
            with connect() as db: row=db.execute("SELECT * FROM payments WHERE id=?",(pid,)).fetchone()
            if not row: self.send_error(404); return
            page=(STATIC/"checkout.html").read_text().replace("{{PAYMENT_ID}}",pid).replace("{{AMOUNT}}",str(row["amount"])).replace("{{PLAN}}",PLANS[row["plan"]]["title"])
            self.send_headers(200,"text/html; charset=utf-8",True); self.wfile.write(page.encode()); return
        if path.startswith("/access/"):
            token=path.rsplit("/",1)[-1]
            try: sid,expires,sig=token.split("."); valid=hmac.compare_digest(sig,hmac.new(secret(),f"{sid}.{expires}".encode(),hashlib.sha256).hexdigest()[:24]) and int(expires)>now()
            except Exception: valid=False
            if not valid: self.send_error(403,"Ссылка доступа недействительна или истекла"); return
            with connect() as db:
                current = db.execute("SELECT access_until FROM sessions WHERE id=?", (sid,)).fetchone()
                if current: db.execute("UPDATE sessions SET access_until=? WHERE id=?", (max(current["access_until"], int(expires)), sid))
            secure = "; Secure" if BASE_URL.startswith("https://") else ""
            self.send_response(302); self.send_header("Location","/?access=restored"); self.send_header("Set-Cookie",f"pb_session={sid}; Path=/; HttpOnly; SameSite=Lax; Max-Age=3456000{secure}"); self.end_headers(); return
        if path in PUBLIC_PAGES or path in APP_PAGES:
            self.send_headers(200, "text/html; charset=utf-8", True)
            self.wfile.write(page_html(path)); return
        target = path.lstrip("/")
        file = (STATIC/target).resolve()
        if STATIC.resolve() not in file.parents or not file.is_file():
            error = (STATIC / "404.html").read_bytes()
            self.send_headers(404, "text/html; charset=utf-8", True)
            self.wfile.write(error); return
        types={".html":"text/html; charset=utf-8",".css":"text/css; charset=utf-8",".js":"text/javascript; charset=utf-8",".svg":"image/svg+xml",".woff2":"font/woff2",".ttf":"font/ttf",".png":"image/png",".ico":"image/x-icon"}
        hashed_asset = re.fullmatch(r"/react/assets/[^/]+-[A-Za-z0-9_-]{8,}\.(?:js|css|woff2)", path)
        self.send_headers(200,types.get(file.suffix,"application/octet-stream"),file.suffix == ".html" or (file.suffix in {".css",".js"} and not hashed_asset)); self.wfile.write(file.read_bytes())

    def do_HEAD(self):
        path = urllib.parse.urlsplit(self.path).path
        if path in PUBLIC_PAGES or path in APP_PAGES:
            self.send_headers(200, "text/html; charset=utf-8", True)
        elif path == "/robots.txt":
            self.send_headers(200, "text/plain; charset=utf-8")
        elif path == "/sitemap.xml" and site_origin():
            self.send_headers(200, "application/xml; charset=utf-8")
        elif STATIC.resolve() in (STATIC / path.lstrip("/")).resolve().parents and (STATIC / path.lstrip("/")).is_file():
            file = (STATIC / path.lstrip("/")).resolve()
            types = {".html":"text/html; charset=utf-8",".css":"text/css; charset=utf-8",".js":"text/javascript; charset=utf-8",".svg":"image/svg+xml",".woff2":"font/woff2",".ttf":"font/ttf",".png":"image/png",".ico":"image/x-icon"}
            hashed_asset = re.fullmatch(r"/react/assets/[^/]+-[A-Za-z0-9_-]{8,}\.(?:js|css|woff2)", path)
            self.send_headers(200, types.get(file.suffix, "application/octet-stream"), file.suffix == ".html" or (file.suffix in {".css",".js"} and not hashed_asset))
        else:
            self.send_headers(404, "text/html; charset=utf-8", True)

    def do_POST(self):
        path=urllib.parse.urlsplit(self.path).path
        try: data=self.body()
        except Exception as exc: self.send_json({"error":str(exc)},400); return
        browser_origin = self.headers.get("Origin", "")
        if path not in ("/api/telegram/webhook", "/api/lava/webhook", "/api/payment/webhook", "/api/yookassa/webhook", "/api/cron/notifications") and browser_origin and browser_origin.rstrip("/") != BASE_URL.rstrip("/"):
            self.send_json({"error":"invalid_origin"},403,no_store=True); return
        if path == "/api/advertise/inquiries":
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
                self.send_json({"error":"persistent_storage_required"},503,no_store=True); return
            origin = self.headers.get("Origin", "")
            if origin and origin.rstrip("/") != BASE_URL.rstrip("/"):
                self.send_json({"error":"invalid_origin"},403,no_store=True); return
            if not isinstance(data,dict):
                self.send_json({"error":"invalid_request"},400,no_store=True); return
            name = " ".join(str(data.get("name") or "").split())
            platform = str(data.get("platform") or "").strip().lower()
            contact = " ".join(str(data.get("contact") or "").split())
            topic = " ".join(str(data.get("topic") or "").split())
            if not (2 <= len(name) <= 80 and platform in ("telegram","max") and 3 <= len(contact) <= 120 and 5 <= len(topic) <= 500 and bool(data.get("consent"))):
                self.send_json({"error":"invalid_inquiry"},400,no_store=True); return
            if any(ord(ch) < 32 for ch in name + contact + topic) or re.search(r"<|>|javascript:|data:", contact, re.I):
                self.send_json({"error":"invalid_inquiry"},400,no_store=True); return
            session = get_session(self)
            key = "advertise:" + session["account_id"]
            with connect() as db:
                limit = db.execute("SELECT next_allowed_at FROM rate_limits WHERE key=?",(key,)).fetchone()
                if limit and limit["next_allowed_at"] > now():
                    self.send_json({"error":"rate_limited"},429,no_store=True); return
                inquiry_id = "ad_" + secrets.token_hex(12)
                db.execute("INSERT INTO advertising_inquiries(id,name,platform,contact,topic,created_at) VALUES(?,?,?,?,?,?)",(inquiry_id,name,platform,contact,topic,now()))
                db.execute("INSERT INTO rate_limits(key,next_allowed_at) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET next_allowed_at=excluded.next_allowed_at",(key,now()+60))
            self.send_json({"received":True,"reference":inquiry_id},201,no_store=True); return
        if path == "/api/recommendations":
            session = get_session(self)
            if session["access_until"] <= now():
                self.send_json({"error":"subscription_required"},402,no_store=True); return
            try:
                lat,lon = float(data.get("lat")),float(data.get("lon"))
                if not (-85 <= lat <= 85 and -180 <= lon <= 180): raise ValueError
            except (TypeError,ValueError):
                self.send_json({"error":"location_required"},400,no_store=True); return
            fuel = str(data.get("fuel") or "95")
            if fuel not in ("92","95","98","100","ДТ"):
                self.send_json({"error":"invalid_fuel"},400,no_store=True); return
            try:
                options = recommend_stations(lat,lon,fuel)
            except (RuntimeError,ValueError):
                self.send_json({"error":"recommendations_unavailable"},503,no_store=True); return
            self.send_json({"options":options,"method":"По доступному топливу, отметкам об очереди и расстоянию по прямой. Время в пути уточняйте в навигаторе.","calculated_at":now()},no_store=True); return
        if path == "/api/account/recovery/create":
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
                self.send_json({"error":"persistent_storage_required"},503,no_store=True); return
            origin = self.headers.get("Origin", "")
            if origin and origin.rstrip("/") != BASE_URL.rstrip("/"):
                self.send_json({"error":"invalid_origin"},403,no_store=True); return
            session = get_session(self)
            code = recovery_code(); digest = recovery_hash(code)
            with connect() as db:
                db.execute("DELETE FROM recovery_keys WHERE account_id=?",(session["account_id"],))
                db.execute("INSERT INTO recovery_keys(token_hash,account_id,created_at) VALUES(?,?,?)",(digest,session["account_id"],now()))
            self.send_json({"code":code,"warning":"Сохраните ключ. Он показан только сейчас; новый ключ отменит старый."},no_store=True); return
        if path == "/api/account/recovery/restore":
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
                self.send_json({"error":"persistent_storage_required"},503,no_store=True); return
            origin = self.headers.get("Origin", "")
            if origin and origin.rstrip("/") != BASE_URL.rstrip("/"):
                self.send_json({"error":"invalid_origin"},403,no_store=True); return
            digest = recovery_hash(data.get("code"))
            if not digest:
                self.send_json({"error":"invalid_recovery_key"},403,no_store=True); return
            with connect() as db:
                row = db.execute("SELECT account_id FROM recovery_keys WHERE token_hash=?",(digest,)).fetchone()
                if not row:
                    self.send_json({"error":"invalid_recovery_key"},403,no_store=True); return
                sid = secrets.token_urlsafe(24)
                db.execute("INSERT INTO sessions(id,created_at,account_id) VALUES(?,?,?)",(sid,now(),row["account_id"]))
            self._new_sid = sid
            self.send_json({"restored":True},no_store=True); return
        if path == "/api/chat":
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
                self.send_json({"error":"persistent_storage_required"},503,no_store=True); return
            origin = self.headers.get("Origin", "")
            if origin and origin.rstrip("/") != BASE_URL.rstrip("/"):
                self.send_json({"error":"invalid_origin"},403,no_store=True); return
            session = get_session(self)
            city, message = valid_chat_city(data.get("city")), " ".join(str(data.get("body") or "").split())
            if not city or not (2 <= len(message) <= 500) or re.search(r"https?://|www\.|t\.me/|@\w+",message,re.I):
                self.send_json({"error":"invalid_message"},400,no_store=True); return
            key = "chat:"+session["account_id"]
            with connect() as db:
                limit = db.execute("SELECT next_allowed_at FROM rate_limits WHERE key=?",(key,)).fetchone()
                if limit and limit["next_allowed_at"] > now():
                    self.send_json({"error":"rate_limited"},429,no_store=True); return
                db.execute("INSERT INTO rate_limits(key,next_allowed_at) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET next_allowed_at=excluded.next_allowed_at",(key,now()+20))
                alias = "Водитель " + hashlib.sha256(session["account_id"].encode()).hexdigest()[:6].upper()
                item = {"id":"msg_"+secrets.token_hex(10),"city":city,"user_id":session["account_id"],"display_name":alias,"body":message,"created_at":now()}
                db.execute("INSERT INTO chat_messages(id,city,user_id,display_name,body,created_at) VALUES(?,?,?,?,?,?)",tuple(item[key] for key in ("id","city","user_id","display_name","body","created_at")))
            self.send_json({"message":{key:item[key] for key in ("id","display_name","body","created_at")}},201,no_store=True); return
        if path == "/api/cron/notifications":
            expected = f"Bearer {CRON_SECRET}"
            if not CRON_SECRET or not hmac.compare_digest(self.headers.get("Authorization", ""), expected):
                self.send_json({"error": "cron_unauthorized"}, 401); return
            self.send_json(run_notifications(str(data.get("run_key") or now() // 300)[:100]), no_store=True); return
        if path == "/api/stations/reveal":
            self.send_json({"allowed":True}); return
        if path == "/api/notify/create":
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1" or (os.getenv("VERCEL") and not TELEGRAM_BOT_TOKEN):
                self.send_json({"error":"notifications_unavailable"},503,no_store=True); return
            session=get_session(self); location=data.get("location") or {}
            fuels = data.get("fuels")
            allowed_fuels = {"АИ-92","АИ-95","АИ-98","АИ-100","ДТ","Газ"}
            if data.get("mode") not in ("geo","city","point") or not isinstance(fuels,list) or not 1 <= len(fuels) <= 6 or any(fuel not in allowed_fuels for fuel in fuels) or data.get("frequency") not in FREQUENCY_SECONDS:
                self.send_json({"error":"invalid_config"},400); return
            if not all(k in location for k in ("lat","lon")):
                self.send_json({"error":"location_required"},400); return
            try:
                location["lat"], location["lon"] = float(location["lat"]), float(location["lon"])
                if not (-85 <= location["lat"] <= 85 and -180 <= location["lon"] <= 180): raise ValueError
            except (TypeError, ValueError):
                self.send_json({"error": "invalid_location"}, 400); return
            code=secrets.token_urlsafe(7).replace("-","").replace("_","")[:8]
            with connect() as db: db.execute("INSERT INTO notify_codes VALUES(?,?,?,?,NULL,NULL)",(code,session["id"],json.dumps(data,ensure_ascii=False),now()+86400))
            self.send_json({"code":code,"expires_in":86400,"telegram_url":f"https://t.me/{BOT_USERNAME}?start=nc_{code}","local_bot_url":f"/bot?start=nc_{code}"}); return
        if path == "/api/bot/update":
            if os.getenv("VERCEL") and os.getenv("DEMO_EPHEMERAL_STORAGE") != "1":
                self.send_json({"error":"simulator_disabled"},404,no_store=True); return
            text=str(data.get("text","")).strip(); telegram_id=str(data.get("telegram_id","demo-user"))[:80]
            response=self.bot_reply(telegram_id,text); self.send_json(response); return
        if path == "/api/telegram/webhook":
            if not TELEGRAM_BOT_TOKEN:
                self.send_json({"error":"telegram_not_configured"},503); return
            if not TELEGRAM_WEBHOOK_SECRET or not hmac.compare_digest(self.headers.get("X-Telegram-Bot-Api-Secret-Token", ""), TELEGRAM_WEBHOOK_SECRET):
                self.send_json({"error":"invalid_webhook_secret"},403); return
            message=data.get("message") or data.get("edited_message") or {}
            chat=message.get("chat") or {}; text=str(message.get("text", ""))
            if chat.get("id") and text:
                mapping={"Помощь":"/help","Аккаунт":"/account","Тарифы":"/plans","Настройки":"/settings","Перенастроить":"/settings","Включить снова":"/resume"}
                try: telegram_send(chat["id"],self.bot_reply(str(message.get("from",{}).get("id",chat["id"])),mapping.get(text,text)))
                except Exception as exc: print("Telegram send error:",exc)
            self.send_json({"ok":True}); return
        if path == "/api/payments":
            if os.getenv("DEMO_EPHEMERAL_STORAGE") == "1":
                self.send_json({"error":"persistent_storage_required"},503,no_store=True); return
            if os.getenv("VERCEL") and PAYMENT_MODE != "lava":
                self.send_json({"error":"payment_provider_not_configured"},503,no_store=True); return
            session=get_session(self); plan=data.get("plan"); recurring=bool(data.get("recurring")); accepted=bool(data.get("accepted")); email=str(data.get("email", "")).strip().lower()[:254]
            if plan not in PLANS or not accepted: self.send_json({"error":"terms_required"},400); return
            if PAYMENT_MODE == "lava" and ("@" not in email or "." not in email.rsplit("@", 1)[-1]): self.send_json({"error":"email_required"},400); return
            if PAYMENT_MODE == "lava" and recurring: self.send_json({"error":"recurring_not_supported"},400); return
            key=self.headers.get("Idempotency-Key") or str(data.get("idempotency_key", ""))
            if len(key)<12: self.send_json({"error":"idempotency_key_required"},400); return
            with connect() as db:
                old=db.execute("SELECT * FROM payments WHERE idempotency_key=?",(key,)).fetchone()
                if old and old["session_id"] != session["id"]: self.send_json({"error":"idempotency_conflict"},409); return
                if old: payment=dict(old)
                else:
                    pid="pb_"+secrets.token_hex(12); p=PLANS[plan]
                    db.execute("INSERT INTO payments(id,session_id,plan,amount,status,created_at,expires_at,idempotency_key,provider_id,recurring,refunded_at,buyer_email) VALUES(?,?,?,?,?,?,?,?,?,?,NULL,?) ON CONFLICT(idempotency_key) DO NOTHING",(pid,session["id"],plan,p["price"],"pending",now(),now()+900,key,None,int(recurring),email or None))
                    payment=dict(db.execute("SELECT * FROM payments WHERE idempotency_key=?",(key,)).fetchone())
                    if payment["session_id"] != session["id"]: self.send_json({"error":"idempotency_conflict"},409); return
            if PAYMENT_MODE == "mock":
                self.send_json({"payment_id":payment["id"],"status":payment["status"],"checkout_url":f"/mock/checkout/{payment['id']}"},201,no_store=True); return
            if PAYMENT_MODE == "lava":
                if payment.get("checkout_url"):
                    self.send_json({"payment_id":payment["id"],"status":payment["status"],"checkout_url":payment["checkout_url"]},200,no_store=True); return
                try: invoice=create_lava_invoice(payment,email)
                except RuntimeError as exc: self.send_json({"error":str(exc)},503,no_store=True); return
                with connect() as db: db.execute("UPDATE payments SET provider_id=?,checkout_url=?,buyer_email=? WHERE id=?",(invoice["id"],invoice["paymentUrl"],email,payment["id"]))
                self.send_json({"payment_id":payment["id"],"status":"pending","checkout_url":invoice["paymentUrl"]},201,no_store=True); return
            self.send_json({"error":"payment_provider_not_configured"},503); return
        if path.startswith("/api/mock/payments/"):
            pid=path.split("/")[-2]; action=path.split("/")[-1]; allowed={"succeed":"succeeded","fail":"failed","cancel":"canceled","refund":"refunded"}
            if PAYMENT_MODE!="mock" or os.getenv("VERCEL") or action not in allowed: self.send_error(404); return
            with connect() as db:
                row=db.execute("SELECT * FROM payments WHERE id=?",(pid,)).fetchone()
                if not row: self.send_json({"error":"not_found"},404); return
                if action=="succeed": activate_payment(db,row)
                elif action=="refund":
                    revoke_payment(db,row)
                else: db.execute("UPDATE payments SET status=? WHERE id=?",(allowed[action],pid))
            return_url = f"/?payment={pid}"
            if action == "succeed":
                with connect() as db:
                    refreshed = db.execute("SELECT session_id FROM payments WHERE id=?", (pid,)).fetchone()
                    session = db.execute("SELECT access_until FROM sessions WHERE id=?", (refreshed["session_id"],)).fetchone()
                return_url = access_url(refreshed["session_id"], session["access_until"])
            self.send_json({"status":allowed[action],"return_url":return_url}); return
        if path == "/api/account/autopay":
            session=get_session(self); enabled=bool(data.get("enabled"))
            if enabled: self.send_json({"error":"enable_only_during_checkout"},400); return
            with connect() as db: db.execute("UPDATE sessions SET autopay=0 WHERE id=?",(session["id"],)); db.execute("UPDATE subscriptions SET autopay=0,updated_at=? WHERE session_id=?",(now(),session["id"]))
            self.send_json({"autopay":False}); return
        if path == "/api/access/restore":
            session=get_session(self); pid=str(data.get("payment_id", ""))
            with connect() as db:
                row=db.execute("SELECT * FROM payments WHERE id=? AND status='succeeded'",(pid,)).fetchone()
                if not row: self.send_json({"error":"payment_not_active"},404); return
                original=db.execute("SELECT access_until,account_id FROM sessions WHERE id=?",(row["session_id"],)).fetchone()
                if not original or original["account_id"] != session["account_id"]:
                    self.send_json({"error":"forbidden"},403,no_store=True); return
                if not original or original["access_until"]<=now(): self.send_json({"error":"access_expired"},410); return
                db.execute("UPDATE sessions SET access_until=? WHERE id=?",(original["access_until"],session["id"]))
            self.send_json({"restored":True,"access_until":original["access_until"]}); return
        if path in ("/api/payment/webhook", "/api/yookassa/webhook"):
            if not PAYMENT_WEBHOOK_SECRET or not hmac.compare_digest(self.headers.get("X-Payment-Webhook-Secret", ""), PAYMENT_WEBHOOK_SECRET):
                self.send_json({"error": "invalid_webhook_secret"}, 403); return
            event_id=str(data.get("id", "")); provider_id=str((data.get("object") or {}).get("id", "")); event=data.get("event")
            if not event_id or not provider_id: self.send_json({"error":"invalid_event"},400); return
            with connect() as db:
                inserted = db.execute("INSERT INTO webhook_events VALUES(?,?) ON CONFLICT(provider_event_id) DO NOTHING",(event_id,now()))
                if inserted.rowcount == 0: self.send_json({"ok":True,"duplicate":True}); return
                row=db.execute("SELECT * FROM payments WHERE provider_id=?",(provider_id,)).fetchone()
                if row and event=="payment.succeeded": activate_payment(db,row)
                elif row and event=="payment.canceled": db.execute("UPDATE payments SET status='canceled' WHERE id=?",(row["id"],))
                elif row and event=="refund.succeeded": db.execute("UPDATE payments SET status='refunded',refunded_at=? WHERE id=?",(now(),row["id"])); db.execute("UPDATE sessions SET access_until=0,autopay=0 WHERE id=?",(row["session_id"],))
            self.send_json({"ok":True}); return
        if path == "/api/lava/webhook":
            if not LAVA_WEBHOOK_SECRET or not hmac.compare_digest(self.headers.get("X-Api-Key", ""), LAVA_WEBHOOK_SECRET):
                self.send_json({"error":"invalid_webhook_secret"},403); return
            event=str(data.get("eventType") or data.get("event_type") or "")
            event_id=str(data.get("event_id") or hashlib.sha256(json.dumps(data,sort_keys=True,separators=(",",":"),ensure_ascii=False).encode()).hexdigest())
            provider_id=str(data.get("contractId") or data.get("parentContractId") or "")
            with connect() as db:
                inserted=db.execute("INSERT INTO webhook_events VALUES(?,?) ON CONFLICT(provider_event_id) DO NOTHING",(f"lava:{event_id}",now()))
                if inserted.rowcount == 0: self.send_json({"ok":True,"duplicate":True}); return
                row=db.execute("SELECT * FROM payments WHERE provider_id=?",(provider_id,)).fetchone() if provider_id else None
                if not row and event in ("refund.success","chargeback.initiated"):
                    details=data.get("data") or {}; buyer=str(details.get("customer_email", "")).lower(); amount=details.get("amount")
                    if buyer and amount is not None:
                        row=db.execute("SELECT * FROM payments WHERE buyer_email=? AND amount=? AND status='succeeded' ORDER BY created_at DESC",(buyer,int(float(amount)))).fetchone()
                if row and event in ("payment.success","subscription.recurring.payment.success"): activate_payment(db,row)
                elif row and event in ("payment.failed","subscription.recurring.payment.failed"): db.execute("UPDATE payments SET status='failed' WHERE id=?",(row["id"],))
                elif row and event in ("refund.success","chargeback.initiated"): revoke_payment(db,row)
                elif row and event == "subscription.cancelled":
                    db.execute("UPDATE sessions SET autopay=0 WHERE id=?",(row["session_id"],)); db.execute("UPDATE subscriptions SET autopay=0,updated_at=? WHERE session_id=?",(now(),row["session_id"]))
            self.send_json({"ok":True}); return
        self.send_error(404)

    def bot_reply(self, telegram_id, text):
        command=text.split()[0].lower() if text else "/start"
        if text.startswith("/start nc_"):
            code=text.split("nc_",1)[1].split()[0]
            with connect() as db:
                item=db.execute("SELECT * FROM notify_codes WHERE code=?",(code,)).fetchone()
                if not item or item["expires_at"]<now(): return {"text":"Код настройки истёк. Создайте новый на сайте.","buttons":["Настроить заново"]}
                if item["consumed_at"] and item["telegram_id"]!=telegram_id: return {"text":"Этот код уже использован другим аккаунтом.","buttons":["Настроить заново"]}
                db.execute("UPDATE notify_codes SET consumed_at=?,telegram_id=? WHERE code=?",(now(),telegram_id,code))
                db.execute("UPDATE sessions SET telegram_id=? WHERE id=?",(telegram_id,item["session_id"]))
                session = db.execute("SELECT access_until,autopay FROM sessions WHERE id=?", (item["session_id"],)).fetchone()
                db.execute("INSERT INTO subscriptions(telegram_id,session_id,config,access_until,autopay,updated_at,active,last_checked_at,last_sent_at) VALUES(?,?,?,?,?,?,1,0,0) ON CONFLICT(telegram_id) DO UPDATE SET session_id=excluded.session_id,config=excluded.config,updated_at=excluded.updated_at,active=1",(telegram_id,item["session_id"],item["config"],session["access_until"],session["autopay"],now()))
                cfg=json.loads(item["config"])
            return {"text":f"Настройка сохранена: {', '.join(cfg['fuels'])}, уведомления {cfg['frequency']}. Выберите срок доступа.","buttons":["99 ₽ · 24 часа","199 ₽ · 7 дней","399 ₽ · 30 дней","Перенастроить"]}
        if command=="/help": return {"text":"Я сообщаю о свежих отметках топлива. Команды: /account, /plans, /settings, /stop.","buttons":["Тарифы","Настройки","Аккаунт"]}
        if command in ("/plans","тарифы"): return {"text":"Доступ: 99 ₽ на 24 часа, 199 ₽ на 7 дней, 399 ₽ на 30 дней. Автопродление включается только отдельным согласием при оплате.","buttons":["99 ₽ · 24 часа","199 ₽ · 7 дней","399 ₽ · 30 дней"]}
        plan_labels = {"99 ₽ · 24 часа":"day", "199 ₽ · 7 дней":"week", "399 ₽ · 30 дней":"month"}
        if text in plan_labels:
            plan = plan_labels[text]
            return {"text":"Откройте выбранный тариф, укажите email для чека и перейдите на защищённую страницу оплаты.","buttons":[{"text":"Открыть оплату", "url":f"{BASE_URL.rstrip('/')}/?buy={plan}"}]}
        if command in ("/settings","настройки","перенастроить"): return {"text":"Настройки места, топлива, частоты и ночной паузы меняются на сайте.","buttons":["Открыть настройки"]}
        if command in ("/stop","отключить"):
            with connect() as db: db.execute("UPDATE subscriptions SET active=0,updated_at=? WHERE telegram_id=?", (now(),telegram_id))
            return {"text":"Уведомления приостановлены. Оплаченный доступ сохраняется до конца срока.","buttons":["Включить снова","Аккаунт"]}
        if command in ("/resume","включить"):
            with connect() as db: db.execute("UPDATE subscriptions SET active=1,updated_at=? WHERE telegram_id=?", (now(),telegram_id))
            return {"text":"Уведомления снова включены.","buttons":["Аккаунт","Настройки"]}
        if command=="/autopay": return {"text":"Автопродление можно отключить в аккаунте. После отключения текущий период продолжит работать.","buttons":["Аккаунт"]}
        if command in ("/account","аккаунт"):
            with connect() as db: sub=db.execute("SELECT * FROM subscriptions WHERE telegram_id=?",(telegram_id,)).fetchone()
            active=bool(sub and sub["access_until"]>now())
            return {"text":"Доступ активен." if active else "Активного доступа пока нет.","buttons":["Тарифы","Настройки","Условия"]}
        return {"text":"Добро пожаловать в «Полный бак РФ». Настройте уведомления на сайте или посмотрите тарифы.","buttons":["Настроить уведомления","Тарифы","Помощь"]}


def secret():
    return os.getenv("APP_SECRET", "local-development-secret").encode()


if __name__ == "__main__":
    init_db()
    host=os.getenv("HOST","127.0.0.1"); port=int(os.getenv("PORT","8080"))
    print(f"Полный бак РФ: {BASE_URL} ({PAYMENT_MODE} payments)")
    ThreadingHTTPServer((host,port),App).serve_forever()
