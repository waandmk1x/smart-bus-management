"""Kết nối MariaDB (pymysql) tự nối lại, tham số lấy từ biến môi trường (DB_HOST/PORT/NAME/USER/PASSWORD)."""
import os
import pymysql


class Db:
    def __init__(self):
        self.conn = None
        self.connect()

    def connect(self):
        self.conn = pymysql.connect(
            host=os.environ.get("DB_HOST", "127.0.0.1"), port=int(os.environ.get("DB_PORT", "3306")),
            user=os.environ.get("DB_USER", "sim_writer"), password=os.environ["DB_PASSWORD"],
            database=os.environ.get("DB_NAME", "smart_bus_db"), charset="utf8mb4", autocommit=True,
            connect_timeout=10, read_timeout=30, write_timeout=30)

    def cursor(self):
        self.conn.ping(reconnect=True)  # mất kết nối thì nối lại
        return self.conn.cursor()

    def execute(self, sql, args=None):
        with self.cursor() as c:
            c.execute(sql, args)
            return c.lastrowid

    def many(self, sql, rows):
        with self.cursor() as c:
            c.executemany(sql, rows)

    def query(self, sql, args=None):
        with self.cursor() as c:
            c.execute(sql, args)
            return c.fetchall()

    def scalar(self, sql, args=None):
        rows = self.query(sql, args)
        return rows[0][0] if rows else None
