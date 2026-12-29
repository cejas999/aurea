#!/usr/bin/env python3
import json
import time
import urllib.request

LMS_URL = "http://127.0.0.1:9000/jsonrpc.js"


def rpc(player, cmd):
    payload = json.dumps({"id": 1, "method": "slim.request", "params": [player, cmd]}).encode("utf-8")
    req = urllib.request.Request(LMS_URL, data=payload, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=3) as resp:
        return json.loads(resp.read().decode("utf-8", errors="ignore")).get("result") or {}


def main():
    # Wait up to 5 minutes (150 x 2s) so even slow Celeron/USB first boots always lock Bit-Perfect
    for _ in range(150):
        try:
            res = rpc("-", ["players", 0, 10])
            players = res.get("players_loop") or []
            local = None
            for p in players:
                ip = str(p.get("ip") or "")
                if ip.startswith("127.0.0.1") or p.get("name") == "AUREA":
                    local = p
                    break
            if local:
                pid = local["playerid"]
                rpc("-", ["pref", "libraryname", "AUREA"])
                if local.get("name") != "AUREA":
                    rpc(pid, ["name", "AUREA"])
                rpc(pid, ["playerpref", "digitalVolumeControl", 0])
                rpc(pid, ["playerpref", "replayGainMode", 0])
                rpc(pid, ["playerpref", "transitionType", 0])
                rpc(pid, ["mixer", "volume", 100])
                print(f"AUREA Bit-Perfect Guard applied to local player {pid}")
                return
        except Exception:
            pass
        time.sleep(2)
    print("AUREA Bit-Perfect Guard: local player not seen within 300s timeout")


if __name__ == "__main__":
    main()
