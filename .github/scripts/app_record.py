"""Check processing for the uploaded TestFlight build on the existing app."""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE = "com.zenmail.emailclient"


def encode(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=")


def token(key):
    now = int(time.time())
    head = {"alg": "ES256", "kid": os.environ["KEY_ID"], "typ": "JWT"}
    body = {"iss": os.environ["ISSUER_ID"], "iat": now - 15, "exp": now + 300,
            "aud": "appstoreconnect-v1"}
    data = b".".join(encode(json.dumps(x).encode()) for x in (head, body))
    sig = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key], input=data,
                         stdout=subprocess.PIPE, check=True).stdout
    # OpenSSL emits two DER integers. ES256 uses fixed-width unsigned r and s.
    if sig[0] != 48 or sig[1] != len(sig) - 2:
        raise ValueError("Expected a P-256 signature")
    offset, parts = 2, []
    for _ in range(2):
        if sig[offset] != 2:
            raise ValueError("Malformed signature")
        n = sig[offset + 1]
        parts.append(int.from_bytes(sig[offset + 2:offset + 2 + n], "big").to_bytes(32, "big"))
        offset += 2 + n
    return (data + b"." + encode(b"".join(parts))).decode("ascii")


def api(key, path, query=None, patch=None, post=None):
    url = "https://api.appstoreconnect.apple.com/v1/" + path
    if query:
        url += "?" + urllib.parse.urlencode(query)
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token(key),
                                              "Content-Type": "application/json"},
                                 method="PATCH" if patch else "POST" if post else "GET",
                                 data=json.dumps(patch or post).encode() if patch or post else None)
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            return json.load(response)["data"]
    except urllib.error.HTTPError as error:
        try:
            code = json.load(error)["errors"][0]["code"]
        except (KeyError, ValueError, IndexError):
            code = "UNKNOWN"
        raise RuntimeError(f"App Store Connect {error.code}: {code}") from None


def main(key, build):
    apps = api(key, "apps", {"filter[bundleId]": BUNDLE})
    if len(apps) != 1 or apps[0]["attributes"]["bundleId"] != BUNDLE:
        raise RuntimeError("Cannot verify the existing app record.")
    app = apps[0]
    for attempt in range(41):
        rows = api(key, "builds", {"filter[app]": app["id"], "filter[version]": build,
                                  "filter[preReleaseVersion.version]": "0.3.0"})
        state = rows[0]["attributes"]["processingState"] if len(rows) == 1 else "PENDING"
        if attempt % 4 == 0 or state not in ("PENDING", "PROCESSING"):
            print("Tallyfox 0.3.0 build", build, "processing state:", state, flush=True)
        if state == "VALID":
            return
        if state in ("FAILED", "INVALID"):
            sys.exit("Apple reported a processing error.")
        if attempt < 40:
            time.sleep(15)
    sys.exit("Upload sent. Apple processing not yet confirmed.")


if __name__ == "__main__":
    main(*sys.argv[1:])
