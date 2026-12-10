"""Kết nối MariaDB (pymysql, mỗi luồng 1 kết nối), thử lại khi deadlock, chèn nhiều dòng một lệnh."""
import os
import threading
import time
from datetime import datetime, timedelta, timezone

import pymysql

VN = timezone(timedelta(hours=7))  # Việt Nam không có giờ mùa hè
_SQL_MODE = "STRICT_ALL_TABLES,ERROR_FOR_DIVISION_BY_ZERO,NO_ZERO_DATE,NO_ZERO_IN_DATE,NO_ENGINE_SUBSTITUTION"
_tl = threading.local()


def conn():
    c = getattr(_tl, "c", None)
    if c is not None:
        try:
            c.ping(reconnect=True)
            return c
        except pymysql.MySQLError:
            _tl.c = None
    _tl.c = pymysql.connect(
        host=os.environ.get("DB_HOST", "db"), port=int(os.environ.get("DB_PORT", "3306")),
        user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"],
        database=os.environ.get("DB_NAME", "smart_bus_db"), charset="utf8mb4",
        autocommit=True, connect_timeout=10, read_timeout=60,
        init_command=f"SET time_zone='+07:00', sql_mode='{_SQL_MODE}'")
    return _tl.c


def fmt(ms):
    """epoch ms -> chuỗi DATETIME giờ VN (+07:00), CẮT về giây (không làm tròn)."""
    return datetime.fromtimestamp(int(ms) // 1000, VN).strftime("%Y-%m-%d %H:%M:%S")


def retry(fn, tries=3):
    """Thử lại khi deadlock (1213) / hết chờ khóa (1205)."""
    for i in range(tries):
        try:
            return fn()
        except pymysql.err.OperationalError as e:
            if e.args[0] in (1213, 1205) and i < tries - 1:
                time.sleep(0.05 * (i + 1))
                continue
            raise


def multi_insert(head, tpl, rows, tail="", chunk=500):
    """INSERT nhiều dòng trong 1 lệnh (tpl: '(%s,%s,%s)'), chia lô `chunk` dòng."""
    cur = conn().cursor()
    for i in range(0, len(rows), chunk):
        part = rows[i:i + chunk]
        sql = f"{head} VALUES " + ",".join([tpl] * len(part)) + f" {tail}"
        params = [x for r in part for x in r]
        retry(lambda: cur.execute(sql, params))
