"""A fake SparkyFitness for tests/test.sh: the REST routes the widgets read
and a stateless MCP endpoint, on the loopback. Usage: fake-sparkyfitness.py
PORTFILE LOGFILE. Every request is logged as one JSON line {method, path,
query, auth, body}. The API key it takes is KEY below; READONLY_KEY gets only
the read tools."""

import datetime
import json
import sys
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

KEY = "k" * 64
READONLY_KEY = "r" * 64
TODAY = datetime.date.today()


def day(offset):
    return (TODAY - datetime.timedelta(days=offset)).isoformat()


GOALS = {"calories": 2200, "protein": 150, "carbs": 250, "fat": 70, "water_goal_ml": 2500}
FOOD = [
    # 100 g servings: 200 g of chicken, 150 g of rice.
    {"meal_type": "Lunch", "quantity": 200, "serving_size": 100, "calories": 165, "protein": 31, "carbs": 0,
     "fat": 3.6, "dietary_fiber": 0},
    {"meal_type": "Lunch", "quantity": 150, "serving_size": 100, "calories": 130, "protein": 2.7, "carbs": 28,
     "fat": 0.3, "dietary_fiber": 0.4},
    {"meal_type": "Breakfast", "quantity": 1, "serving_size": 1, "calories": 400, "protein": 20, "carbs": 50,
     "fat": 12, "dietary_fiber": 5},
]


def entry(i, name, minutes, kcal, date, sets=0):
    return {"type": "individual", "id": f"e{i}", "name": name, "duration_minutes": minutes,
            "calories_burned": kcal, "entry_date": date, "sets": [{}] * sets}


def workout(i, date):
    return {"type": "preset", "id": f"w{i}", "name": "Push day", "entry_date": date, "total_duration_minutes": 60,
            "exercises": [{"calories_burned": 120, "sets": [{}] * 4}, {"calories_burned": 80, "sets": [{}] * 3}]}


TODAY_SESSIONS = [workout(0, day(0)), entry(1, "Active Calories", 0, 300, day(0))]
# Today, yesterday and the day before trained (a 3-day streak), 10 days ago
# too; 120 days ago is outside the 84 days.
HISTORY = TODAY_SESSIONS + [entry(2, "Running", 30, 300, day(1)), entry(3, "Rowing", 20, 150, day(2)),
                            entry(4, "Cycling", 45, 400, day(10)), entry(5, "Swimming", 40, 350, day(120))]
TOOLS = [
    {"name": "sparky_get_day_status", "description": "The day.", "inputSchema": {"type": "object"},
     "annotations": {"readOnlyHint": True}},
    {"name": "sparky_manage_exercise", "description": "Exercises.", "inputSchema": {"type": "object"}},
    {"name": "sparky_manage_food", "description": "Food.", "inputSchema": {"type": "object"}},
]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def send(self, code, payload):
        body = json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def record(self, body=None):
        url = urllib.parse.urlsplit(self.path)
        with open(sys.argv[2], "a", encoding="utf-8") as f:
            f.write(json.dumps({"method": self.command, "path": url.path,
                                "query": dict(urllib.parse.parse_qsl(url.query)),
                                "auth": self.headers.get("Authorization", ""), "body": body}) + "\n")
        return url.path, dict(urllib.parse.parse_qsl(url.query))

    def key(self):
        auth = self.headers.get("Authorization", "")
        return auth[7:] if auth.startswith("Bearer ") else ""

    def do_GET(self):
        path, query = self.record()
        if self.key() not in (KEY, READONLY_KEY):
            return self.send(401, {"error": "Unauthorized"})
        if path == "/api/daily-summary":
            return self.send(200, {
                "goals": GOALS, "adjustedGoals": None, "foodEntries": FOOD, "exerciseSessions": TODAY_SESSIONS,
                "waterIntake": 750, "supplementTotals": {"calories": 0, "protein": 0, "carbs": 0, "fat": 0},
                "calorieBalance": {"eaten": 925, "burned": 500, "remaining": 1775, "goal": 2700, "net": 425,
                                   "progress": 34}})
        if path == "/api/daily-summary/range":
            start = datetime.date.fromisoformat(query["startDate"])
            end = datetime.date.fromisoformat(query["endDate"])
            days = []
            while start <= end:
                eaten = 2150 if start.isoformat() == day(1) else 3000 if start.isoformat() == day(2) else 0
                days.append({"date": start.isoformat(), "eaten": eaten, "goal": 2200, "burned": 0, "remaining": 0,
                             "net": 0, "progress": 0, "bmr": 0, "exerciseSource": "none", "tdeeProjection": None,
                             "stepCalories": 0})
                start += datetime.timedelta(days=1)
            return self.send(200, {"days": days})
        if path == "/api/v2/exercise-entries/history":
            page, size = int(query.get("page", 1)), int(query.get("pageSize", 20))
            rows = HISTORY[(page - 1) * size: page * size]
            return self.send(200, {"sessions": rows, "pagination": {
                "page": page, "pageSize": size, "totalCount": len(HISTORY), "hasMore": page * size < len(HISTORY)}})
        return self.send(404, {"error": "Not found"})

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = json.loads(self.rfile.read(length) or b"{}")
        path, _ = self.record(body)
        if path != "/mcp":
            return self.send(404, {"error": "Not found"})
        if self.key() not in (KEY, READONLY_KEY):
            return self.send(401, {"error": "Unauthorized"})
        if "text/event-stream" not in self.headers.get("Accept", ""):
            return self.send(406, {"error": "Not Acceptable"})
        mid, method, params = body.get("id"), body.get("method"), body.get("params") or {}
        if method == "tools/list":
            tools = TOOLS if self.key() == KEY else TOOLS[:1]
            return self.send(200, {"jsonrpc": "2.0", "id": mid, "result": {"tools": tools}})
        if method == "tools/call":
            name, args = params.get("name"), params.get("arguments") or {}
            if self.key() == READONLY_KEY and name != "sparky_get_day_status":
                result = {"content": [{"type": "text", "text": "ERROR READ_ONLY_API_KEY"}], "isError": True}
            elif name == "sparky_manage_food" and args.get("action") == "log_water":
                result = {"content": [{"type": "text", "text": f"Logged {args['amount_ml']} ml of water"}]}
            elif name == "sparky_get_day_status":
                result = {"content": [{"type": "text", "text": "925 of 2200 kcal"}]}
            else:
                result = {"content": [{"type": "text", "text": f"ERROR unknown {name}"}], "isError": True}
            # As SSE, the way a server without JSON responses answers.
            data = json.dumps({"jsonrpc": "2.0", "id": mid, "result": result})
            payload = f"event: message\ndata: {data}\n\n".encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return None
        return self.send(200, {"jsonrpc": "2.0", "id": mid, "error": {"code": -32601, "message": "Method not found"}})


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(sys.argv[1], "w", encoding="utf-8") as f:
    f.write(str(server.server_address[1]))
server.serve_forever()
