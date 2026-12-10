"""Seed DB từ kịch bản SUMO vào schema 20 bảng (idempotent: chạy lại không nhân đôi). Dùng: python seed-database.py
Mạng đường/trạm/tuyến lấy từ OpenStreetMap; xe, tài xế, hành khách, vé là DỮ LIỆU SINH GIẢ LẬP (xem README)."""
import importlib
import os
import sumolib

cfg = importlib.import_module("scenario-config")
Db = importlib.import_module("sim-db").Db
network = importlib.import_module("seed-network")
fleet = importlib.import_module("seed-fleet-tickets")
TABLES = ("ROAD", "SEGMENT", "STOP", "ROUTE", "ROUTE_STOP", "BUS", "DRIVER", "APP_USER", "PASSENGER", "TICKET")


def seed_all(db):
    net = sumolib.net.readNet(os.path.join(cfg.SCEN, "net.net.xml.gz"))
    print("seed road, segment:", network.seed_roads_segments(db, net), flush=True)
    print("seed stop:", network.seed_stops(db, net), flush=True)
    print("seed route, route_stop:", network.seed_routes(db, net), flush=True)
    print("seed bus mô phỏng:", fleet.seed_buses(db), flush=True)
    print("seed driver mô phỏng:", fleet.seed_drivers(db), flush=True)
    pax = fleet.seed_passengers(db)
    print("seed hành khách:", len(pax), "| vé mô phỏng:", fleet.seed_tickets(db, pax), flush=True)


if __name__ == "__main__":
    d = Db()
    seed_all(d)
    for t in TABLES:
        print(f"{t}: {d.scalar(f'SELECT COUNT(*) FROM {t}')} dòng")
