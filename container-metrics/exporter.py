"""Turns Docker's own container statistics into Prometheus metrics.

Reads through the read-only Docker proxy, so nothing needs root access to the
machine (the usual tool, cAdvisor, wants privileged mode and the whole disk).
"""
import json
import os
import threading
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from prometheus_client import start_http_server
from prometheus_client.core import REGISTRY, CounterMetricFamily, GaugeMetricFamily
from prometheus_client.registry import Collector

DOCKER = os.environ["DOCKER_URL"]
LABELS = ["container", "service"]


def get(path):
    with urllib.request.urlopen(DOCKER + path, timeout=5) as response:
        return json.load(response)


def read(container):
    """One container's numbers, or None if it vanished while we were asking."""
    cid = container["Id"]
    try:
        stats = get(f"/containers/{cid}/stats?stream=false&one-shot=true")
        restarts = get(f"/containers/{cid}/json")["RestartCount"]
        memory = stats["memory_stats"]
        networks = (stats.get("networks") or {}).values()
        labels = [
            container["Names"][0].lstrip("/"),
            container["Labels"].get("com.docker.compose.service", ""),
        ]
        return labels, {
            "cpu": stats["cpu_stats"]["cpu_usage"]["total_usage"] / 1e9,
            # Leave out file cache: Linux gives it back when memory is needed.
            "memory": memory["usage"] - memory.get("stats", {}).get("inactive_file", 0),
            "rx": sum(n["rx_bytes"] for n in networks),
            "tx": sum(n["tx_bytes"] for n in networks),
            "restarts": restarts,
        }
    except (OSError, KeyError):
        return None


class DockerCollector(Collector):
    def describe(self):
        return []  # do not contact Docker at startup

    def collect(self):
        families = {
            "cpu": CounterMetricFamily("container_cpu_usage_seconds_total", "CPU time used", labels=LABELS),
            "memory": GaugeMetricFamily("container_memory_working_set_bytes", "Memory in use, without file cache", labels=LABELS),
            "rx": CounterMetricFamily("container_network_receive_bytes_total", "Bytes received", labels=LABELS),
            "tx": CounterMetricFamily("container_network_transmit_bytes_total", "Bytes sent", labels=LABELS),
            "restarts": GaugeMetricFamily("container_restarts", "Times Docker restarted it after a crash", labels=LABELS),
        }
        # If Docker cannot be reached this raises, the scrape fails, and "up"
        # becomes 0. Better a visible failure than quietly missing numbers.
        containers = get("/containers/json")
        with ThreadPoolExecutor(max_workers=8) as pool:
            for result in pool.map(read, containers):
                if result:
                    labels, values = result
                    for key, value in values.items():
                        families[key].add_metric(labels, value)
        yield from families.values()


REGISTRY.register(DockerCollector())
start_http_server(8000)
threading.Event().wait()
