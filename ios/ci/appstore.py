"""App Store Connect steps for the TestFlight workflow.

The repository is public and so are its logs: never print keys, names of other apps, or team details.
"""
import base64, json, os, re, sys, time, urllib.error, urllib.parse, urllib.request
from pathlib import Path

import jwt

API = "https://api.appstoreconnect.apple.com/v1/"


def fail(message):
    print(f"::error::{message}")
    with open(os.environ.get("GITHUB_STEP_SUMMARY", os.devnull), "a") as out:
        out.write(f"❌ {message}\n")
    sys.exit(1)


def private_key():
    raw = os.environ.get("ASC_KEY", "").strip().replace("\\n", "\n")
    if raw and "PRIVATE KEY" not in raw:
        try:
            decoded = base64.b64decode("".join(raw.split())).decode()
            raw = decoded if "PRIVATE KEY" in decoded else raw
        except ValueError:
            pass
    body = re.sub(r"-----[^-]+-----|\s", "", raw)
    lines = "\n".join(body[i : i + 64] for i in range(0, len(body), 64))
    return f"-----BEGIN PRIVATE KEY-----\n{lines}\n-----END PRIVATE KEY-----\n"


def call(path, body=None):
    now = int(time.time())
    token = jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"].strip(), "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
        private_key(), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"].strip()},
    )
    request = urllib.request.Request(
        API + path, data=json.dumps(body).encode() if body else None,
        headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def check():
    wanted = {
        "ASC_KEY_ID": "App Store Connect key ID", "ASC_ISSUER_ID": "App Store Connect issuer ID",
        "ASC_KEY": "App Store Connect private key (.p8)", "TEAM_ID": "Apple team ID",
    }
    missing = [f"{name} ({what})" for name, what in wanted.items() if not os.environ.get(name, "").strip()]
    for name in wanted:
        print(f"{name}: {'found' if os.environ.get(name, '').strip() else 'MISSING'}")
    if missing:
        fail("Missing GitHub secrets: " + ", ".join(missing))
    try:
        apps = call("apps?limit=200&fields[apps]=name,bundleId")["data"]
    except urllib.error.HTTPError as error:
        fail(f"Apple refused the App Store Connect key (HTTP {error.code}). Check the key ID, issuer ID and .p8 file.")
    except ValueError:
        fail("The .p8 private key secret isn't a valid key. Paste the whole file, including the BEGIN and END lines.")

    bundle = os.environ.get("BUNDLE_ID", "").strip()
    if bundle:
        match = [a for a in apps if a["attributes"]["bundleId"] == bundle]
    else:
        match = [a for a in apps if "budive" in (a["attributes"]["name"] + a["attributes"]["bundleId"]).lower()]
        bundle = match[0]["attributes"]["bundleId"] if match else "com.hxppy.budive"
    if not match:
        fail(f"The Apple key works, but App Store Connect has no BUDIVE app yet. Create it with bundle ID {bundle}.")
    if len(match) > 1:
        fail("More than one BUDIVE app exists in App Store Connect. Save the right bundle ID as the secret BUNDLE_ID.")
    print(f"App record found for {bundle}")
    with open(os.environ["GITHUB_OUTPUT"], "a") as out:
        out.write(f"bundle={bundle}\napp={match[0]['id']}\n")


def key_file(path):
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.touch(mode=0o600)
    target.write_text(private_key())


def wait(app, build):
    """Waits until Apple finishes processing the upload."""
    query = urllib.parse.urlencode({"filter[app]": app, "filter[version]": build, "fields[builds]": "processingState"})
    for _ in range(60):
        try:
            found = call(f"builds?{query}")["data"]
        except urllib.error.URLError:
            found = []
        state = found[0]["attributes"]["processingState"] if found else "not visible yet"
        print(f"Build {build}: {state}", flush=True)
        if state == "VALID":
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as out:
                out.write(f"✅ Build {build} is ready in TestFlight.\n")
            return
        if state in ("FAILED", "INVALID"):
            fail(f"Apple rejected build {build}. Check the email from App Store Connect.")
        time.sleep(30)
    print("::warning::Uploaded, but Apple is still processing it. It should appear in TestFlight later.")


if __name__ == "__main__":
    {"check": check, "key-file": key_file, "wait": wait}[sys.argv[1]](*sys.argv[2:])
