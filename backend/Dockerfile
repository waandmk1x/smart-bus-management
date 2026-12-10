# App quản lý: backend/ (API) + frontend/ (trang tĩnh, phục vụ cùng origin).
# Build từ thư mục gốc repo (cần cả frontend/): xem service "app" trong realtime/docker-compose.yml.
FROM node:24-alpine
WORKDIR /app
COPY backend/package.json backend/package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force
COPY backend/*.js ./
COPY frontend ./public
ENV NODE_ENV=production FRONTEND_DIR=public PORT=8888
USER node
EXPOSE 8888
CMD ["node", "server.js"]
