FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1

RUN apt-get update && apt-get install -y --no-install-recommends \
    nasm \
    gcc \
    libc6-dev \
    binutils \
    tesseract-ocr \
    tesseract-ocr-eng \
    tesseract-ocr-tur \
    libgl1 \
    libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

RUN bash assembly/build_cloud_native.sh

CMD ["sh", "-c", "uvicorn cloud.server:app --host 0.0.0.0 --port ${PORT:-10000}"]

