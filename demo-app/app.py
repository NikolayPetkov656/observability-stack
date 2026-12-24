"""Pretend web shop. Makes up its own visitors, then asks catalog and payment."""
import os
import random
import threading
import time

import requests
from opentelemetry.trace import SpanKind, StatusCode
from prometheus_client import Counter, Histogram

from telemetry import log, setup

tracer = setup()
REQUESTS = Counter("http_requests_total", "Requests handled", ["path", "status"])
DURATION = Histogram(
    "http_request_duration_seconds", "How long requests took", ["path"],
    buckets=[0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 1.5, 2, 2.5, 3, 5],
)


def handle(path):
    """Returns (status, message)."""
    try:
        requests.get("http://demo-catalog:8080/products", timeout=5).raise_for_status()
        if path == "/checkout":
            requests.post("http://demo-payment:8080/pay", timeout=5).raise_for_status()
        return 200, "request handled"
    except requests.RequestException as error:
        service = "payment" if "payment" in str(error) else "catalog"
        return 500, f"{service} service failed"


def visitor():
    while True:
        path = random.choice(["/", "/products", "/cart", "/checkout"])
        start = time.perf_counter()
        with tracer.start_as_current_span(f"GET {path}", kind=SpanKind.SERVER) as span:
            status, msg = handle(path)
            seconds = time.perf_counter() - start
            span.set_attribute("http.response.status_code", status)
            if status == 500:
                span.set_status(StatusCode.ERROR, msg)
            level = "error" if status == 500 else "warn" if seconds > 0.8 else "info"
            log(level, msg, path=path, status=status, duration_ms=round(seconds * 1000))
        REQUESTS.labels(path, str(status)).inc()
        DURATION.labels(path).observe(seconds)
        time.sleep(random.uniform(0.2, 1.2))


# VISITORS=100 makes it a busy shop, to test the monitoring under load.
for _ in range(int(os.environ.get("VISITORS", "1"))):
    threading.Thread(target=visitor).start()
