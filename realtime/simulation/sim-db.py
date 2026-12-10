"""Kết nối MariaDB (pymysql) tự nối lại, tham số lấy từ biến môi trường (DB_HOST/PORT/NAME/USER/PASSWORD).
Ngắt mạch: sau lỗi kết nối, mọi thao tác DB bị từ chối ngay trong BREAK_S giây để vòng mô phỏng không bị treo."""
import os
import time
import pymysql

BREAK_S = 30
_CONN_ERR = (2002, 2003, 2006, 2013, 2014)   # không kết nối được / mất kết nối / hết thời gian đọc


class Db:
    def __init__(self):
        self.conn = None
        self.down_until = 0.0
        self.connect()

    def connect(self):
        self.conn = pymysql.connect(
            host=os.environ.get("DB_HOST", "127.0.0.1"), port=int(os.environ.get("DB_PORT", "3306")),
            user=os.environ.get("DB_USER", "sim_writer"), password=os.environ["DB_PASSWORD"],
            database=os.environ.get("DB_NAME", "smart_bus_db"), charset="utf8mb4", autocommit=True,
            connect_timeout=3, read_timeout=5, write_timeout=5)

    def _run(self, fn):
        if time.monotonic() < self.down_until:
            raise pymysql.err.OperationalError(2003, "DB tạm ngắt (ngắt mạch), bỏ qua thao tác")
        try:
            self.conn.ping(reconnect=True)  # mất kết nối thì nối lại
            with self.conn.cursor() as c:
                return fn(c)
        except (pymysql.err.InterfaceError, OSError) as e:
            self.down_until = time.monotonic() + BREAK_S
            raise pymysql.err.OperationalError(2013, f"mất kết nối DB: {e}") from e
        except pymysql.err.OperationalError as e:
            if e.args[0] in _CONN_ERR:
                self.down_until = time.monotonic() + BREAK_S
            raise

    def execute(self, sql, args=None):
        def f(c):
            c.execute(sql, args)
            return c.lastrowid
        return self._run(f)

    def many(self, sql, rows):
        self._run(lambda c: c.executemany(sql, rows))

    def query(self, sql, args=None):
        def f(c):
            c.execute(sql, args)
            return c.fetchall()
        return self._run(f)

    def scalar(self, sql, args=None):
        rows = self.query(sql, args)
        return rows[0][0] if rows else None
