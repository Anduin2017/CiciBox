# 独立社区版 Dockerfile（使用公开 python:3.12-slim，直接 docker compose up --build 即可构建）
FROM python:3.12-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
      ffmpeg ca-certificates \
    && pip install --no-cache-dir aioesphomeapi webrtcvad-wheels aiohttp \
    && groupadd -g 1654 app && useradd -u 1654 -g 1654 -M -s /usr/sbin/nologin app \
    && rm -rf /var/lib/apt/lists/*

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    HTTP_HOST=0.0.0.0 \
    HTTP_PORT=10401

RUN install -d -m 0755 /app
WORKDIR /app
COPY --chmod=644 gateway.py ./

USER 1654:1654
EXPOSE 10401

HEALTHCHECK --interval=30s --timeout=10s --start-period=15s --retries=3 \
  CMD ["python3", "gateway.py", "--healthcheck"]

ENTRYPOINT ["python3", "gateway.py"]
