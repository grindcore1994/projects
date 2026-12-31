import http.client
import io
import json
import os
import tempfile
import threading
import time
import unittest
from http.server import ThreadingHTTPServer
from unittest.mock import patch

tmp = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
os.environ["TANK_DB"] = tmp.name
os.environ["PAYMENT_MODE"] = "mock"
os.environ["STORAGE_BACKEND"] = "sqlite"
os.environ["CRON_SECRET"] = "test-cron-secret"
os.environ["PAYMENT_WEBHOOK_SECRET"] = "test-payment-secret"

import server


class FlowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        server.init_db()
        cls.httpd = ThreadingHTTPServer(("127.0.0.1", 0), server.App)
        cls.port = cls.httpd.server_address[1]
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()
        os.unlink(tmp.name)

    def request(self, method, path, data=None, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        body = json.dumps(data).encode() if data is not None else None
        headers = dict(headers or {})
        if body: headers["Content-Type"] = "application/json"
        if getattr(self, "cookie", None): headers["Cookie"] = self.cookie
        conn.request(method, path, body, headers)
        response = conn.getresponse(); raw = response.read()
        if response.getheader("Set-Cookie"): self.cookie = response.getheader("Set-Cookie").split(";", 1)[0]
        return response.status, json.loads(raw) if response.getheader("Content-Type", "").startswith("application/json") else raw

    def test_station_bbox_keeps_northern_stations_when_area_has_over_300(self):
        stations = [{"osm_id": str(index), "lat": 59.605 + index * 0.0008, "lon": 30.2, "status": "yes"} for index in range(720)]
        bbox = (59.6, 29.6, 60.2, 31.0)
        server._station_cache.clear()
        with patch("server.urllib.request.urlopen", return_value=io.BytesIO(json.dumps(stations).encode())):
            result, _ = server.fetch_stations(bbox)
        self.assertEqual(len(result), 720)
        self.assertGreater(max(station["lat"] for station in result), 60.1)

    def test_recent_queue_report_is_separate_from_fuel_availability(self):
        station = {"osm_id":"gas-28","name":"Газпромнефть","lat":60.05346,"lon":30.37361,"status":"yes","fuels_now":"92,95,ДТ"}
        recent = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(time.time()-600))
        comments = {"comments":[{"status":"yes","detail":"ДТ","created_at":recent},{"status":"yes","detail":"92, 95 · Очередь ≈5–20 машин","created_at":recent}]}
        server._station_cache.clear()
        with patch("server.urllib.request.urlopen", return_value=io.BytesIO(json.dumps([station]).encode())), patch("server.fetch_station_comments", return_value=comments):
            result, _ = server.fetch_stations((60.02,30.33,60.08,30.43))
        self.assertEqual(result[0]["status"], "yes")
        self.assertEqual(result[0]["queue_state"], "reported")
        self.assertEqual(result[0]["queue_range"], [5,20])

    def test_smart_search_penalizes_recently_reported_queue(self):
        recent = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(time.time()-600))
        stations = [server.enrich_station({"osm_id":"near","lat":60.0,"lon":30.0,"status":"yes","fuels_now":"95"}), server.enrich_station({"osm_id":"far","lat":60.008,"lon":30.0,"status":"yes","fuels_now":"95"})]
        def comments(station_id, timeout=5):
            detail = "Очередь ≈5–20 машин" if station_id == "near" else "Без очереди"
            return {"comments":[{"status":"yes","detail":detail,"created_at":recent}]}
        with patch("server.fetch_stations", return_value=(stations,"live")), patch("server.fetch_station_comments", side_effect=comments):
            options = server.recommend_stations(60.0,30.0,"95")
        self.assertEqual(options[0]["station_id"], "far")
        self.assertEqual(options[1]["queue_state"], "reported")

    def test_explicit_no_queue_report_supersedes_older_queue_report(self):
        older = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(time.time()-1200))
        newer = time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(time.time()-300))
        evidence = server.queue_evidence([{"status":"yes","detail":"Без очереди","created_at":newer},{"status":"yes","detail":"Очередь 5–20 машин","created_at":older}])
        self.assertEqual(evidence["queue_state"], "clear")
        self.assertIsNone(evidence["queue_range"])

    def test_react_shell_and_assets_are_served(self):
        status, page = self.request("GET", "/")
        self.assertEqual(status, 200)
        self.assertIn(b"/react/assets/", page)
        self.assertIn("Полный бак".encode(), page)
        self.assertEqual(self.request("GET", "/react/assets/" + page.decode().split("/react/assets/")[1].split("\"")[0])[0], 200)
        workers = list((server.STATIC / "react/assets").glob("maplibre-gl-worker-*.js"))
        self.assertEqual(len(workers), 1)
        self.assertEqual(self.request("GET", "/react/assets/" + workers[0].name)[0], 200)

    def test_public_pages_metadata_and_crawler_routes(self):
        for path, title in (("/privacy", "Политика конфиденциальности"), ("/terms", "Условия использования"), ("/faq", "Частые вопросы")):
            status, page = self.request("GET", path)
            self.assertEqual(status, 200)
            self.assertIn(title.encode(), page)
            self.assertIn(b'name="description"', page)
            self.assertIn(f'href="{server.BASE_URL}{path}"'.encode(), page)
        self.assertIn(b"Disallow: /api/", self.request("GET", "/robots.txt")[1])
        sitemap = self.request("GET", "/sitemap.xml")[1]
        self.assertIn(f"{server.BASE_URL}/faq".encode(), sitemap)
        self.assertNotIn(b"/account", sitemap)
        status, missing = self.request("GET", "/does-not-exist")
        self.assertEqual(status, 404)
        self.assertIn("Здесь нет заправки".encode(), missing)

    def test_social_image_is_only_emitted_for_configured_https_asset(self):
        with patch.dict(os.environ, {"SOCIAL_IMAGE_URL": "https://example.org/share.png"}):
            page = self.request("GET", "/faq")[1]
        self.assertIn(b'property="og:image" content="https://example.org/share.png"', page)
        self.assertIn(b'property="og:image:width" content="1200"', page)
        with patch.dict(os.environ, {"SOCIAL_IMAGE_URL": "javascript:alert(1)"}):
            page = self.request("GET", "/faq")[1]
        self.assertNotIn(b'property="og:image"', page)

    def test_head_does_not_expose_missing_route(self):
        self.assertEqual(self.request("HEAD", "/faq")[0], 200)
        self.assertEqual(self.request("HEAD", "/missing-route")[0], 404)

    def test_advertising_inquiry_is_private_and_requires_persistent_storage(self):
        inquiry = {"name":"Тестовый рекламодатель","platform":"telegram","contact":"@advertiser","topic":"Сервис помощи автомобилистам","consent":True}
        with patch.dict(os.environ, {"DEMO_EPHEMERAL_STORAGE":"1"}):
            self.assertEqual(self.request("GET", "/api/advertise/state")[1]["available"], False)
            self.assertEqual(self.request("POST", "/api/advertise/inquiries", inquiry)[0], 503)
        self.assertEqual(self.request("POST", "/api/advertise/inquiries", {**inquiry,"consent":False})[0], 400)
        status, result = self.request("POST", "/api/advertise/inquiries", inquiry)
        self.assertEqual(status, 201)
        self.assertTrue(result["received"])
        self.assertEqual(self.request("POST", "/api/advertise/inquiries", inquiry)[0], 429)
        self.assertEqual(self.request("GET", "/api/advertise/inquiries")[0], 404)
        with server.connect() as db:
            row = db.execute("SELECT contact,topic FROM advertising_inquiries WHERE id=?",(result["reference"],)).fetchone()
        self.assertEqual(row["contact"], "@advertiser")

    def test_account_response_does_not_expose_private_provider_fields(self):
        status, account = self.request("GET", "/api/account")
        self.assertEqual(status, 200)
        self.assertNotIn("telegram_id", account)
        self.assertNotIn("payment_mode", account)

    def test_browser_mutations_reject_foreign_origin(self):
        headers = {"Origin":"https://untrusted.example"}
        self.assertEqual(self.request("POST", "/api/advertise/inquiries", {}, headers)[0], 403)
        self.assertEqual(self.request("POST", "/api/payments", {}, headers)[0], 403)

    def test_unavailable_station_source_is_not_reported_as_empty_result(self):
        with patch("server.fetch_stations", return_value=([], "unavailable")):
            status, data = self.request("GET", "/api/stations?south=55.7&west=37.5&north=55.8&east=37.7")
        self.assertEqual(status, 200)
        self.assertFalse(data["available"])

    def test_payment_id_cannot_restore_another_account(self):
        self.request("GET", "/api/auth/state")
        with server.connect() as db:
            db.execute("INSERT INTO sessions(id,created_at,account_id,access_until) VALUES(?,?,?,?)", ("other-account-session",server.now(),"other-account",server.now()+3600))
            db.execute("INSERT INTO payments(id,session_id,plan,amount,status,created_at,expires_at,idempotency_key,recurring) VALUES(?,?,?,?,?,?,?,?,?)", ("pb_other_account","other-account-session","day",99,"succeeded",server.now(),server.now()+900,"other-account-key",0))
        status, _ = self.request("POST", "/api/access/restore", {"payment_id":"pb_other_account"})
        self.assertEqual(status, 403)

    def test_vertical_flow_and_idempotency(self):
        status, data = self.request("GET", "/api/access/state")
        self.assertEqual(status, 200); self.assertFalse(data["paid"])
        self.assertEqual(self.request("POST", "/api/stations/reveal", {"station_id":"a"})[0], 200)
        self.assertEqual(self.request("POST", "/api/stations/reveal", {"station_id":"b"})[0], 200)
        status, config = self.request("POST", "/api/notify/create", {"mode":"city","location":{"city":"Москва","lat":55.75,"lon":37.62},"fuels":["АИ-95"],"frequency":"сразу","night":True})
        self.assertEqual(status, 200)
        bot = self.request("POST", "/api/bot/update", {"telegram_id":"42","text":"/start nc_"+config["code"]})[1]
        self.assertIn("Настройка сохранена", bot["text"])
        offer = self.request("POST", "/api/bot/update", {"telegram_id":"42","text":"99 ₽ · 24 часа"})[1]
        self.assertEqual(offer["buttons"][0]["text"], "Открыть оплату")
        self.assertEqual(offer["buttons"][0]["url"], "http://127.0.0.1:8080/?buy=day")
        key="test-idempotency-key"
        args={"plan":"week","accepted":True,"recurring":False}
        first=self.request("POST","/api/payments",args,{"Idempotency-Key":key})
        second=self.request("POST","/api/payments",args,{"Idempotency-Key":key})
        self.assertEqual(first[1]["payment_id"],second[1]["payment_id"])
        pid=first[1]["payment_id"]
        self.assertEqual(self.request("POST",f"/api/mock/payments/{pid}/succeed",{})[1]["status"],"succeeded")
        self.assertTrue(self.request("GET","/api/access/state")[1]["paid"])
        self.assertEqual(self.request("POST",f"/api/mock/payments/{pid}/refund",{})[1]["status"],"refunded")
        self.assertFalse(self.request("GET","/api/access/state")[1]["paid"])

    def test_rejects_payment_without_terms(self):
        status, data = self.request("POST","/api/payments",{"plan":"day","accepted":False},{"Idempotency-Key":"another-long-key"})
        self.assertEqual(status,400); self.assertEqual(data["error"],"terms_required")

    def test_demo_storage_cannot_take_real_payment(self):
        with patch.dict(os.environ, {"DEMO_EPHEMERAL_STORAGE":"1"}):
            status, state = self.request("GET", "/api/access/state")
            self.assertEqual(status, 200)
            self.assertFalse(state["checkout_available"])
            status, result = self.request("POST", "/api/payments", {"plan":"day","accepted":True},{"Idempotency-Key":"demo-payment-guard"})
            self.assertEqual(status, 503)
            self.assertEqual(result["error"], "persistent_storage_required")

    def test_bbox_validation_and_cached_geocode(self):
        status, data = self.request("GET", "/api/stations?south=40&west=20&north=60&east=80")
        self.assertEqual(status, 422); self.assertEqual(data["error"], "zoom_in")
        with server.connect() as db:
            db.execute("INSERT INTO geocode_cache(query,result,fetched_at) VALUES(?,?,?)", ("казань", json.dumps([{"lat":55.79,"lon":49.12,"label":"Казань"}]), server.now()))
        status, data = self.request("GET", "/api/geocode?q=%D0%9A%D0%B0%D0%B7%D0%B0%D0%BD%D1%8C")
        self.assertEqual(status, 200); self.assertTrue(data["cached"])
        self.assertEqual(data["results"][0]["label"], "Казань")

    def test_incomplete_station_is_not_filled_with_fake_live_data(self):
        station = server.enrich_station({"id":"42","lat":59.93,"lon":30.31,"updated":"давно не обновляли"})
        self.assertEqual(station["status"], "none")
        self.assertTrue(station["situation_summary"])
        self.assertIsNone(station["queue_minutes"])
        self.assertEqual(station["updated"], "давно не обновляли")

    def test_geocode_external_result_is_cached(self):
        raw = json.dumps([{"lat":"56.1","lon":"44.2","display_name":"Тестовый город","type":"city"}]).encode()
        with patch("server.urllib.request.urlopen", return_value=io.BytesIO(raw)) as request:
            results, cached = server.geocode("Тестовый город")
        self.assertFalse(cached); self.assertEqual(results[0]["lat"], 56.1)
        results, cached = server.geocode("  тестовый   город ")
        self.assertTrue(cached); self.assertEqual(request.call_count, 1)

    def test_station_comments_are_sanitized_and_summarized(self):
        raw = json.dumps([
            {"status":"queue","detail":"95 · Очередь 20–50 машин","created_at":"2026-09-15 01:00:20","on_site":True},
            {"status":"yes","detail":"92, 95, ДТ","created_at":"2026-09-15 00:55:38","author_reliable":True},
            {"status":"unknown","detail":"ignored","created_at":"2026-09-15 00:50:00"},
        ]).encode()
        with patch("server.urllib.request.urlopen", return_value=io.BytesIO(raw)):
            data = server.fetch_station_comments("test-comments-station")
        self.assertEqual(len(data["comments"]), 2)
        self.assertEqual(data["counts"]["queue"], 1)
        self.assertIn("очередь упомянули 1 раз", data["summary"])
        self.assertEqual(data["queue_ranges"], [[20, 50]])
        self.assertEqual(data["prediction"]["kind"], "queue")
        self.assertTrue(data["comments"][0]["on_site"])

    def test_notification_cron_is_protected_and_idempotent(self):
        self.assertEqual(self.request("POST", "/api/cron/notifications", {"run_key":"unauthorized"})[0], 401)
        config = {"mode":"point","location":{"lat":55.75,"lon":37.62},"fuels":["АИ-95"],"frequency":"сразу","night":False,"timezone":"Europe/Moscow"}
        with server.connect() as db:
            db.execute("INSERT INTO sessions(id,created_at,access_until) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET access_until=excluded.access_until", ("cron-session",server.now(),server.now()+3600))
            db.execute("INSERT INTO subscriptions(telegram_id,session_id,config,access_until,autopay,updated_at,active,last_checked_at,last_sent_at) VALUES(?,?,?,?,?,?,1,0,0) ON CONFLICT(telegram_id) DO UPDATE SET config=excluded.config,access_until=excluded.access_until,active=1,last_sent_at=0", ("cron-user","cron-session",json.dumps(config),server.now()+3600,0,server.now()))
        station = {"osm_id":"s1","brand":"Тест","addr":"Адрес","lat":55.75,"lon":37.62,"status":"yes","fuels_now":"95","updated":"сейчас","prices_now":{}}
        headers = {"Authorization":"Bearer test-cron-secret"}
        with patch("server.fetch_stations", return_value=([station], "live")):
            status, first = self.request("POST", "/api/cron/notifications", {"run_key":"run-1"}, headers)
            status2, duplicate = self.request("POST", "/api/cron/notifications", {"run_key":"run-1"}, headers)
        self.assertEqual(status, 200); self.assertEqual(first["mode"], "dry-run")
        self.assertEqual(first["stats"]["dry_run"], 1)
        self.assertEqual(status2, 200); self.assertTrue(duplicate["duplicate"])

    def test_bot_stop_and_resume(self):
        with server.connect() as db:
            db.execute("INSERT INTO subscriptions(telegram_id,session_id,config,access_until,autopay,updated_at,active,last_checked_at,last_sent_at) VALUES(?,?,?,?,?,?,1,0,0) ON CONFLICT(telegram_id) DO NOTHING", ("toggle-user","toggle-session","{}",0,0,server.now()))
        self.request("POST", "/api/bot/update", {"telegram_id":"toggle-user","text":"/stop"})
        with server.connect() as db: self.assertEqual(db.execute("SELECT active FROM subscriptions WHERE telegram_id=?", ("toggle-user",)).fetchone()["active"], 0)
        self.request("POST", "/api/bot/update", {"telegram_id":"toggle-user","text":"/resume"})
        with server.connect() as db: self.assertEqual(db.execute("SELECT active FROM subscriptions WHERE telegram_id=?", ("toggle-user",)).fetchone()["active"], 1)

    def test_payment_webhook_requires_secret_and_deduplicates(self):
        event = {"id":"event-1","event":"payment.canceled","object":{"id":"provider-1"}}
        self.assertEqual(self.request("POST", "/api/payment/webhook", event)[0], 403)
        headers = {"X-Payment-Webhook-Secret":"test-payment-secret"}
        self.assertEqual(self.request("POST", "/api/payment/webhook", event, headers)[0], 200)
        status, duplicate = self.request("POST", "/api/payment/webhook", event, headers)
        self.assertEqual(status, 200); self.assertTrue(duplicate["duplicate"])

    def test_lava_invoice_uses_dynamic_rub_amount_and_return_urls(self):
        captured = {}

        def fake_open(request, timeout):
            captured["request"] = request
            captured["timeout"] = timeout
            return io.BytesIO(json.dumps({"id":"contract-1","status":"new","paymentUrl":"https://app.lava.top/pay/test"}).encode())

        payment = {"id":"pb_lava_test","amount":199}
        with patch.object(server, "LAVA_API_KEY", "lava-test-key"), patch.object(server, "LAVA_OFFER_ID", "offer-test"), patch.object(server.urllib.request, "urlopen", side_effect=fake_open):
            invoice = server.create_lava_invoice(payment, "buyer@example.ru")
        payload = json.loads(captured["request"].data)
        self.assertEqual(captured["request"].full_url, "https://gate.lava.top/api/v3/invoice")
        self.assertEqual(captured["request"].get_header("X-api-key"), "lava-test-key")
        self.assertEqual(payload["amount"], 199)
        self.assertEqual(payload["currency"], "RUB")
        self.assertEqual(payload["periodicity"], "ONE_TIME")
        self.assertIn("payment=pb_lava_test", payload["successful_return_url"])
        self.assertEqual(invoice["paymentUrl"], "https://app.lava.top/pay/test")

    def test_lava_webhook_activates_access_and_is_idempotent(self):
        with server.connect() as db:
            db.execute("INSERT INTO sessions(id,created_at) VALUES(?,?) ON CONFLICT(id) DO NOTHING", ("lava-session",server.now()))
            db.execute("INSERT INTO payments(id,session_id,plan,amount,status,created_at,expires_at,idempotency_key,provider_id,recurring,refunded_at,buyer_email) VALUES(?,?,?,?,?,?,?,?,?,?,NULL,?)", ("pb_lava_webhook","lava-session","day",99,"pending",server.now(),server.now()+900,"lava-webhook-key","lava-contract",0,"buyer@example.ru"))
        event = {"eventType":"payment.success","contractId":"lava-contract","amount":99,"currency":"RUB","timestamp":"2026-09-15T05:00:00Z"}
        with patch.object(server, "LAVA_WEBHOOK_SECRET", "lava-hook-secret"):
            self.assertEqual(self.request("POST", "/api/lava/webhook", event)[0], 403)
            headers = {"X-Api-Key":"lava-hook-secret"}
            self.assertEqual(self.request("POST", "/api/lava/webhook", event, headers)[0], 200)
            status, duplicate = self.request("POST", "/api/lava/webhook", event, headers)
        self.assertEqual(status, 200); self.assertTrue(duplicate["duplicate"])
        with server.connect() as db:
            payment = db.execute("SELECT status FROM payments WHERE id=?", ("pb_lava_webhook",)).fetchone()
            session = db.execute("SELECT access_until FROM sessions WHERE id=?", ("lava-session",)).fetchone()
        self.assertEqual(payment["status"], "succeeded")
        self.assertGreater(session["access_until"], server.now())

    def test_free_map_paid_recommendations_and_public_bundle(self):
        self.cookie = None
        status, access = self.request("GET", "/api/access/state")
        self.assertEqual(status, 200)
        self.assertFalse(access["paid"])
        self.assertEqual(self.request("POST", "/api/recommendations", {"lat":55.75,"lon":37.62,"fuel":"95"})[0], 402)
        station = {"osm_id":"s1","brand":"Тест","addr":"Улица","lat":55.76,"lon":37.63,"status":"yes","fuels_now":"95"}
        with server.connect() as db:
            sid = self.cookie.split("=",1)[1]
            db.execute("UPDATE sessions SET access_until=? WHERE id=?", (server.now()+3600,sid))
        with patch("server.fetch_stations", return_value=([station], "live")):
            status, result = self.request("POST", "/api/recommendations", {"lat":55.75,"lon":37.62,"fuel":"95"})
        self.assertEqual(status, 200)
        self.assertEqual(len(result["options"]), 1)
        self.assertEqual(result["options"][0]["station_id"], "s1")
        self.assertNotIn("source", result)
        root = os.path.dirname(os.path.dirname(__file__))
        with open(os.path.join(root,"frontend","src","App.tsx"), encoding="utf-8") as file:
            app = file.read()
        self.assertNotIn("vectorgrid", app)
        self.assertNotIn("leaflet", app.lower())
        self.assertNotIn("map-config", app)
        self.assertNotIn("gdebenz", app)
        self.assertIn('aria-label="Карта заправок"', app)
        self.assertIn("maplibre-gl", app)

    def test_anonymous_chat_and_recovery(self):
        self.cookie = None
        status, result = self.request("GET", "/api/chat?city=%D0%9A%D0%B0%D0%B7%D0%B0%D0%BD%D1%8C")
        self.assertEqual(status, 200)
        self.assertEqual(result["messages"], [])
        status, identity = self.request("GET", "/api/auth/state")
        self.assertEqual(status, 200)
        self.assertEqual(identity["provider"], "anonymous")
        self.assertTrue(self.cookie)
        status, result = self.request("POST", "/api/chat", {"city":"Казань","body":"Бензин есть"})
        self.assertEqual(status, 201)
        self.assertEqual(result["message"]["display_name"], identity["name"])
        status, created = self.request("POST", "/api/account/recovery/create", {})
        self.assertEqual(status, 200)
        self.assertTrue(created["code"].startswith("PB-"))
        with server.connect() as db:
            self.assertIsNone(db.execute("SELECT account_id FROM recovery_keys WHERE token_hash=?", (created["code"],)).fetchone())
        self.cookie = None
        self.assertNotEqual(self.request("GET", "/api/auth/state")[1]["name"], identity["name"])
        status, restored = self.request("POST", "/api/account/recovery/restore", {"code":created["code"]})
        self.assertEqual(status, 200)
        self.assertTrue(restored["restored"])
        self.assertEqual(self.request("GET", "/api/auth/state")[1]["name"], identity["name"])
        status, replacement = self.request("POST", "/api/account/recovery/create", {})
        self.assertEqual(status, 200)
        self.assertNotEqual(replacement["code"], created["code"])
        self.assertEqual(self.request("POST", "/api/account/recovery/restore", {"code":created["code"]})[0], 403)

    def test_demo_recovery_requires_persistent_storage(self):
        with patch.dict(os.environ, {"DEMO_EPHEMERAL_STORAGE":"1"}):
            self.assertFalse(self.request("GET", "/api/account/recovery")[1]["available"])
            self.assertEqual(self.request("POST", "/api/account/recovery/create", {})[0], 503)

if __name__ == "__main__": unittest.main()
