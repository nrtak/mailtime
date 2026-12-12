"""Use the existing app signing certificate for the Stopwatch Plus Live extension."""
import base64
import hashlib
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import uuid
from app_record import api, BUNDLE

EXTENSION = BUNDLE + ".live"
NAME = "Stopwatch Plus Live"


def ensure(key, output):
    fingerprint = os.environ["SIGNING_CERTIFICATE"].upper()
    certs = api(key, "certificates", {"limit": 200})
    cert = next((row for row in certs if hashlib.sha1(base64.b64decode(
        row["attributes"].get("certificateContent") or "")).hexdigest().upper() == fingerprint), None)
    if not cert:
        sys.exit("The app signing certificate was not found in App Store Connect.")
    ids = api(key, "bundleIds", {"filter[identifier]": EXTENSION})
    if not ids:
        ids = [api(key, "bundleIds", post={"data": {"type": "bundleIds", "attributes": {
            "name": NAME, "identifier": EXTENSION, "platform": "IOS"}}})]
    if len(ids) != 1 or ids[0]["attributes"]["identifier"] != EXTENSION:
        sys.exit("Extension identifier could not be verified.")
    bundle = ids[0]
    profile_name = NAME + " " + fingerprint[:10]
    candidates = api(key, "profiles", {"filter[name]": profile_name,
                                      "filter[profileState]": "ACTIVE", "filter[profileType]": "IOS_APP_STORE"})
    if not candidates:
        # Accept an existing manually issued distribution profile for this extension.
        assigned = api(key, "bundleIds/" + bundle["id"] + "/profiles", {"limit": 100})
        for row in assigned:
            attr = row["attributes"]
            if attr["profileType"] != "IOS_APP_STORE" or attr["profileState"] != "ACTIVE":
                continue
            cert_rows = api(key, "profiles/" + row["id"] + "/certificates")
            if any(c["id"] == cert["id"] for c in cert_rows):
                candidates.append(row)
                break
    if not candidates:
        profile = api(key, "profiles", post={"data": {
            "type": "profiles", "attributes": {"name": profile_name, "profileType": "IOS_APP_STORE"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}},
                              "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}
        }})
    else:
        profile = candidates[0]
    if not profile["attributes"].get("profileContent"):
        profile = api(key, "profiles/" + profile["id"])
    Path(output).write_bytes(base64.b64decode(profile["attributes"]["profileContent"]))
    descriptor = plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", output]))
    if (os.environ["TEAM_ID"] not in descriptor["TeamIdentifier"]
            or not any(descriptor["Entitlements"].get("application-identifier") == p + "." + EXTENSION
                       for p in descriptor["ApplicationIdentifierPrefix"])
            or descriptor["Entitlements"].get("get-task-allow") or "ProvisionedDevices" in descriptor
            or descriptor.get("ProvisionsAllDevices")
            or not any(hashlib.sha1(c).hexdigest().upper() == fingerprint for c in descriptor["DeveloperCertificates"])):
        sys.exit("Live extension profile validation failed.")
    print(str(uuid.UUID(descriptor["UUID"])).upper())
    print(descriptor["Name"])


if __name__ == "__main__":
    ensure(*sys.argv[1:])
