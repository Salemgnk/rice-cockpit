#!/usr/bin/env python3
"""Relevés système pour la barre : une ligne JSON toutes les deux secondes.

Processeur (total et par cœur), température, mémoire, disque, débit réseau et les
processus les plus gourmands. Tout est lu dans /proc et /sys, sans dépendance.
"""
import glob
import json
import os
import sys
import time

INTERVAL = 2.0
TICKS = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")


def cpu_times():
    out = {}
    with open("/proc/stat") as f:
        for line in f:
            if not line.startswith("cpu"):
                break
            p = line.split()
            v = list(map(int, p[1:9]))
            out[p[0]] = (sum(v), v[3] + v[4])  # total, inactif (idle + iowait)
    return out


def temp_path():
    for d in sorted(glob.glob("/sys/class/hwmon/hwmon*")):
        try:
            if open(d + "/name").read().strip() in ("coretemp", "k10temp", "zenpower"):
                return d + "/temp1_input"
        except OSError:
            pass
    for z in sorted(glob.glob("/sys/class/thermal/thermal_zone*")):
        try:
            if open(z + "/type").read().strip() in ("x86_pkg_temp", "TCPU"):
                return z + "/temp"
        except OSError:
            pass
    return None


def meminfo():
    m = {}
    with open("/proc/meminfo") as f:
        for line in f:
            k, v = line.split(":", 1)
            m[k] = int(v.split()[0]) * 1024
    return m


def net_bytes():
    rx = tx = 0
    with open("/proc/net/dev") as f:
        for line in list(f)[2:]:
            name, data = line.split(":", 1)
            if name.strip() == "lo":
                continue
            p = data.split()
            rx += int(p[0])
            tx += int(p[8])
    return rx, tx


def proc_times():
    out = {}
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        try:
            with open(f"/proc/{d}/stat") as f:
                s = f.read()
        except OSError:
            continue
        end = s.rfind(")")
        name = s[s.find("(") + 1:end]
        p = s[end + 2:].split()
        out[d] = (name, int(p[11]) + int(p[12]), int(p[21]) * PAGE)
    return out


def main():
    tpath = temp_path()
    cpu0, net0, proc0, t0 = cpu_times(), net_bytes(), proc_times(), time.monotonic()
    while True:
        time.sleep(INTERVAL)
        cpu1, net1, proc1, t1 = cpu_times(), net_bytes(), proc_times(), time.monotonic()
        dt = t1 - t0

        def usage(k):
            dtot = cpu1[k][0] - cpu0[k][0]
            return round(100 * (1 - (cpu1[k][1] - cpu0[k][1]) / dtot), 1) if dtot > 0 else 0.0

        cores = [usage(k) for k in sorted((k for k in cpu1 if k != "cpu" and k in cpu0), key=lambda x: int(x[3:]))]
        mem = meminfo()
        st = os.statvfs("/")
        temp = None
        if tpath:
            try:
                temp = round(int(open(tpath).read()) / 1000)
            except (OSError, ValueError):
                temp = None
        top = []
        for pid, (name, ticks, rss) in proc1.items():
            if pid in proc0:
                c = (ticks - proc0[pid][1]) / TICKS / dt * 100
                if c > 0.5:
                    top.append((c, name, rss))
        top.sort(reverse=True)
        with open("/proc/loadavg") as f:
            load = f.read().split()[0]
        with open("/proc/uptime") as f:
            up = int(float(f.read().split()[0]))
        print(json.dumps({
            "cpu": usage("cpu"),
            "cores": cores,
            "temp": temp,
            "load": float(load),
            "uptime": up,
            "memUsed": mem["MemTotal"] - mem["MemAvailable"],
            "memTotal": mem["MemTotal"],
            "swapUsed": mem["SwapTotal"] - mem["SwapFree"],
            "swapTotal": mem["SwapTotal"],
            "diskUsed": (st.f_blocks - st.f_bfree) * st.f_frsize,
            "diskTotal": st.f_blocks * st.f_frsize,
            "rx": max(0, (net1[0] - net0[0]) / dt),
            "tx": max(0, (net1[1] - net0[1]) / dt),
            "top": [{"name": n, "cpu": round(c, 1), "mem": r} for c, n, r in top[:5]],
        }), flush=True)
        cpu0, net0, proc0, t0 = cpu1, net1, proc1, t1


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
