# Mô phỏng SUMO + producer Kafka. Build cục bộ nhanh: --build-arg BASE_IMAGE=sbm-python-sim:base
ARG BASE_IMAGE=python:3.11-slim
FROM ${BASE_IMAGE}
# Thư viện hệ thống mà binary eclipse-sumo cần (bản slim không có sẵn)
RUN apt-get update && apt-get install -y --no-install-recommends \
      libexpat1 libx11-6 libxext6 libxrender1 libxft2 libfontconfig1 libgl1 libglu1-mesa \
      libxcursor1 libxinerama1 libxfixes3 libxi6 libxrandr2 libgomp1 libatomic1 \
    && rm -rf /var/lib/apt/lists/*
COPY requirements.txt /tmp/requirements.txt
# wheel eclipse-sumo ~128 MB hay timeout -> timeout dài, retry nhiều
RUN pip install --no-cache-dir --timeout 300 --retries 10 -r /tmp/requirements.txt
ENV SUMO_HOME=/usr/local/lib/python3.11/site-packages/sumo \
    PYTHONUNBUFFERED=1 TZ=Asia/Ho_Chi_Minh
WORKDIR /app
COPY . /app
# docker-entrypoint: seed DB nếu trống rồi chạy mô phỏng (SIM_PROFILE/SIM_SCALE/SIM_SPEED/SIM_WARMUP_S)
CMD ["python", "/app/run-simulation.py"]
