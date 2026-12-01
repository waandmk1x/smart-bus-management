#!/bin/sh
# Tạo các topic của pipeline (service kafka-init). Chạy lại an toàn nhờ --if-not-exists.
set -e
BOOTSTRAP=kafka:19092
TOPICS=/opt/kafka/bin/kafka-topics.sh

create() {  # create <topic> <số partition>
  "$TOPICS" --bootstrap-server "$BOOTSTRAP" --create --if-not-exists \
    --topic "$1" --partitions "$2" --replication-factor 1 --config retention.ms=3600000
}

create traffic.vehicle.snapshot 3   # mọi xe, 1 bản ghi/giây (lưu lượng lớn nhất)
create bus.gps 1                    # xe buýt, 5 giây/lần
create bus.ticket.scan 1            # lượt quẹt vé khi xe dừng ở trạm
"$TOPICS" --bootstrap-server "$BOOTSTRAP" --list
