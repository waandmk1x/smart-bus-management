# Spark 4.0.5 Structured Streaming: Kafka -> MariaDB (pymysql trong foreachBatch).
# Jar Kafka bake sẵn vào image nên chạy không cần --packages / Ivy / mạng.
FROM apache/spark:4.0.5-python3
USER root
ARG MVN=https://repo1.maven.org/maven2
ADD --chmod=644 ${MVN}/org/apache/spark/spark-sql-kafka-0-10_2.13/4.0.5/spark-sql-kafka-0-10_2.13-4.0.5.jar /opt/spark/jars/
ADD --chmod=644 ${MVN}/org/apache/spark/spark-token-provider-kafka-0-10_2.13/4.0.5/spark-token-provider-kafka-0-10_2.13-4.0.5.jar /opt/spark/jars/
ADD --chmod=644 ${MVN}/org/apache/kafka/kafka-clients/3.9.1/kafka-clients-3.9.1.jar /opt/spark/jars/
ADD --chmod=644 ${MVN}/org/apache/commons/commons-pool2/2.12.0/commons-pool2-2.12.0.jar /opt/spark/jars/
RUN pip3 install --no-cache-dir pymysql==1.1.1 \
 && mkdir -p /opt/spark/work-dir/app /opt/spark/work-dir/checkpoints \
 && chown -R 185:185 /opt/spark/work-dir
COPY --chown=185:185 *.py /opt/spark/work-dir/app/
COPY log4j2.properties /opt/spark/conf/log4j2.properties
USER 185
ENV CHECKPOINT_DIR=/opt/spark/work-dir/checkpoints TZ=Asia/Ho_Chi_Minh
# local[3] + driver 1g (đủ cho ~1.500 msg/s của mô phỏng, vừa laptop 8 GB); ANSI mặc định của Spark 4 giữ nguyên (bật)
CMD ["/opt/spark/bin/spark-submit", "--master", "local[3]", "--driver-memory", "1g", \
     "--conf", "spark.sql.shuffle.partitions=6", \
     "--conf", "spark.sql.session.timeZone=Asia/Ho_Chi_Minh", \
     "--conf", "spark.driver.extraJavaOptions=-Duser.timezone=Asia/Ho_Chi_Minh -XX:MaxMetaspaceSize=256m -XX:MaxDirectMemorySize=128m -XX:+ExitOnOutOfMemoryError", \
     "--conf", "spark.ui.showConsoleProgress=false", \
     "/opt/spark/work-dir/app/streaming_job.py"]
