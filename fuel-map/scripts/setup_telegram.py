#!/usr/bin/env python3
"""Configure webhook and command menu for an existing Telegram bot token."""
import json
import os
import secrets
import sys
import urllib.request

token=os.getenv("TELEGRAM_BOT_TOKEN","")
base=os.getenv("PUBLIC_BASE_URL","").rstrip("/")
secret=os.getenv("TELEGRAM_WEBHOOK_SECRET") or secrets.token_urlsafe(24)
if not token or not base:
    raise SystemExit("Set TELEGRAM_BOT_TOKEN and PUBLIC_BASE_URL")

def call(method,payload):
    request=urllib.request.Request(f"https://api.telegram.org/bot{token}/{method}",data=json.dumps(payload).encode(),headers={"Content-Type":"application/json"})
    with urllib.request.urlopen(request,timeout=15) as response:
        result=json.load(response)
    if not result.get("ok"): raise SystemExit(result)
    return result

call("setMyCommands",{"commands":[
    {"command":"start","description":"Запустить бота"},
    {"command":"help","description":"Как всё работает"},
    {"command":"account","description":"Доступ и автопродление"},
    {"command":"plans","description":"Тарифы"},
    {"command":"settings","description":"Настройки уведомлений"},
    {"command":"autopay","description":"Управление автопродлением"},
    {"command":"stop","description":"Остановить уведомления"}
]})
call("setWebhook",{"url":base+"/api/telegram/webhook","secret_token":secret,"allowed_updates":["message","edited_message"],"drop_pending_updates":True})
print("Webhook configured:",base+"/api/telegram/webhook")
print("Webhook secret configured; keep the same value in Vercel.")
