"""End-to-end smoke test: run the API, then `python3 -I backend/smoke.py [base_url]`."""
import base64
import json
import sys
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timedelta, timezone

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:5133/api"
COLOMBO = timezone(timedelta(hours=5, minutes=30))
NOW = datetime.now(COLOMBO)
YEAR, MONTH = NOW.year, NOW.month
TODAY = NOW.date()
RUN = uuid.uuid4().hex[:8]


def call(method, path, body=None, token=None, expect=200, raw=None, content_type="application/json"):
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    req = urllib.request.Request(BASE + path, method=method, data=data)
    req.add_header("Content-Type", content_type)
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(req) as r:
            status, text = r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        status, text = e.code, e.read().decode()
    assert status == expect, f"{method} {path} -> {status} (expected {expect}): {text}"
    return json.loads(text) if text else None


# Admin login
admin = call("POST", "/auth/login", {"email": "admin@goschool.lk", "password": "Admin123!"})
A = admin["token"]
assert admin["user"]["role"] == "Admin"

# Driver registers -> Pending, cannot use driver features yet
driver = call("POST", "/auth/register/driver", {
    "fullName": "Kamal Perera", "email": f"driver-{RUN}@test.lk", "password": "secret123",
    "phoneNumber": "0771234567", "registrationNumber": f"WP-{RUN[:4]}", "capacity": 1,
    "photoUrls": ["http://example.com/van.jpg"], "bankName": "BOC", "bankBranch": "Nugegoda", "bankAccountNumber": "123456",
})
D = driver["token"]
assert driver["user"]["status"] == "Pending"
call("GET", "/driver/me", token=D, expect=403)
call("POST", "/auth/register/driver", {"fullName": "x", "email": f"driver-{RUN}@test.lk", "password": "secret123",
     "phoneNumber": "1", "registrationNumber": "x", "capacity": 1}, expect=409)
call("POST", "/auth/login", {"email": f"driver-{RUN}@test.lk", "password": "wrong"}, expect=401)

# Parent registers -> Active immediately
parent = call("POST", "/auth/register/parent", {
    "fullName": "Nimali Silva", "email": f"parent-{RUN}@test.lk", "password": "secret123",
    "phoneNumber": "0719876543", "homeAddress": "Colombo 07", "homeLatitude": 6.9271, "homeLongitude": 79.8612,
})
P = parent["token"]
parent_id = parent["user"]["id"]

# Admin approves the driver
pending = call("GET", "/admin/drivers?status=Pending", token=A)
driver_id = driver["user"]["id"]
assert any(d["id"] == driver_id for d in pending)
call("POST", f"/admin/drivers/{driver_id}/approve", token=A)
call("POST", f"/admin/drivers/{driver_id}/approve", token=A, expect=409)
me = call("GET", "/driver/me", token=D)
assert me["user"]["status"] == "Active" and me["vehicle"]["approvalStatus"] == "Active"

# Driver sets up a route with stops
route = call("POST", "/driver/routes", {"name": "Nugegoda - Colombo 7", "pricePerDay": 300, "pricePerMonth": 6000}, token=D)
stop1 = call("POST", f"/driver/routes/{route['id']}/stops", {
    "sequence": 1, "school": "Royal College", "pickupAddress": "Reid Ave", "latitude": 6.9065, "longitude": 79.8615, "arrivalTime": "07:15",
}, token=D)
call("POST", f"/driver/routes/{route['id']}/stops", {
    "sequence": 2, "school": "Ananda College", "pickupAddress": "Maradana", "latitude": 6.93, "longitude": 79.87, "arrivalTime": "07:30",
}, token=D)
assert len(call("GET", "/driver/routes", token=D)[0]["stops"]) == 2

# Parent adds a student and finds the driver nearby
student = call("POST", "/parent/students", {
    "name": "Sahan", "school": "Royal College", "schoolAddress": "Reid Ave", "schoolLatitude": 6.9065, "schoolLongitude": 79.8615,
    "primaryContactNumber": "0719876543", "emergencyContactNumber": "0112345678",
}, token=P)
cards = call("GET", "/parent/drivers?school=royal", token=P)
card = next(c for c in cards if c["route"]["id"] == route["id"])
assert card["seatsAvailable"] == 1 and card["distanceKm"] < 5
assert not any(c["route"]["id"] == route["id"] for c in call("GET", "/parent/drivers?school=nonexistent", token=P))

# Seat application: apply, duplicate blocked, driver accepts
app = call("POST", "/parent/applications", {"studentId": student["id"], "routeId": route["id"], "routeStopId": stop1["id"]}, token=P)
call("POST", "/parent/applications", {"studentId": student["id"], "routeId": route["id"], "routeStopId": stop1["id"]}, token=P, expect=409)
inbox = call("GET", "/driver/applications?status=Pending", token=D)
assert [a["id"] for a in inbox] == [app["id"]]
call("POST", f"/driver/applications/{app['id']}/accept", token=D)
mine = call("GET", "/parent/applications", token=P)[0]
assert mine["status"] == "Accepted" and mine["driver"]["bank"]["bankName"] == "BOC" and mine["stop"]["arrivalTime"].startswith("07:15")
call("DELETE", f"/driver/stops/{stop1['id']}", token=D, expect=409)
call("DELETE", f"/parent/students/{student['id']}", token=P, expect=409)

# Capacity: vehicle holds 1, a second student cannot be accepted
student2 = call("POST", "/parent/students", {
    "name": "Dilki", "school": "Royal College", "schoolAddress": "Reid Ave", "schoolLatitude": 6.9065, "schoolLongitude": 79.8615,
    "primaryContactNumber": "0719876543", "emergencyContactNumber": "0112345678",
}, token=P)
app2 = call("POST", "/parent/applications", {"studentId": student2["id"], "routeId": route["id"], "routeStopId": stop1["id"]}, token=P)
full = call("POST", f"/driver/applications/{app2['id']}/accept", token=D, expect=409)
assert full["message"] == "Vehicle is full"
call("POST", f"/driver/applications/{app2['id']}/decline", token=D)

# Payments: parent submits bank slip, driver confirms, reminders then find nobody unpaid
call("POST", "/parent/payments", {"applicationId": app["id"], "billingYear": YEAR, "billingMonth": MONTH, "method": "Bank"}, token=P, expect=400)
assert call("POST", "/driver/reminders", {}, token=D)["sent"] == 0
pay = call("POST", "/parent/payments", {"applicationId": app["id"], "billingYear": YEAR, "billingMonth": MONTH, "method": "Bank",
                                         "slipImageUrl": "http://example.com/slip.jpg"}, token=P)
assert pay["status"] == "Pending" and pay["amount"] == 6000
sheet = call("GET", "/driver/payments", token=D)
assert sheet["items"][0]["payment"]["status"] == "Pending"
call("POST", f"/driver/payments/{pay['id']}/confirm", token=D)
call("POST", f"/driver/payments/{pay['id']}/confirm", token=D, expect=409)
first = next(i for i in call("GET", "/driver/payments", token=D)["items"] if i["applicationId"] == app["id"])
NEXT_YEAR, NEXT_MONTH = (YEAR + 1, 1) if MONTH == 12 else (YEAR, MONTH + 1)
assert first["paymentDay"] == min(TODAY.day, 28) and first["pricingType"] == "Monthly" and first["amountDue"] == 6000
assert first["fee"]["status"] == "Paid" and first["fee"]["dueOn"] == f"{NEXT_YEAR:04d}-{NEXT_MONTH:02d}-{first['paymentDay']:02d}"
assert first["payment"]["invoiceUrl"] is not None and first["parent"]["whatsApp"] == "94719876543"
assert call("POST", "/driver/reminders", {}, token=D)["sent"] == 0
call("POST", "/parent/payments", {"applicationId": app["id"], "billingYear": YEAR, "billingMonth": MONTH, "method": "Cash"}, token=P, expect=409)
cash = call("POST", "/driver/payments", {"applicationId": app["id"], "billingYear": YEAR, "billingMonth": MONTH + 1 if MONTH < 12 else 1}, token=D)
assert cash["method"] == "Cash" and cash["status"] == "Completed" and cash["invoiceUrl"] is not None
with urllib.request.urlopen(BASE[:-4] + cash["invoiceUrl"]) as r:
    assert "HF-" in r.read().decode()

# Driver subscription: receipt -> admin approves 30 days; suspended drivers only reach their subscription
state = call("GET", "/driver/subscription", token=D)
assert state["state"]["status"] == "NotActive" and state["state"]["paidUntil"] is None and state["price"] == 1500
call("POST", "/driver/subscription/payments", {"slipImageUrl": ""}, token=D, expect=400)
receipt = call("POST", "/driver/subscription/payments", {"slipImageUrl": "http://example.com/receipt.jpg"}, token=D)
assert receipt["status"] == "Pending" and receipt["amount"] == 1500 and receipt["invoiceUrl"] is None
call("POST", "/driver/subscription/payments", {"slipImageUrl": "http://example.com/receipt.jpg"}, token=D, expect=409)
row = next(r for r in call("GET", "/admin/subscriptions", token=A)["drivers"] if r["driver"]["id"] == driver_id)
assert row["waiting"]["id"] == receipt["id"] and row["state"]["status"] == "NotActive"
approved = call("POST", f"/admin/subscriptions/{receipt['id']}/approve", token=A)
assert approved["coversFrom"] == TODAY.isoformat() and approved["coversTo"] == (TODAY + timedelta(days=29)).isoformat()
state = call("GET", "/driver/subscription", token=D)["state"]
assert state["status"] == "Active" and state["paidUntil"] == (TODAY + timedelta(days=29)).isoformat()
assert call("GET", "/driver/me", token=D)["subscription"]["status"] == "Active"
with urllib.request.urlopen(BASE[:-4] + approved["invoiceUrl"]) as r:
    invoice = r.read().decode()
    assert r.status == 200 and "GS-" in invoice and "Kamal Perera" in invoice
try:
    urllib.request.urlopen(BASE[:-4] + "/invoices/nope")
    raise AssertionError("an unknown invoice key must give 404")
except urllib.error.HTTPError as e:
    assert e.code == 404
call("POST", f"/admin/drivers/{driver_id}/remind", token=A, expect=204)
assert any(p["payment"]["id"] == receipt["id"] for p in call("GET", "/admin/subscriptions", token=A)["payments"])
dash = call("GET", "/admin/dashboard", token=A)
assert dash["activeDrivers"] >= 1 and dash["subscriptions"]["active"] >= 1 and dash["subscriptions"]["revenue"] >= 1500

call("POST", f"/admin/users/{driver_id}/suspend", token=A)
D = call("POST", "/auth/login", {"email": f"driver-{RUN}@test.lk", "password": "secret123"})["token"]
assert call("GET", "/driver/subscription", token=D)["state"]["status"] == "Suspended"
blocked = call("GET", "/driver/routes", token=D, expect=403)
assert blocked["code"] == "suspended"
again = call("POST", "/driver/subscription/payments", {"slipImageUrl": "http://example.com/receipt2.jpg"}, token=D)
call("POST", f"/admin/subscriptions/{again['id']}/approve", token=A)
assert call("GET", "/driver/subscription", token=D)["state"]["status"] == "Active"
call("GET", "/driver/routes", token=D)
bad = call("POST", "/driver/subscription/payments", {"slipImageUrl": "http://example.com/blurry.jpg"}, token=D)
call("POST", f"/admin/subscriptions/{bad['id']}/reject", token=A, expect=204)
assert call("GET", "/driver/subscription", token=D)["waiting"] is None
call("POST", f"/admin/drivers/{driver_id}/subscription/cash", token=A)

settings = call("GET", "/admin/settings", token=A)
call("PUT", "/admin/settings", {**settings, "subscriptionPrice": 2000, "whatsAppNumber": "077 000 1111", "bankDetails": "BOC 123"}, token=A)
mine = call("GET", "/driver/subscription", token=D)
assert mine["price"] == 2000 and mine["whatsApp"] == "94770001111" and mine["bankDetails"] == "BOC 123"
call("PUT", "/admin/settings", settings, token=A)
call("PUT", "/auth/profile", {"fullName": "Kamal Perera", "phoneNumber": "0771234567", "whatsAppNumber": "+94 71 555 0000"}, token=D)
assert call("GET", "/auth/me", token=D)["user"]["whatsApp"] == "94715550000"
call("PUT", "/auth/profile", {"fullName": "Kamal Perera", "phoneNumber": "0771234567", "whatsAppNumber": ""}, token=D)
assert call("GET", "/auth/me", token=D)["user"]["whatsApp"] == "94771234567"
assert call("GET", "/parent/applications", token=P)[0]["driver"]["whatsApp"] == "94771234567"

# Admin read-only views and notifications
assert any(s["id"] == student["id"] and s["assignment"]["route"] == route["name"] for s in call("GET", "/admin/students", token=A))
assert any(p["payment"]["id"] == pay["id"] for p in call("GET", f"/admin/payments?year={YEAR}&month={MONTH}", token=A))
detail = call("GET", f"/admin/drivers/{driver_id}", token=A)
assert detail["acceptedSeats"] == 1 and len(detail["routes"][0]["stops"]) == 2
notes = call("GET", "/notifications", token=P)
assert len(notes) >= 3
call("POST", f"/notifications/{notes[0]['id']}/read", token=P, expect=204)

# File upload
boundary = "----smoke"
body = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"slip.png\"\r\nContent-Type: image/png\r\n\r\n").encode()
# A real 1x1 PNG: Cloudinary rejects files that are not valid images.
body += base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==") + f"\r\n--{boundary}--\r\n".encode()
url = call("POST", "/uploads", raw=body, token=P, content_type=f"multipart/form-data; boundary={boundary}")["url"]
assert url.endswith(".png")
with urllib.request.urlopen(url) as r:
    assert r.status == 200
assert call("PUT", "/auth/vehicle-photos", {"photoUrls": [url]}, token=D)["photoUrls"] == [url]
call("POST", "/uploads", raw=body.replace(b"slip.png", b"evil.exe"), token=P, content_type=f"multipart/form-data; boundary={boundary}", expect=400)

# Access management: suspension kills the session immediately, reactivation restores login
call("POST", f"/admin/users/{parent_id}/suspend", token=A)
call("GET", "/parent/students", token=P, expect=401)
call("POST", "/auth/login", {"email": f"parent-{RUN}@test.lk", "password": "secret123"}, expect=403)
call("POST", f"/admin/users/{parent_id}/reactivate", token=A)
P = call("POST", "/auth/login", {"email": f"parent-{RUN}@test.lk", "password": "secret123"})["token"]
assert len(call("GET", "/parent/students", token=P)) == 2

# Several devices: a second login keeps the first one signed in; logout only ends its own session
P2 = call("POST", "/auth/login", {"email": f"parent-{RUN}@test.lk", "password": "secret123"})["token"]
call("GET", "/parent/students", token=P)
call("POST", "/auth/logout", token=P2, expect=204)
call("GET", "/parent/students", token=P2, expect=401)
call("GET", "/parent/students", token=P)

# Profile: parents must keep a home location; drivers cannot shrink the van below the seats taken
call("PUT", "/auth/profile", {"fullName": "Nimali S", "phoneNumber": "0710000000"}, token=P, expect=400)
call("PUT", "/auth/profile", {"fullName": "Nimali S", "phoneNumber": "0710000000", "homeAddress": "Colombo 05",
     "homeLatitude": 6.89, "homeLongitude": 79.86}, token=P)
me = call("GET", "/auth/me", token=P)
assert me["user"]["fullName"] == "Nimali S" and me["home"]["homeAddress"] == "Colombo 05" and me["user"]["emailVerified"] is False
call("POST", "/auth/verify-email", {"code": "000000"}, token=P, expect=400)
call("PUT", "/driver/vehicle", {"registrationNumber": f"WP-{RUN[:4]}", "capacity": 0}, token=D, expect=400)
assert call("PUT", "/driver/vehicle", {"registrationNumber": f"WP-{RUN[:4]}", "capacity": 3}, token=D)["capacity"] == 3

# Parent fees: a daily route charges the days the van picked the child up, and its current month cannot be paid yet
daily = call("POST", "/driver/routes", {"name": "Daily run", "pricePerDay": 500, "pricePerMonth": 0, "pricingType": "Daily"}, token=D)
assert daily["pricingType"] == "Daily"
dstop = call("POST", f"/driver/routes/{daily['id']}/stops", {
    "sequence": 1, "school": "Royal College", "pickupAddress": "Reid Ave", "latitude": 6.9065, "longitude": 79.8615, "arrivalTime": "07:15",
}, token=D)
app3 = call("POST", "/parent/applications", {"studentId": student2["id"], "routeId": daily["id"], "routeStopId": dstop["id"]}, token=P)
call("POST", f"/driver/applications/{app3['id']}/accept", token=D)
for _ in range(2):
    call("POST", "/driver/trip/mark", {"applicationId": app3["id"], "type": "PickedUp"}, token=D)
item = next(i for i in call("GET", "/driver/payments", token=D)["items"] if i["applicationId"] == app3["id"])
assert item["pricingType"] == "Daily" and item["fee"]["days"] == 1 and item["fee"]["amount"] == 500 and item["fee"]["status"] == "Counting"
call("POST", "/parent/payments", {"applicationId": app3["id"], "billingYear": YEAR, "billingMonth": MONTH, "method": "Cash"}, token=P, expect=409)
call("POST", "/driver/payments", {"applicationId": app3["id"], "billingYear": YEAR, "billingMonth": MONTH}, token=D, expect=409)
assert call("PUT", f"/driver/applications/{app3['id']}/payment-day", {"paymentDay": 28}, token=D)["paymentDay"] == 28
call("PUT", f"/driver/applications/{app3['id']}/payment-day", {"paymentDay": 29}, token=D, expect=400)
seat = next(a for a in call("GET", "/parent/applications", token=P) if a["id"] == app3["id"])
assert seat["paymentDay"] == 28 and seat["route"]["pricingType"] == "Daily" and seat["fees"] == []

# Live trip and ratings need an accepted seat, so they work on whatever this run accepted above
accepted = [a for a in call("GET", "/parent/applications", token=P) if a["status"] == "Accepted"]
assert accepted
if accepted:
    app = next(a for a in accepted if a["route"]["pricingType"] == "Monthly")  # the daily seat already has pickups today
    assert app["tripActive"] is False and app["myRating"] is None
    call("POST", "/driver/trip/location", {"latitude": 6.9, "longitude": 79.86}, token=D, expect=409)
    call("POST", "/driver/trip/start", {"routeId": app["route"]["id"]}, token=D)
    call("POST", "/driver/trip/location", {"latitude": 6.9, "longitude": 79.86}, token=D, expect=204)
    riders = call("GET", "/driver/trip", token=D)["students"]
    assert any(r["applicationId"] == app["id"] and r["lastEvent"] is None for r in riders)
    call("POST", "/driver/trip/mark", {"applicationId": app["id"], "type": "PickedUp"}, token=D)
    t = call("GET", f"/parent/applications/{app['id']}/tracking", token=P)
    assert t["active"] and t["latitude"] == 6.9 and t["lastEvent"]["type"] == "PickedUp"
    call("POST", "/driver/trip/stop", token=D, expect=204)
    t = call("GET", f"/parent/applications/{app['id']}/tracking", token=P)
    assert not t["active"] and t["latitude"] is None

    driver_id = app["driver"]["id"]
    call("POST", "/parent/reviews", {"driverId": driver_id, "rating": 6}, token=P, expect=400)
    call("POST", "/parent/reviews", {"driverId": driver_id, "rating": 4, "comment": "On time"}, token=P)
    call("POST", "/parent/reviews", {"driverId": driver_id, "rating": 5}, token=P)
    assert call("GET", "/driver/me", token=D)["rating"] == {"average": 5.0, "count": 1}
    assert len(call("GET", f"/parent/drivers/{driver_id}/reviews", token=P)) == 1
print("accepted seats exercised:", len(accepted))

# Passwords: change needs the current one; forgot never reveals whether an email exists; reset rejects a wrong code
call("POST", "/auth/change-password", {"currentPassword": "wrong", "newPassword": "secret456"}, token=P, expect=400)
call("POST", "/auth/change-password", {"currentPassword": "secret123", "newPassword": "secret456"}, token=P)
call("POST", "/auth/login", {"email": f"parent-{RUN}@test.lk", "password": "secret123"}, expect=401)
P = call("POST", "/auth/login", {"email": f"parent-{RUN}@test.lk", "password": "secret456"})["token"]
known = call("POST", "/auth/forgot-password", {"email": f"parent-{RUN}@test.lk"})
assert known == call("POST", "/auth/forgot-password", {"email": f"nobody-{RUN}@test.lk"})
call("POST", "/auth/reset-password", {"email": f"parent-{RUN}@test.lk", "code": "abc", "newPassword": "secret789"}, expect=400)
call("POST", "/auth/reset-password", {"email": f"nobody-{RUN}@test.lk", "code": "000000", "newPassword": "secret789"}, expect=400)
call("POST", "/auth/logout", token=P, expect=204)
call("GET", "/parent/students", token=P, expect=401)

print(f"SMOKE OK ({RUN})")
