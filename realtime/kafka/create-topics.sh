#!/bin/sh
# Tạo các topic của pipeline (service kafka-init). Chạy lại an toàn: --if-not-exists, rồi luôn --alter retention/segment.
set -e
BOOTSTRAP=kafka:19092
TOPICS=/opt/kafka/bin/kafka-topics.sh
CONFIGS=/opt/kafka/bin/kafka-configs.sh
# Giữ 1 giờ; segment.ms ngắn để segment đang ghi được đóng và xóa (mặc định 7 ngày thì retention không có hiệu lực)
CFG="retention.ms=3600000,segment.ms=600000"

create() {  # create <topic> <số partition>
  "$TOPICS" --bootstrap-server "$BOOTSTRAP" --create --if-not-exists \
    --topic "$1" --partitions "$2" --replication-factor 1
  # cấu hình đặt bằng alter: áp cho cả topic mới lẫn topic đã có (--if-not-exists không đổi topic cũ)
  "$CONFIGS" --bootstrap-server "$BOOTSTRAP" --alter --entity-type topics --entity-name "$1" --add-config "$CFG"
}

create traffic.vehicle.snapshot 3   # mọi xe, 1 bản ghi/giây (lưu lượng lớn nhất)
create bus.gps 1                    # xe buýt, 5 giây/lần
create bus.ticket.scan 1            # lượt quẹt vé lên (tap_in) / xuống (tap_out) khi xe dừng ở trạm
"$TOPICS" --bootstrap-server "$BOOTSTRAP" --list
