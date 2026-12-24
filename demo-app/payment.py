"""Pretend payment service. 1 in 5 payments fails after a long wait."""
import random
import time

from flask import Flask
from opentelemetry.instrumentation.flask import FlaskInstrumentor
from opentelemetry.trace import StatusCode
from waitress import serve

from telemetry import log, setup

tracer = setup()
app = Flask(__name__)
FlaskInstrumentor().instrument_app(app)


@app.post("/pay")
def pay():
    broken = random.random() < 0.20
    with tracer.start_as_current_span("call payment provider") as span:
        time.sleep(random.uniform(1.0, 2.5) if broken else random.uniform(0.03, 0.1))
        if broken:
            span.set_status(StatusCode.ERROR, "timed out")
    if broken:
        log("error", "payment provider timed out")
        return {"error": "provider timed out"}, 504
    return {"paid": True}


serve(app, port=8080, threads=32)
