FROM python:3.11-slim
WORKDIR /app
RUN pip install --no-cache-dir pymysql==1.1.1
COPY dashboard-server.py dashboard-queries.py index.html dashboard.js dashboard.css ./
USER nobody
EXPOSE 8090
CMD ["python", "-u", "dashboard-server.py"]
