#!/usr/bin/env python3
"""Local HTTP API for the Printer Report desktop widget."""

import asyncio
import json
import os
import sqlite3
import subprocess
import threading
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

import yaml

import db
import printer

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
CONFIG_PATH = os.path.join(SCRIPT_DIR, "config.yaml")
PORT = int(os.environ.get("PRINTER_REPORT_PORT", "8203"))
HOST = os.environ.get("PRINTER_REPORT_HOST", "127.0.0.1")
POLL_INTERVAL = int(os.environ.get("PRINTER_POLL_INTERVAL", "60"))
WIDGET_RELOADER = os.environ.get(
    "PRINTER_WIDGET_RELOADER",
    "/Applications/PrinterReport.app/Contents/MacOS/WidgetReloader",
)


def load_config():
    try:
        with open(CONFIG_PATH, "r", encoding="utf-8") as f:
            return yaml.safe_load(f) or {}
    except Exception:
        return {}


CONFIG = load_config()
PRINTER_IP = str((CONFIG.get("printer") or {}).get("ip_address") or "")
REPORT_DIR = str((CONFIG.get("report") or {}).get("output_dir") or "reports")
REPORT_FILE = str((CONFIG.get("report") or {}).get("output_file") or "printer_report.html")
REPORT_PATH = os.path.join(SCRIPT_DIR, REPORT_DIR, REPORT_FILE)


def localize_recorded_at(value):
    if not value:
        return ""
    try:
        dt = datetime.strptime(str(value), "%Y-%m-%d %H:%M:%S")
        return dt.replace(tzinfo=timezone.utc).astimezone().strftime("%Y-%m-%d %H:%M:%S")
    except Exception:
        return str(value)


def summarize():
    data = db.read_all_data()
    now = datetime.now()
    today = now.strftime("%Y-%m-%d")
    month = now.strftime("%Y-%m")
    if not data:
        return {
            "printer_ip": PRINTER_IP,
            "generated_at": now.strftime("%Y-%m-%d %H:%M"),
            "total_pages": 0,
            "total_days": 0,
            "active_days": 0,
            "avg_daily": 0,
            "total_net": 0,
            "busiest_day": {"date": "", "pages": 0},
            "last_date": "",
            "last_net": 0,
            "last_recorded_at": "",
            "today_date": today,
            "today_pages": 0,
            "today_recorded_at": "",
            "month_date": month,
            "month_pages": 0,
            "recent": [],
            "recent_total": 0,
            "first_date": "",
            "error": "no data",
        }

    total_days = len(data)
    active_days = sum(1 for d in data if d["net_increase"] > 0)
    total_net = sum(d["net_increase"] for d in data)
    avg_daily = round(total_net / total_days, 1) if total_days else 0
    busiest = max(data, key=lambda d: d["net_increase"])
    last = data[-1]
    recent = data[-14:]
    recent_total = sum(d["net_increase"] for d in recent)
    today_row = next((d for d in reversed(data) if d["date"] == today), None)
    month_pages = sum(d["net_increase"] for d in data if str(d["date"]).startswith(month + "-"))

    last_recorded_at = ""
    today_recorded_at = ""
    try:
        conn = sqlite3.connect(db.get_db_path(), timeout=5)
        row = conn.execute(
            "SELECT recorded_at FROM page_counts ORDER BY date DESC LIMIT 1"
        ).fetchone()
        today_row_db = conn.execute(
            "SELECT recorded_at FROM page_counts WHERE date = ? LIMIT 1", (today,)
        ).fetchone()
        conn.close()
        if row and row[0]:
            last_recorded_at = localize_recorded_at(row[0])
        if today_row_db and today_row_db[0]:
            today_recorded_at = localize_recorded_at(today_row_db[0])
    except Exception:
        pass

    return {
        "printer_ip": PRINTER_IP,
        "generated_at": datetime.now().strftime("%Y-%m-%d %H:%M"),
        "total_pages": int(last["total_page_count"]),
        "total_days": total_days,
        "active_days": active_days,
        "avg_daily": avg_daily,
        "total_net": int(total_net),
        "busiest_day": {
            "date": busiest["date"],
            "pages": int(busiest["net_increase"]),
        },
        "last_date": last["date"],
        "last_net": int(last["net_increase"]),
        "last_recorded_at": last_recorded_at,
        "today_date": today,
        "today_pages": int(today_row["net_increase"]) if today_row else 0,
        "today_recorded_at": today_recorded_at,
        "month_date": month,
        "month_pages": int(month_pages),
        "recent": [
            {"date": d["date"], "pages": int(d["net_increase"])}
            for d in recent
        ],
        "recent_total": int(recent_total),
        "first_date": data[0]["date"],
    }


def poll_printer_once():
    cfg = CONFIG.get("printer") or {}
    ip = str(cfg.get("ip_address") or "")
    if not ip:
        return
    community = str(cfg.get("community_string") or "public")
    timeout = int(cfg.get("timeout") or 5)
    asyncio.run(printer.get_printer_page_count(ip, community, timeout))
    db.fill_missing_dates()


def widget_signature():
    """Values shown by the widget; used to detect when a reload is needed."""
    try:
        summary = summarize()
    except Exception:
        return None
    return (
        summary.get("today_date"),
        summary.get("total_pages"),
        summary.get("today_pages"),
        summary.get("month_date"),
        summary.get("month_pages"),
        summary.get("total_days"),
        summary.get("active_days"),
    )


def reload_widget():
    if not os.path.exists(WIDGET_RELOADER):
        print(f"[{datetime.now():%Y-%m-%d %H:%M:%S}] widget reloader not found: {WIDGET_RELOADER}", flush=True)
        return False
    try:
        subprocess.run([WIDGET_RELOADER], check=True, timeout=10, capture_output=True)
        return True
    except Exception as exc:
        print(f"[{datetime.now():%Y-%m-%d %H:%M:%S}] widget reload failed: {exc}", flush=True)
        return False


def poll_loop():
    first_poll = True
    while True:
        try:
            before = widget_signature()
            poll_printer_once()
            after = widget_signature()
            if first_poll or after != before:
                if reload_widget():
                    print(
                        f"[{datetime.now():%Y-%m-%d %H:%M:%S}] widget reload triggered "
                        f"(before={before} after={after})",
                        flush=True,
                    )
                first_poll = False
        except Exception as exc:
            print(f"[{datetime.now():%Y-%m-%d %H:%M:%S}] poll error: {exc}", flush=True)
        time.sleep(POLL_INTERVAL)


class Handler(BaseHTTPRequestHandler):
    server_version = "PrinterReportAPI/1.0"

    def log_message(self, fmt, *args):
        return

    def _send(self, code, body, ctype):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = urlparse(self.path).path
        if path == "/api/health":
            self._send(200, b'{"ok":true}', "application/json; charset=utf-8")
            return
        if path in ("/api/summary", "/api/overview"):
            try:
                body = json.dumps(summarize(), ensure_ascii=False).encode("utf-8")
                self._send(200, body, "application/json; charset=utf-8")
            except Exception as exc:
                body = json.dumps({"error": str(exc)}).encode("utf-8")
                self._send(500, body, "application/json; charset=utf-8")
            return
        if path in ("/", "/index.html", "/report", "/printer_report.html"):
            try:
                with open(REPORT_PATH, "rb") as f:
                    body = f.read()
                self._send(200, body, "text/html; charset=utf-8")
            except FileNotFoundError:
                self._send(404, b"report not generated yet", "text/plain; charset=utf-8")
            return
        self._send(404, b"not found", "text/plain; charset=utf-8")


def main():
    db.init_db(SCRIPT_DIR)
    db.ensure_schema()
    threading.Thread(target=poll_loop, daemon=True).start()
    server = ThreadingHTTPServer((HOST, PORT), Handler)
    print(
        f"[{datetime.now():%Y-%m-%d %H:%M:%S}] printer report api on http://{HOST}:{PORT} "
        f"(SNMP poll every {POLL_INTERVAL}s)",
        flush=True,
    )
    server.serve_forever()


if __name__ == "__main__":
    main()
