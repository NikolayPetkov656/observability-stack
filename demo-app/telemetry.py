"""Shared by all three services: traces, metrics page and JSON logs."""
import json

from opentelemetry import trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.instrumentation.requests import RequestsInstrumentor
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from prometheus_client import start_http_server


def setup():
    # Service name and address come from the OTEL_... settings in compose.yaml.
    provider = TracerProvider()
    provider.add_span_processor(BatchSpanProcessor(OTLPSpanExporter()))
    trace.set_tracer_provider(provider)
    # Passes the trace id along with every call to another service.
    RequestsInstrumentor().instrument()
    start_http_server(8000)  # metrics at :8000/metrics
    return trace.get_tracer("demo")


def log(level, msg, **details):
    # The trace id is what links this log line to its trace.
    trace_id = format(trace.get_current_span().get_span_context().trace_id, "032x")
    print(json.dumps({"level": level, "msg": msg, **details, "trace_id": trace_id}))
