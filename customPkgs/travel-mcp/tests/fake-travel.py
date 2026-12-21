"""A fake Dawarich or AirTrail for tests/test.sh, on the loopback. Usage:
fake-travel.py dawarich|airtrail PORTFILE LOGFILE. Every request is logged as
one JSON line {method, path, query, auth, type, body}. The key it takes is KEY;
READONLY_KEY is one that only reads (AirTrail)."""

import json
import sys
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KEY = "k" * 64
READONLY_KEY = "r" * 64
KIND = sys.argv[1]


def tool(name, about="", read=True):
    return {"name": name, "description": about, "inputSchema": {"type": "object"}, "outputSchema": {"type": "object"},
            "annotations": {"readOnlyHint": read}}


FLIGHT = {
    "id": 7, "date": "2026-11-02", "datePrecision": "day", "departure": "2026-11-02T10:00:00+01:00",
    "arrival": "2026-11-02T12:00:00+00:00", "departureScheduled": None, "arrivalScheduled": None,
    "takeoffScheduled": None, "takeoffActual": None, "landingScheduled": None, "landingActual": None,
    "duration": 10800, "distanceKm": 1000, "distanceSource": "calculated", "manualDistanceKm": None,
    "departureTerminal": "2E", "departureGate": "K41", "arrivalTerminal": None, "arrivalGate": None,
    "flightNumber": "AF1234", "aircraftReg": "F-ABCD", "note": "old note",
    "from": {"id": 11, "iata": "CDG"}, "to": {"id": 12, "iata": "LHR"}, "airline": {"id": 3, "name": "Air France"},
    "aircraft": None, "track": {"points": 200},
    "passengers": [{"id": 70, "user": {"id": "u1", "displayName": "Me"}, "guestName": None, "seat": "window",
                    "seatNumber": "12A", "seatClass": "economy", "flightReason": "leisure"},
                   {"id": 71, "user": None, "guestName": "Ann", "seat": None, "seatNumber": None, "seatClass": None,
                    "flightReason": None}]}
SHARE = {"id": 4, "slug": "mine", "expiresAt": None, "showMap": True, "showStats": True, "showFlightList": False,
         "flightSelection": "mine", "dateFrom": None, "dateTo": None, "showFlightNumbers": True, "showAirlines": True,
         "showAircraft": False, "showTimes": False, "showTracks": False, "showDates": True, "showSeat": True,
         "createdAt": "2026-01-01T00:00:00Z"}
TOOLS = {
    "airtrail": [tool("airtrail_list_flights", "The flights; airtrail_get_flight gives one."),
                 tool("airtrail_get_flight"), tool("airtrail_update_flight", "Replaces it.", False),
                 tool("airtrail_lookup_flight_details", "Fills airtrail_update_flight's fields.", False),
                 tool("airtrail_list_shares"), tool("airtrail_update_share", "", False)],
    "dawarich": [tool("get_timeline", "Days."), tool("get_latest_location")],
}
TRACKS = {"type": "FeatureCollection", "features": [
    {"type": "Feature", "geometry": {"type": "LineString", "coordinates": [[2.1, 48.1], [2.2, 48.2]]},
     "properties": {"id": 5, "distance": 1200, "dominant_mode": "walking"}}]}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def answer(self, code, body, headers=()):
        raw = b"" if body is None else json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        for k, v in headers:
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(raw)

    def handle_any(self):
        url = urllib.parse.urlsplit(self.path)
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        kind = self.headers.get("Content-Type", "")
        try:
            body = json.loads(raw) if raw else None
        except ValueError:
            body = raw.decode("utf-8", "replace")
        auth = self.headers.get("Authorization", "")
        with open(sys.argv[3], "a", encoding="utf-8") as f:
            f.write(json.dumps({"method": self.command, "path": url.path, "query": url.query, "auth": auth,
                                "type": kind.split(";")[0], "body": body}) + "\n")
        path = url.path
        if KIND == "airtrail" and path == "/api/v1" and self.command == "GET":
            return self.answer(200, {"instance": {"version": "3.15.1"}})
        if path == "/moved/api/v1/users/me":
            return self.answer(302, None, [("Location", "https://elsewhere.example/")])
        if auth not in (f"Bearer {KEY}", f"Bearer {READONLY_KEY}"):
            return self.answer(401, {"error": {"code": "unauthorized", "message": "A valid credential is required"}}
                               if KIND == "airtrail" else None)
        if path == ("/api/mcp" if KIND == "airtrail" else "/api/v1/mcp"):
            return self.rpc(body)
        return (self.airtrail if KIND == "airtrail" else self.dawarich)(path.removeprefix("/api/v1"), body)

    do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = handle_any

    def rpc(self, msg):
        if msg["method"] == "tools/list":
            result = {"tools": TOOLS[KIND]}
        else:
            name, args = msg["params"]["name"], msg["params"]["arguments"]
            value = {"airtrail_get_flight": FLIGHT, "airtrail_list_shares": [SHARE]}.get(name, {"called": name, "with": args})
            result = {"content": [{"type": "text", "text": json.dumps(value)}], "structuredContent": value}
            if name not in [t["name"] for t in TOOLS[KIND]]:
                result = {"content": [{"type": "text", "text": f"no tool {name}"}], "isError": True}
        self.answer(200, {"jsonrpc": "2.0", "id": msg["id"], "result": result})

    def airtrail(self, path, body):
        if path == "/me":
            scopes = ["profile.read", "flight.read.own"] + ([] if READONLY_KEY in self.headers["Authorization"]
                                                            else ["flight.update.own"])
            return self.answer(200, {"data": {"id": "u1", "displayName": "Me", "credential": {"scopes": scopes}}})
        self.answer(404, {"error": {"code": "not_found", "message": "No such thing"}})

    def dawarich(self, path, body):
        paging = [("X-Current-Page", "1"), ("X-Total-Pages", "3"), ("X-Total-Count", "250")]
        if path == "/users/me":
            return self.answer(200, {"user": {"email": "me@example.org", "api_key": "leaked"}},
                               [("X-Dawarich-Version", "1.26.0")])
        if path == "/tracks":
            return self.answer(200, TRACKS, paging)
        if path == "/visits/404":
            return self.answer(404, {"error": "Record not found"})
        if path == "/visits" and self.command == "POST" and not body["visit"].get("name"):
            return self.answer(422, {"error": "Failed", "errors": ["Name can't be blank"]})
        if self.command == "GET" and path in ("/visits", "/points", "/places"):
            return self.answer(200, [{"id": 1}, {"id": 2}], paging)
        if path == "/points":
            return self.answer(200, {"data": [{"id": i} for i, _ in enumerate(body["locations"])]})
        if path == "/webhooks":
            return self.answer(201, {"id": 1, "secret": "whsec", "url": "https://x.example"})
        if self.command == "DELETE" and path != "/points/bulk_destroy":
            return self.answer(204, None)
        self.answer(200, {"path": path, "body": body if isinstance(body, dict) else None})


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[2], "w", encoding="utf-8") as f:
    f.write(str(server.server_port))
server.serve_forever()
