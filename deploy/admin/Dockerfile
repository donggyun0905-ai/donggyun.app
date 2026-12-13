FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app/ /app/
USER 10001:10001
# host 네트워크로 돌지만 127.0.0.1에만 연다 (Cloudflare Tunnel만 들어온다)
CMD ["uvicorn", "main:app", "--host", "127.0.0.1", "--port", "8087", "--workers", "1", "--no-server-header", "--proxy-headers", "--forwarded-allow-ips", "127.0.0.1"]
