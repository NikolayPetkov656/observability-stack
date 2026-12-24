"""Pretend product list. 1 in 10 database queries is slow."""
import random
import time

from flask import Flask
from opentelemetry.instrumentation.flask import FlaskInstrumentor
from waitress import serve

from telemetry import log, setup

tracer = setup()
app = Flask(__name__)
FlaskInstrumentor().instrument_app(app)


@app.get("/products")
def products():
    slow = random.random() < 0.10
    with tracer.start_as_current_span("database: SELECT products"):
        time.sleep(random.uniform(0.8, 2.5) if slow else random.uniform(0.005, 0.05))
    if slow:
        log("warn", "slow database query")
    return {"products": ["hat", "shoes"]}


serve(app, port=8080, threads=32)
