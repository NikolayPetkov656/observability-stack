# One image for all three demo services. compose.yaml picks which file to run.
FROM python:3.14.11-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY *.py .
USER nobody
CMD ["python", "-u", "app.py"]
