"""Seeds a sample account with three ended trips through the app's own API (M12, HANDOFF §11).

Usage: pip install pycognito requests
       python backend/scripts/seed_sample.py app/lib/amplify_outputs.dart <email> <password>
Writes Trip/Item/Check records with the same fields as the app's toJson() and pushes each
trip's path through pushPositions (Amazon Location tracker, which keeps 30 days of history).
"""
import json, math, re, sys, uuid
from datetime import datetime, timedelta, timezone

import requests
from pycognito import Cognito

outputs, email, password = sys.argv[1:4]
src = open(outputs, encoding="utf-8").read()
pool = re.search(r'"user_pool_id":\s*"([^"]+)"', src).group(1)
client = re.search(r'"user_pool_client_id":\s*"([^"]+)"', src).group(1)
url = re.search(r'"url":\s*"(https://[^"]+appsync-api[^"]+)"', src).group(1)

u = Cognito(pool, client, username=email)
u.authenticate(password=password)
headers = {"Authorization": u.id_token, "Content-Type": "application/json"}


def gql(query, variables):
    r = requests.post(url, headers=headers, json={"query": query, "variables": variables}, timeout=30)
    body = r.json()
    if body.get("errors"):
        raise SystemExit(f"GraphQL error: {body['errors'][0].get('message')}")
    return body["data"]


def create(model, record):
    gql(f"mutation M($input: Create{model}Input!) {{ create{model}(input: $input) {{ id }} }}",
        {"input": record})


iso = lambda t: t.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")
new_id = lambda: str(uuid.uuid4())


def metres(a, b):
    dlat = (b[0] - a[0]) * 111_320
    dlng = (b[1] - a[1]) * 111_320 * math.cos(math.radians(a[0]))
    return math.hypot(dlat, dlng)


def walk(points, t, out, speed=1.2, step=40):
    """Appends fixes every ~step m from points[0] to points[-1]; returns the end time."""
    for a, b in zip(points, points[1:]):
        n = max(1, int(metres(a, b) // step))
        for i in range(1, n + 1):
            p = (a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n)
            t += timedelta(seconds=metres(a, b) / n / speed)
            out.append({"lat": round(p[0], 6), "lng": round(p[1], 6), "t": iso(t), "accuracy": 8.0})
    return t


def seed(title, start, legs, items, missing_at=None):
    """legs: [(route points, place name, stay minutes)], the last stay may be 0."""
    trip_id = new_id()
    item_ids = {name: new_id() for name, _ in items}
    path = [{"lat": legs[0][0][0][0], "lng": legs[0][0][0][1], "t": iso(start), "accuracy": 8.0}]
    checks, t = [], start
    for route, place, stay in legs:
        t = walk(route, t, path)
        if not stay:
            continue
        arrived, t = t, t + timedelta(minutes=stay)
        missing = [item_ids[missing_at[1]]] if missing_at and missing_at[0] == place else []
        checks.append({
            "id": new_id(), "tripId": trip_id, "type": "DEPARTURE", "status": "ANSWERED",
            "lat": route[-1][0], "lng": route[-1][1], "placeName": place,
            "arrivedAt": iso(arrived), "departedAt": iso(t), "stayMinutes": stay,
            "presentItemIds": [i for i in item_ids.values() if i not in missing],
            "missingItemIds": missing, "answeredAt": iso(t + timedelta(minutes=1)),
            "answeredVia": "APP", "previousAnswers": "[]",
        })
    end = datetime.fromisoformat(path[-1]["t"].replace("Z", "+00:00")) + timedelta(minutes=2)
    distance = sum(metres((a["lat"], a["lng"]), (b["lat"], b["lng"])) for a, b in zip(path, path[1:]))
    create("Trip", {"id": trip_id, "title": title, "status": "ENDED", "startedAt": iso(start),
                    "endedAt": iso(end), "distanceM": round(distance, 1)})
    lost = missing_at[1] if missing_at else None
    for name, category in items:
        create("Item", {"id": item_ids[name], "tripId": trip_id, "name": name, "category": category,
                        "addedManually": True, "status": "MISSING" if name == lost else "WITH_ME"})
    create("Check", {"id": new_id(), "tripId": trip_id, "type": "START_FITCHECK", "status": "ANSWERED",
                     "lat": path[0]["lat"], "lng": path[0]["lng"], "arrivedAt": iso(start),
                     "presentItemIds": list(item_ids.values()), "missingItemIds": [],
                     "answeredAt": iso(start), "answeredVia": "APP", "previousAnswers": "[]"})
    for c in checks:
        create("Check", c)
    stored = gql("mutation P($tripId: ID!, $points: AWSJSON!) { pushPositions(tripId: $tripId, points: $points) }",
                 {"tripId": trip_id, "points": json.dumps(path)})["pushPositions"]
    print(f"{title}: {len(items)} items, {len(checks)} stops, {len(path)} fixes, {distance:.0f} m, push={stored}")


now = datetime.now(timezone.utc).replace(second=0, microsecond=0)
day = lambda n, hh, mm: (now - timedelta(days=n)).replace(hour=hh, minute=mm)  # UTC

seed("Connaught Place shopping", day(6, 5, 30), [
    ([(28.6328, 77.2197), (28.6340, 77.2185), (28.6334, 77.2170)], "Wenger's, A Block", 25),
    ([(28.6334, 77.2170), (28.6318, 77.2160), (28.6300, 77.2176)], "Janpath Market", 30),
    ([(28.6300, 77.2176), (28.6286, 77.2195), (28.6270, 77.2186)], "", 0),
], [("silver jhumka, left ear", "EARRINGS"), ("steel analog watch", "WATCH"),
    ("black sunglasses", "EYEWEAR"), ("house keys with red tag", "KEYS")],
    missing_at=("Janpath Market", "silver jhumka, left ear"))

seed("Hauz Khas dinner", day(3, 13, 0), [
    ([(28.5494, 77.2001), (28.5512, 77.1975), (28.5535, 77.1946)], "Hauz Khas Village cafe", 50),
    ([(28.5535, 77.1946), (28.5520, 77.1960), (28.5500, 77.1990)], "", 0),
], [("gold nose pin", "NOSE_PIN"), ("brown leather wallet", "WALLET_PURSE"), ("car keys", "KEYS")])

seed("Lodhi Garden walk", day(1, 1, 30), [
    ([(28.5918, 77.2273), (28.5932, 77.2245), (28.5945, 77.2210)], "Lodhi Garden lawns", 20),
    ([(28.5945, 77.2210), (28.5930, 77.2190), (28.5912, 77.2215), (28.5918, 77.2265)], "", 0),
], [("silver bangles", "BANGLE_BRACELET"), ("reading glasses", "EYEWEAR")])
