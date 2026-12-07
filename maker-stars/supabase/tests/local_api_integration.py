"""Local-only HTTP integration: real Supabase Auth, Mailpit and PostgREST.
Never accepts a remote URL, production key, or real recipient.
"""
import json
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

def local_url(value):
    parsed = urllib.parse.urlsplit(value)
    if parsed.scheme != "http" or parsed.hostname not in ("127.0.0.1", "localhost") or parsed.username or parsed.password:
        raise RuntimeError("Only disposable loopback services are permitted")
    return value.rstrip("/")

with open(sys.argv[1], encoding="utf-8") as file:
    config = json.load(file)
api = local_url(config["API_URL"])
mail = local_url(config.get("MAILPIT_URL") or config.get("INBUCKET_URL") or "http://127.0.0.1:54324")
key = config.get("PUBLISHABLE_KEY") or config["ANON_KEY"]

def request(url, payload=None, token=None, expected=(200,), api_request=True):
    headers = {"Accept": "application/json"}
    if api_request:
        headers["apikey"] = key
        if token:
            headers["Authorization"] = "Bearer " + token
    data = None
    if payload is not None:
        data = json.dumps(payload).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=15) as result:
            status = result.status
            body = result.read()
    except urllib.error.HTTPError as error:
        status = error.code
        body = b""
    if status not in expected:
        # Never print tokens, email addresses, or response bodies.
        raise RuntimeError(f"Unexpected HTTP status {status}, expected {expected}")
    return json.loads(body) if body else None

def rpc(name, payload, token=None, expected=(200,)):
    return request(api + "/rest/v1/rpc/" + name, payload, token, expected)

def otp_session():
    address = f"maker-ci-{uuid.uuid4().hex}@example.test"
    request(api + "/auth/v1/otp", {"email": address, "create_user": True})
    for _ in range(30):
        result = request(mail + "/api/v1/messages", api_request=False)
        for msg in result.get("messages", []):
            if not any(recipient.get("Address", "").lower() == address for recipient in msg.get("To", [])):
                continue
            detail = request(mail + "/api/v1/message/" + urllib.parse.quote(msg["ID"], safe=""), api_request=False)
            match = re.search(r"MAKER-STARS-OTP:\s*(\d{6,10})", detail.get("Text", "") + " " + detail.get("HTML", ""))
            if not match:
                continue
            session = request(api + "/auth/v1/verify", {"email": address, "token": match.group(1), "type": "email"})
            return session["access_token"]
        time.sleep(1)
    raise RuntimeError("Local OTP did not arrive in Mailpit")

def check(condition, name):
    if not condition:
        raise RuntimeError("FAILED: " + name)
    print("PASS:", name)

a, b = otp_session(), otp_session()
check(a != b, "two distinct authenticated sessions via OTP")
check(rpc("maker_stars_save_profile", {"p_display_name": "CI A"}, a) == "CI A", "profile A")
check(rpc("maker_stars_save_profile", {"p_display_name": "CI B"}, b) == "CI B", "profile B")
check(rpc("maker_stars_get_profile", {}, a) == "CI A", "profile isolation")
check(rpc("maker_stars_get_profile", {}, b) == "CI B", "profile isolation B")
check(rpc("maker_stars_solidarity_set_preferences", {"p_categories": ["chant"]}, a) == ["chant"], "explicit activity preference")
check(rpc("maker_stars_solidarity_get_preferences", {}, b) == [], "preference isolation")
check(rpc("maker_stars_solidarity_set_reminder_choice", {"p_channel": "email", "p_enabled": True}, a) is True, "separate email consent")
check(rpc("maker_stars_solidarity_reminder_choices", {}, b) == [], "consent isolation")
check(rpc("maker_stars_solidarity_set_reminder_choice", {"p_channel": "email", "p_enabled": False}, a) is False, "withdraw consent")
check(rpc("maker_stars_solidarity_reminder_choices", {}, a) == [], "withdrawal effective")
check(rpc("maker_stars_solidarity_set_preferences", {"p_categories": []}, a) == [], "withdraw preferences")
check(rpc("maker_stars_solidarity_is_reviewer", {}, a) is False, "member cannot supervise")
rpc("maker_stars_solidarity_review_dashboard", {}, a, (401, 403))
rpc("maker_stars_solidarity_workshops", {}, None, (401, 403, 404))
check(True, "protected review and anonymous workshop access denied")
check(isinstance(rpc("maker_stars_search_catalog", {}, a), list), "authenticated catalogue RPC")
check(isinstance(rpc("maker_stars_list_favorites", {}, a), list), "authenticated library RPC")
check(isinstance(rpc("maker_stars_solidarity_workshops", {}, a), list), "authenticated workshop RPC")
print("Local integration checks complete.")
