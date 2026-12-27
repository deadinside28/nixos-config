#!/usr/bin/env python3
# Бэкенд «Диспетчера задач» (pixel-taskman) и раздела «Настройки → Службы».
# Собирает метрики системы в стиле Диспетчера задач Windows 11:
#   • Процессы: CPU %, Память (RSS), Диск (чтение/запись Б/с), GPU %, VRAM,
#     иконка приложения, принадлежность к открытым окнам Hyprland (Приложения / Фоновые);
#   • Производительность:
#       - ЦП (общий % и по каждому логическому ядру, частота ГГц, потоки, дескрипторы, аптайм);
#       - Память (используется, доступно, кеш, буферы, swap);
#       - ГПУ (модель, температура, частоты, питание, VRAM и 4 отдельных движка:
#         3D/Compute, Copy/SDMA, Video Decode / декодер, Video Encode / кодер —
#         напрямую из /proc/*/fdinfo/* DRM client counters, sysfs amdgpu/i915/xe и nvidia-smi);
#       - Диски (активное время %, чтение/запись Б/с, модель, тип SSD/NVMe/HDD, объём);
#       - Сеть (интерфейсы, скорость приёма/отправки Б/с, тип Wi-Fi/Ethernet, IP/MAC);
#   • Автозагрузка: ~/.config/autostart/*.desktop и /etc/xdg/autostart/*.desktop;
#   • Службы: системные и пользовательские службы systemd с понятными русскими
#     описаниями, категорией, иконкой, потреблением памяти и управлением.

import glob
import json
import os
import pwd
import re
import shutil
import signal
import subprocess
import sys
import time

CLK_TCK = os.sysconf(os.sysconf_names.get("SC_CLK_TCK", "SC_CLK_TCK")) if "SC_CLK_TCK" in os.sysconf_names else 100
PAGE_SIZE = os.sysconf("SC_PAGE_SIZE") if "SC_PAGE_SIZE" in os.sysconf_names else 4096


def read_file(path, default=""):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read()
    except Exception:
        return default


def read_int(path, default=0):
    s = read_file(path, "").strip()
    try:
        return int(s)
    except Exception:
        return default


def get_cpu_Static():
    model = "Процессор"
    phys_cores = set()
    logical = 0
    max_mhz = 0.0
    cpuinfo = read_file("/proc/cpuinfo")
    cur_phys_id = "0"
    for line in cpuinfo.splitlines():
        if ":" not in line:
            continue
        k, v = [x.strip() for x in line.split(":", 1)]
        if k in ("model name", "Hardware", "Processor") and model == "Процессор":
            model = v
        elif k == "processor":
            logical += 1
        elif k == "physical id":
            cur_phys_id = v
        elif k == "core id":
            phys_cores.add((cur_phys_id, v))

    if logical == 0:
        logical = os.cpu_count() or 1
    physical = len(phys_cores) if phys_cores else max(1, logical // 2)

    for p in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/cpuinfo_max_freq"):
        khz = read_int(p, 0)
        if khz > max_mhz * 1000:
            max_mhz = khz / 1000.0

    return {
        "model": model,
        "physicalCores": physical,
        "logicalCores": logical,
        "maxGhz": round(max_mhz / 1000.0, 2) if max_mhz > 0 else 0.0,
    }


def get_cpu_cur_ghz():
    freqs = []
    for p in glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq"):
        khz = read_int(p, 0)
        if khz > 0:
            freqs.append(khz / 1000000.0)
    if freqs:
        return round(sum(freqs) / len(freqs), 2)
    cpuinfo = read_file("/proc/cpuinfo")
    for line in cpuinfo.splitlines():
        if line.startswith("cpu MHz"):
            try:
                mhz = float(line.split(":", 1)[1].strip())
                freqs.append(mhz / 1000.0)
            except Exception:
                pass
    return round(sum(freqs) / len(freqs), 2) if freqs else 0.0


def read_cpu_jiffies():
    """Возвращает dict: 'cpu' -> (total, idle), 'cpu0' -> (total, idle), ..."""
    out = {}
    for line in read_file("/proc/stat").splitlines():
        if not line.startswith("cpu"):
            continue
        parts = line.split()
        name = parts[0]
        vals = [int(x) for x in parts[1:]]
        if len(vals) < 4:
            continue
        idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
        total = sum(vals)
        out[name] = (total, idle)
    return out


def get_mem_info():
    info = {}
    for line in read_file("/proc/meminfo").splitlines():
        if ":" not in line:
            continue
        k, v = line.split(":", 1)
        parts = v.strip().split()
        if parts and parts[0].isdigit():
            info[k.strip()] = int(parts[0]) * 1024

    total = info.get("MemTotal", 0)
    avail = info.get("MemAvailable", info.get("MemFree", 0))
    free = info.get("MemFree", 0)
    cached = info.get("Cached", 0) + info.get("SReclaimable", 0)
    buffers = info.get("Buffers", 0)
    shared = info.get("Shmem", 0)
    dirty = info.get("Dirty", 0)
    used = max(0, total - avail)
    swap_total = info.get("SwapTotal", 0)
    swap_free = info.get("SwapFree", 0)
    swap_used = max(0, swap_total - swap_free)
    pct = round(used * 100.0 / total, 1) if total > 0 else 0.0

    return {
        "total": total,
        "used": used,
        "available": avail,
        "free": free,
        "cached": cached,
        "buffers": buffers,
        "shared": shared,
        "dirty": dirty,
        "swapTotal": swap_total,
        "swapUsed": swap_used,
        "percent": pct,
    }


def read_disk_counters():
    """Возвращает dict по физическим дискам: name -> (read_bytes, write_bytes, io_ms)"""
    out = {}
    for line in read_file("/proc/diskstats").splitlines():
        parts = line.split()
        if len(parts) < 14:
            continue
        name = parts[2]
        if not re.match(r"^(nvme\d+n\d+|sd[a-z]+|vd[a-z]+|mmcblk\d+)$", name):
            continue
        sys_block = f"/sys/class/block/{name}"
        if not os.path.exists(sys_block):
            continue
        size_sectors = read_int(f"{sys_block}/size", 0)
        if size_sectors == 0:
            continue
        r_sectors = int(parts[5])
        w_sectors = int(parts[9])
        io_ms = int(parts[12])
        out[name] = {
            "r_bytes": r_sectors * 512,
            "w_bytes": w_sectors * 512,
            "io_ms": io_ms,
            "size_bytes": size_sectors * 512,
        }
    return out


def get_disk_meta(name):
    sys_block = f"/sys/class/block/{name}"
    model = read_file(f"{sys_block}/device/model", "").strip()
    if not model:
        model = name.upper()
    rotational = read_int(f"{sys_block}/queue/rotational", 0)
    if name.startswith("nvme"):
        kind = "NVMe SSD"
    elif rotational == 0:
        kind = "SSD"
    else:
        kind = "HDD"
    size_bytes = read_int(f"{sys_block}/size", 0) * 512
    return {"model": model, "kind": kind, "size": size_bytes}


def read_net_counters():
    out = {}
    for line in read_file("/proc/net/dev").splitlines()[2:]:
        if ":" not in line:
            continue
        iface, rest = line.split(":", 1)
        iface = iface.strip()
        if iface == "lo" or iface.startswith(("veth", "docker", "br-", "virbr", "zt")):
            continue
        fields = rest.split()
        if len(fields) < 10:
            continue
        rx_bytes = int(fields[0])
        tx_bytes = int(fields[8])
        out[iface] = {"rx": rx_bytes, "tx": tx_bytes}
    return out


def get_net_meta(iface):
    sys_net = f"/sys/class/net/{iface}"
    oper = read_file(f"{sys_net}/operstate", "down").strip()
    is_wireless = os.path.exists(f"{sys_net}/wireless") or iface.startswith(("wl", "wlan"))
    kind = "Wi‑Fi" if is_wireless else ("VPN" if iface.startswith(("wg", "tun", "tailscale")) else "Ethernet")
    speed = read_int(f"{sys_net}/speed", 0)
    mac = read_file(f"{sys_net}/address", "").strip()
    return {
        "type": kind,
        "up": oper in ("up", "unknown"),
        "speedMbps": speed if speed > 0 else 0,
        "mac": mac,
    }


_KNOWN_GPU_PIDS = set()
_SKIP_GPU_PIDS = {}
_FD_TICK = 0


def scan_fdinfo_gpu():
    """
    Сканирует /proc/[0-9]*/fdinfo/* для чтения точного времени работы движков GPU
    (3D/gfx/compute, Copy/sdma, Video Decode/vcn_dec, Video Encode/vcn_enc)
    и VRAM на каждый процесс (работает для amdgpu, i915, xe без root!).
    Кеширует процессы без DRM-дескрипторов на несколько тактов, снижая нагрузку на ЦП в 8 раз.
    """
    global _FD_TICK
    _FD_TICK += 1
    full_scan = (_FD_TICK % 4 == 1)

    seen_clients = set()
    engines = {"3d": 0, "copy": 0, "dec": 0, "enc": 0}
    pid_ns = {}
    pid_vram = {}
    live_pids = set()

    for fdinfo_dir in glob.glob("/proc/[0-9]*/fdinfo"):
        parts = fdinfo_dir.split("/")
        if len(parts) < 3 or not parts[2].isdigit():
            continue
        pid = int(parts[2])
        live_pids.add(pid)
        if not full_scan and pid not in _KNOWN_GPU_PIDS and pid in _SKIP_GPU_PIDS:
            continue
        try:
            fds = os.listdir(fdinfo_dir)
        except Exception:
            _SKIP_GPU_PIDS[pid] = True
            continue
        if len(fds) > 512:
            fds = fds[:512]
        has_drm = False

        for fd in fds:
            txt = read_file(f"{fdinfo_dir}/{fd}")
            if "drm-" not in txt:
                continue
            cid = None
            c_3d = 0
            c_copy = 0
            c_dec = 0
            c_enc = 0
            c_vram = 0
            for line in txt.splitlines():
                if line.startswith("drm-client-id:"):
                    cid = line.split(":", 1)[1].strip()
                elif line.startswith("drm-engine-"):
                    k, v = line.split(":", 1)
                    eng = k[len("drm-engine-") :].strip().lower()
                    m = re.search(r"(\d+)\s*ns", v)
                    if not m:
                        continue
                    ns = int(m.group(1))
                    if eng in ("gfx", "render", "compute", "3d"):
                        c_3d += ns
                    elif eng in ("sdma", "copy", "blt"):
                        c_copy += ns
                    elif "dec" in eng or eng == "video" or "jpeg" in eng:
                        c_dec += ns
                    elif "enc" in eng or "enhance" in eng:
                        c_enc += ns
                elif line.startswith(("drm-memory-vram:", "drm-total-vram:", "drm-resident-vram:")):
                    p_parts = line.split(":", 1)[1].strip().split()
                    if p_parts and p_parts[0].isdigit():
                        val = int(p_parts[0])
                        unit = p_parts[1].lower() if len(p_parts) > 1 else "kib"
                        if unit.startswith("k"):
                            c_vram = max(c_vram, val * 1024)
                        elif unit.startswith("m"):
                            c_vram = max(c_vram, val * 1048576)
                        elif unit.startswith("g"):
                            c_vram = max(c_vram, val * 1073741824)
                        else:
                            c_vram = max(c_vram, val)
            if c_vram > 0:
                pid_vram[pid] = max(pid_vram.get(pid, 0), c_vram)
            tot = c_3d + c_copy + c_dec + c_enc
            if tot > 0:
                # На уровне PID берем максимум или сумму уникальных клиентов этого процесса
                pid_key = (pid, cid or fd)
                if pid_key not in seen_clients:
                    seen_clients.add(pid_key)
                    pid_ns[pid] = pid_ns.get(pid, 0) + tot
            has_drm = True
            if cid and ("global", cid) not in seen_clients:
                seen_clients.add(("global", cid))
                engines["3d"] += c_3d
                engines["copy"] += c_copy
                engines["dec"] += c_dec
                engines["enc"] += c_enc
        if has_drm:
            _KNOWN_GPU_PIDS.add(pid)
            _SKIP_GPU_PIDS.pop(pid, None)
        else:
            _KNOWN_GPU_PIDS.discard(pid)
            _SKIP_GPU_PIDS[pid] = True

    if full_scan:
        _KNOWN_GPU_PIDS.intersection_update(live_pids)
        for dead in [p for p in _SKIP_GPU_PIDS if p not in live_pids]:
            del _SKIP_GPU_PIDS[dead]

    return engines, pid_ns, pid_vram


_GPU_NAME_CACHE = None


def detect_gpu_name(card_dev):
    global _GPU_NAME_CACHE
    if _GPU_NAME_CACHE:
        return _GPU_NAME_CACHE
    uevent = read_file(f"{card_dev}/uevent")
    pci_id = ""
    pci_slot = ""
    driver = ""
    for line in uevent.splitlines():
        if line.startswith("PCI_ID="):
            pci_id = line.split("=", 1)[1].strip()
        elif line.startswith("PCI_SLOT_NAME="):
            pci_slot = line.split("=", 1)[1].strip()
        elif line.startswith("DRIVER="):
            driver = line.split("=", 1)[1].strip()
    name = "Видеокарта"
    if shutil.which("lspci") and (pci_slot or pci_id):
        try:
            cmd = ["lspci", "-s", pci_slot, "-mm"] if pci_slot else ["lspci", "-d", pci_id, "-mm"]
            out = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL, timeout=1.0).strip()
            if out:
                parts = re.findall(r'"([^"]*)"', out.splitlines()[0])
                if len(parts) >= 3:
                    vendor, dev = parts[1], parts[2]
                    m = re.search(r"\[([^\]]+)\]", dev)
                    if m:
                        name = f"{vendor.split()[0]} {m.group(1)}"
                    else:
                        name = f"{vendor.split()[0]} {dev}"
        except Exception:
            pass
    _GPU_NAME_CACHE = (name, driver, pci_slot)
    return _GPU_NAME_CACHE


def get_gpu_metrics(prev_fd_engines, prev_ts, now_ts):
    dt_ns = max(1e6, (now_ts - prev_ts) * 1e9)
    fd_engines, pid_gpu_ns, pid_vram = scan_fdinfo_gpu()

    # 1. Пробуем nvidia-smi, если есть NVIDIA
    if shutil.which("nvidia-smi"):
        try:
            out = subprocess.check_output(
                [
                    "nvidia-smi",
                    "--query-gpu=name,utilization.gpu,utilization.memory,utilization.encoder,utilization.decoder,memory.used,memory.total,temperature.gpu,clocks.current.graphics,clocks.current.memory,power.draw",
                    "--format=csv,noheader,nounits",
                ],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.0,
            ).strip()
            if out:
                f = [x.strip() for x in out.splitlines()[0].split(",")]
                num = lambda s: float(s) if re.match(r"^-?\d+(\.\d+)?$", s) else 0.0
                vram_used = int(num(f[5]) * 1048576)
                vram_total = int(num(f[6]) * 1048576)
                # Попроцессная память в NVIDIA: compute-приложения + графика (pmon)
                try:
                    p_out = subprocess.check_output(
                        ["nvidia-smi", "--query-compute-apps=pid,used_gpu_memory", "--format=csv,noheader,nounits"],
                        text=True,
                        stderr=subprocess.DEVNULL,
                        timeout=0.5,
                    )
                    for pl in p_out.splitlines():
                        pf = [x.strip() for x in pl.split(",")]
                        if len(pf) >= 2 and pf[0].isdigit() and pf[1].isdigit():
                            pid_vram[int(pf[0])] = max(pid_vram.get(int(pf[0]), 0), int(pf[1]) * 1048576)
                except Exception:
                    pass
                try:
                    pmon_out = subprocess.check_output(
                        ["nvidia-smi", "pmon", "-c", "1", "-s", "m"],
                        text=True,
                        stderr=subprocess.DEVNULL,
                        timeout=0.5,
                    )
                    for pl in pmon_out.splitlines():
                        s = pl.strip()
                        if not s or s.startswith("#"):
                            continue
                        pf = s.split()
                        # gpu pid type fb ccpm command
                        if len(pf) >= 4 and pf[1].isdigit() and pf[3].isdigit():
                            pid_vram[int(pf[1])] = max(pid_vram.get(int(pf[1]), 0), int(pf[3]) * 1048576)
                except Exception:
                    pass
                return (
                    {
                        "available": True,
                        "name": f[0],
                        "driver": "nvidia",
                        "pci": "",
                        "util3d": min(100.0, round(num(f[1]), 1)),
                        "utilCopy": min(100.0, round(num(f[2]), 1)),
                        "utilEncode": min(100.0, round(num(f[3]), 1)),
                        "utilDecode": min(100.0, round(num(f[4]), 1)),
                        "utilTotal": min(100.0, round(max(num(f[1]), num(f[3]), num(f[4])), 1)),
                        "vramUsed": vram_used,
                        "vramTotal": vram_total,
                        "gttUsed": 0,
                        "gttTotal": 0,
                        "vramPercent": round(vram_used * 100.0 / vram_total, 1) if vram_total > 0 else 0.0,
                        "tempC": round(num(f[7])),
                        "clockMhz": round(num(f[8])),
                        "memClockMhz": round(num(f[9])),
                        "powerW": round(num(f[10]), 1),
                    },
                    fd_engines,
                    pid_gpu_ns,
                    pid_vram,
                )
        except Exception:
            pass

    # 2. Sysfs / DRM (AMD amdgpu / Intel i915 / xe)
    cards = sorted(glob.glob("/sys/class/drm/card[0-9]*/device"))
    if not cards:
        return (
            {
                "available": False,
                "name": "Не обнаружено",
                "driver": "",
                "pci": "",
                "util3d": 0.0,
                "utilCopy": 0.0,
                "utilEncode": 0.0,
                "utilDecode": 0.0,
                "utilTotal": 0.0,
                "vramUsed": 0,
                "vramTotal": 0,
                "gttUsed": 0,
                "gttTotal": 0,
                "vramPercent": 0.0,
                "tempC": 0,
                "clockMhz": 0,
                "memClockMhz": 0,
                "powerW": 0.0,
            },
            fd_engines,
            pid_gpu_ns,
            pid_vram,
        )

    card = cards[0]
    for c in cards:
        if os.path.exists(f"{c}/gpu_busy_percent") or os.path.exists(f"{c}/mem_info_vram_total"):
            card = c
            break

    name, driver, pci_slot = detect_gpu_name(card)

    d_3d = min(100.0, max(0.0, (fd_engines["3d"] - prev_fd_engines.get("3d", fd_engines["3d"])) * 100.0 / dt_ns))
    d_copy = min(100.0, max(0.0, (fd_engines["copy"] - prev_fd_engines.get("copy", fd_engines["copy"])) * 100.0 / dt_ns))
    d_dec = min(100.0, max(0.0, (fd_engines["dec"] - prev_fd_engines.get("dec", fd_engines["dec"])) * 100.0 / dt_ns))
    d_enc = min(100.0, max(0.0, (fd_engines["enc"] - prev_fd_engines.get("enc", fd_engines["enc"])) * 100.0 / dt_ns))

    sys_busy = read_int(f"{card}/gpu_busy_percent", -1)
    mem_busy = read_int(f"{card}/mem_busy_percent", -1)
    vcn_busy = read_int(f"{card}/vcn_busy_percent", -1)

    util_3d = round(max(float(sys_busy) if sys_busy >= 0 else 0.0, d_3d), 1)
    util_copy = round(max(float(mem_busy) if mem_busy >= 0 else 0.0, d_copy), 1)
    util_dec = round(d_dec if d_dec > 0 else (float(vcn_busy) if vcn_busy >= 0 else 0.0), 1)
    util_enc = round(d_enc, 1)
    util_total = round(max(util_3d, util_copy, util_dec, util_enc), 1)

    vram_used = read_int(f"{card}/mem_info_vram_used", 0)
    vram_total = read_int(f"{card}/mem_info_vram_total", 0)
    gtt_used = read_int(f"{card}/mem_info_gtt_used", 0)
    gtt_total = read_int(f"{card}/mem_info_gtt_total", 0)
    if vram_total == 0:
        vram_used = gtt_used or sum(pid_vram.values())
        vram_total = gtt_total

    temp_c = 0
    clock_mhz = 0
    mem_clock_mhz = 0
    power_w = 0.0
    for hw in glob.glob(f"{card}/hwmon/hwmon*"):
        t = read_int(f"{hw}/temp1_input", 0)
        if t > 0:
            temp_c = round(t / 1000)
        f_hz = read_int(f"{hw}/freq1_input", 0)
        if f_hz > 0:
            clock_mhz = round(f_hz / 1000000)
        f2_hz = read_int(f"{hw}/freq2_input", 0)
        if f2_hz > 0:
            mem_clock_mhz = round(f2_hz / 1000000)
        p_uw = read_int(f"{hw}/power1_average", 0) or read_int(f"{hw}/power1_input", 0)
        if p_uw > 0:
            power_w = round(p_uw / 1000000.0, 1)

    if clock_mhz == 0:
        drm_dir = os.path.dirname(card)
        for gt_f in glob.glob(f"{drm_dir}/gt_cur_freq_mhz") + glob.glob(f"{drm_dir}/gt/gt0/rps_cur_freq_mhz"):
            v = read_int(gt_f, 0)
            if v > 0:
                clock_mhz = v
                break

    return (
        {
            "available": True,
            "name": name,
            "driver": driver,
            "pci": pci_slot,
            "util3d": util_3d,
            "utilCopy": util_copy,
            "utilEncode": util_enc,
            "utilDecode": util_dec,
            "utilTotal": util_total,
            "vramUsed": vram_used,
            "vramTotal": vram_total,
            "gttUsed": gtt_used,
            "gttTotal": gtt_total,
            "vramPercent": round(vram_used * 100.0 / vram_total, 1) if vram_total > 0 else 0.0,
            "tempC": temp_c,
            "clockMhz": clock_mhz,
            "memClockMhz": mem_clock_mhz,
            "powerW": power_w,
        },
        fd_engines,
        pid_gpu_ns,
        pid_vram,
    )


_UID_CACHE = {}
_GUI_CACHE = {"ts": 0.0, "pids": {}}
_ICON_MAP_CACHE = None


def uid_name(uid):
    if uid in _UID_CACHE:
        return _UID_CACHE[uid]
    try:
        name = pwd.getpwuid(uid).pw_name
    except Exception:
        name = str(uid)
    _UID_CACHE[uid] = name
    return name


def get_icon_map():
    """Строит карту соответствия имени бинарника/класса -> иконки из .desktop файлов."""
    global _ICON_MAP_CACHE
    if _ICON_MAP_CACHE is not None:
        return _ICON_MAP_CACHE

    mapping = {
        "chrome": "google-chrome",
        "google-chrome-stable": "google-chrome",
        "chromium": "chromium",
        "discord": "discord",
        "vesktop": "vesktop",
        "telegram-desktop": "telegram",
        "telegram": "telegram",
        "steam": "steam",
        "kitty": "kitty",
        "zed": "zed",
        "zeditor": "zed",
        "code": "code",
        "firefox": "firefox",
        "mpv": "mpv",
        "vlc": "vlc",
        "obs": "com.obsproject.Studio",
        "quickshell": "pixel-shell-settings",
        "hyprland": "preferences-system-windows",
    }

    search_dirs = [
        os.path.expanduser("~/.local/share/applications"),
        "/var/lib/flatpak/exports/share/applications",
        "/run/current-system/sw/share/applications",
    ] + glob.glob("/etc/profiles/per-user/*/share/applications")

    for d in search_dirs:
        if not os.path.isdir(d):
            continue
        for p in glob.glob(os.path.join(d, "*.desktop")):
            txt = read_file(p)
            if not txt:
                continue
            icon = ""
            exec_bin = ""
            wm_class = ""
            for line in txt.splitlines():
                if line.startswith("Icon=") and not icon:
                    icon = line.split("=", 1)[1].strip()
                elif line.startswith("Exec=") and not exec_bin:
                    raw = line.split("=", 1)[1].strip()
                    toks = [t for t in raw.split() if not t.startswith("%") and "=" not in t]
                    if toks:
                        exec_bin = os.path.basename(toks[0]).lower()
                elif line.startswith("StartupWMClass=") and not wm_class:
                    wm_class = line.split("=", 1)[1].strip().lower()
            if icon:
                stem = os.path.basename(p)[:-8].lower()
                mapping.setdefault(stem, icon)
                if exec_bin:
                    mapping.setdefault(exec_bin, icon)
                if wm_class:
                    mapping.setdefault(wm_class, icon)

    _ICON_MAP_CACHE = mapping
    return mapping


def clean_proc_name(raw_name):
    s = raw_name.strip()
    if not s:
        return s
    # Если передана строка с аргументами (как у Chromium: "chrome --type=renderer ..."),
    # берём только сам исполняемый файл до первого пробела
    first = s.split()[0]
    base = os.path.basename(first)
    while base.startswith(".") and base.endswith("-wrapped"):
        base = base[1 : -len("-wrapped")]
    if base.endswith("-wrapped"):
        base = base[: -len("-wrapped")]
    return base or s


def scan_processes(prev_procs, dt_sec, total_cpu_ticks_delta, total_mem_bytes, pid_gpu_ns, prev_pid_gpu_ns, pid_vram):
    """
    Собирает список процессов с точными дельтами CPU %, памяти, чтения/записи диска (Б/с) и GPU %.
    """
    cur_procs = {}
    rows = []
    total_threads = 0
    my_uid = os.getuid()
    dt_ns = max(1e6, dt_sec * 1e9)
    icon_map = get_icon_map()

    # Получаем список открытых окон Hyprland (кешируем на 2.5 с, чтобы не дёргать hyprctl каждую секунду)
    now_m = time.monotonic()
    if now_m - _GUI_CACHE["ts"] > 2.5 and shutil.which("hyprctl"):
        new_map = {}
        try:
            out = subprocess.check_output(["hyprctl", "clients", "-j"], text=True, stderr=subprocess.DEVNULL, timeout=0.4)
            for cl in json.loads(out):
                cpid = cl.get("pid")
                if cpid and int(cpid) > 0:
                    new_map[int(cpid)] = {
                        "class": str(cl.get("class") or cl.get("initialClass") or ""),
                        "title": str(cl.get("title") or ""),
                    }
            _GUI_CACHE["pids"] = new_map
            _GUI_CACHE["ts"] = now_m
        except Exception:
            pass
    gui_pids = _GUI_CACHE["pids"]

    for proc_dir in glob.glob("/proc/[0-9]*"):
        pid_str = proc_dir.rsplit("/", 1)[-1]
        if not pid_str.isdigit():
            continue
        pid = int(pid_str)
        stat_str = read_file(f"{proc_dir}/stat")
        if not stat_str:
            continue
        rparen = stat_str.rfind(")")
        lparen = stat_str.find("(")
        if lparen < 0 or rparen < 0:
            continue
        comm = stat_str[lparen + 1 : rparen]
        rest = stat_str[rparen + 2 :].split()
        if len(rest) < 22:
            continue
        state = rest[0]
        ppid = int(rest[1])
        utime = int(rest[11])
        stime = int(rest[12])
        nice = int(rest[16])
        num_threads = int(rest[17])
        rss_pages = int(rest[21])
        total_threads += num_threads

        cpu_ticks = utime + stime
        rss_bytes = max(0, rss_pages * PAGE_SIZE)

        # Пропускаем ядерные потоки с 0 памяти
        if rss_bytes == 0 and ppid in (0, 2):
            continue

        uid = my_uid
        status_txt = read_file(f"{proc_dir}/status")
        for sline in status_txt.splitlines():
            if sline.startswith("Uid:"):
                parts = sline.split()
                if len(parts) > 1 and parts[1].isdigit():
                    uid = int(parts[1])
                break

        r_bytes = 0
        w_bytes = 0
        io_txt = read_file(f"{proc_dir}/io")
        if io_txt:
            for iline in io_txt.splitlines():
                if iline.startswith("read_bytes:"):
                    r_bytes = int(iline.split(":", 1)[1].strip())
                elif iline.startswith("write_bytes:"):
                    w_bytes = int(iline.split(":", 1)[1].strip())

        cur_procs[pid] = (cpu_ticks, r_bytes, w_bytes)

        prev = prev_procs.get(pid)
        if prev and total_cpu_ticks_delta > 0:
            d_ticks = max(0, cpu_ticks - prev[0])
            cpu_pct = round(min(100.0, (d_ticks * 100.0) / max(1, total_cpu_ticks_delta)), 1)
            disk_r_bps = max(0.0, (r_bytes - prev[1]) / max(0.05, dt_sec))
            disk_w_bps = max(0.0, (w_bytes - prev[2]) / max(0.05, dt_sec))
        else:
            cpu_pct = 0.0
            disk_r_bps = 0.0
            disk_w_bps = 0.0

        g_ns = pid_gpu_ns.get(pid, 0)
        p_g_ns = prev_pid_gpu_ns.get(pid, g_ns)
        gpu_pct = round(min(100.0, max(0.0, (g_ns - p_g_ns) * 100.0 / dt_ns)), 1) if g_ns > p_g_ns else 0.0
        vram_bytes = pid_vram.get(pid, 0)

        cmdline_raw = read_file(f"{proc_dir}/cmdline")
        cmd_parts = [p for p in cmdline_raw.split("\x00") if p]
        full_cmd = " ".join(cmd_parts).strip() if cmd_parts else comm

        exe_path = ""
        try:
            exe_path = os.readlink(f"{proc_dir}/exe")
        except Exception:
            if cmd_parts:
                first_tok = cmd_parts[0].split()[0]
                if first_tok.startswith("/"):
                    exe_path = first_tok

        display_name = clean_proc_name(cmd_parts[0] if cmd_parts else comm)
        if not display_name:
            display_name = clean_proc_name(comm)

        win_info = gui_pids.get(pid)
        is_app = win_info is not None

        # Подбираем значок приложения
        low_name = display_name.lower()
        low_comm = clean_proc_name(comm).lower()
        win_class = (win_info["class"].lower() if win_info else "")
        icon = (
            icon_map.get(win_class)
            or icon_map.get(low_name)
            or icon_map.get(low_comm)
            or (win_class if win_class else "")
            or "application-x-executable"
        )

        mem_pct = round(rss_bytes * 100.0 / max(1, total_mem_bytes), 1)
        disk_total_bps = round(disk_r_bps + disk_w_bps)

        rows.append(
            {
                "pid": pid,
                "ppid": ppid,
                "name": display_name,
                "comm": comm,
                "cmd": full_cmd[:220],
                "cmdline": full_cmd[:220],
                "exe": exe_path,
                "icon": icon,
                "user": uid_name(uid),
                "state": state,
                "nice": nice,
                "threads": num_threads,
                "cpu": cpu_pct,
                "mem": rss_bytes,
                "memBytes": rss_bytes,
                "memPercent": mem_pct,
                "diskRead": round(disk_r_bps),
                "diskWrite": round(disk_w_bps),
                "diskTotal": disk_total_bps,
                "diskBps": disk_total_bps,
                "gpu": gpu_pct,
                "gpuPercent": gpu_pct,
                "vram": vram_bytes,
                "gpuMemBytes": vram_bytes,
                "isApp": is_app,
            }
        )

    return rows, cur_procs, total_threads


def collect_autostart():
    """
    Собирает элементы автозагрузки из ~/.config/autostart и /etc/xdg/autostart.
    """
    home = os.path.expanduser("~")
    user_dir = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.join(home, ".config")), "autostart")
    sys_dirs = [d + "/autostart" for d in os.environ.get("XDG_CONFIG_DIRS", "/etc/xdg").split(":") if d]
    icon_map = get_icon_map()

    entries = {}

    def parse_desktop(path, is_user):
        txt = read_file(path)
        if not txt:
            return None
        name = ""
        comment = ""
        icon = ""
        exec_cmd = ""
        hidden = False
        nodisplay = False
        for line in txt.splitlines():
            if line.startswith("Name[ru]="):
                name = line.split("=", 1)[1].strip()
            elif line.startswith("Name=") and not name:
                name = line.split("=", 1)[1].strip()
            elif line.startswith("Comment[ru]="):
                comment = line.split("=", 1)[1].strip()
            elif line.startswith("Comment=") and not comment:
                comment = line.split("=", 1)[1].strip()
            elif line.startswith("Icon="):
                icon = line.split("=", 1)[1].strip()
            elif line.startswith("Exec="):
                exec_cmd = line.split("=", 1)[1].strip()
            elif line.lower().startswith("hidden=true") or line.lower().startswith("x-gnome-autostart-enabled=false"):
                hidden = True
            elif line.lower().startswith("nodisplay=true"):
                nodisplay = True
        fname = os.path.basename(path)
        if not name:
            name = fname.replace(".desktop", "")
        name = clean_proc_name(name)
        if name.lower() == "discord":
            name = "Discord"

        if not icon:
            icon = icon_map.get(name.lower()) or icon_map.get(clean_proc_name(exec_cmd).lower()) or "application-x-executable"

        heavy_kw = ("steam", "discord", "telegram", "chrome", "electron", "docker", "ollama")
        med_kw = ("applet", "nm-", "blueman", "portal", "pipewire", "cliphist", "keyring")
        low_exec = (exec_cmd + " " + fname).lower()
        if any(k in low_exec for k in heavy_kw):
            impact = "Высокое"
        elif any(k in low_exec for k in med_kw):
            impact = "Среднее"
        else:
            impact = "Низкое"
        return {
            "id": fname,
            "file": path,
            "userFile": os.path.join(user_dir, fname),
            "name": name,
            "comment": comment or exec_cmd,
            "exec": exec_cmd,
            "icon": icon,
            "enabled": not hidden,
            "isUser": is_user,
            "scope": "user" if is_user else "system",
            "impact": impact,
            "nodisplay": nodisplay,
        }

    for sd in sys_dirs:
        for p in sorted(glob.glob(os.path.join(sd, "*.desktop"))):
            e = parse_desktop(p, False)
            if e:
                entries[e["id"]] = e

    for p in sorted(glob.glob(os.path.join(user_dir, "*.desktop"))):
        e = parse_desktop(p, True)
        if e:
            entries[e["id"]] = e

    return sorted(entries.values(), key=lambda x: (not x["enabled"], x["name"].lower()))


CATEGORY_LABELS = {
    "desktop": "Рабочий стол",
    "audio": "Звук",
    "network": "Сеть",
    "storage": "Диски",
    "security": "Безопасность",
    "ai": "ИИ",
    "system": "Система",
}

# Словарь понятных русских описаний и иконок для служб NixOS / Linux
SERVICE_CATALOG = {
    "pixel-shell.service": ("Оболочка Pixel Shell", "Панель задач, лаунчер, шторка быстрые настройки, уведомления и окна оболочки", "space_dashboard", "desktop"),
    "pixel-automount.service": ("Автомонтирование дисков", "Автоматически подключает внутренние и внешние диски, SSD и флешки без пароля", "hard_drive", "storage"),
    "pixel-reminders.service": ("Напоминания календаря", "Фоновая проверка событий календаря и отправка уведомлений по расписанию", "notifications_active", "desktop"),
    "pipewire.service": ("Звуковой сервер PipeWire", "Отвечает за весь звук, микрофоны и захват видео экрана в Wayland", "volume_up", "audio"),
    "pipewire-pulse.service": ("Совместимость PulseAudio", "Позволяет обычным программам и играм выводить звук через PipeWire", "graphic_eq", "audio"),
    "wireplumber.service": ("Менеджер аудиосессий WirePlumber", "Управляет маршрутизацией звука, переключением наушников и Bluetooth-гарнитур", "headphones", "audio"),
    "xdg-desktop-portal.service": ("Портал рабочего стола XDG", "Единые диалоги выбора файлов, скриншоты и доступ к экрану для приложений", "web_asset", "desktop"),
    "xdg-desktop-portal-hyprland.service": ("Портал Hyprland", "Захват экрана (OBS, Discord), скриншоты и выбор окон в Wayland", "screenshot_monitor", "desktop"),
    "xdg-desktop-portal-gtk.service": ("Портал GTK", "Оформление диалогов и интеграция тем для приложений GTK и Flatpak", "palette", "desktop"),
    "cliphist.service": ("История буфера обмена (Текст)", "Сохраняет скопированный текст для быстрого вызова по Super + V", "content_paste", "desktop"),
    "cliphist-images.service": ("История буфера обмена (Картинки)", "Сохраняет скопированные изображения и скриншоты в историю буфера", "image", "desktop"),
    "NetworkManager.service": ("Управление сетью (NetworkManager)", "Подключение по Ethernet, Wi‑Fi, VPN и автоматическая настройка DNS", "wifi", "network"),
    "wpa_supplicant.service": ("Аутентификация Wi‑Fi (WPA)", "Безопасное подключение к беспроводным сетям Wi‑Fi (WPA2 / WPA3)", "wifi_lock", "network"),
    "bluetooth.service": ("Служба Bluetooth (BlueZ)", "Подключение беспроводных наушников, геймпадов, мышей и клавиатур", "bluetooth", "network"),
    "avahi-daemon.service": ("Обнаружение устройств в сети (Avahi)", "Находит локальные устройства, принтеры и телефоны для Quick Share", "radar", "network"),
    "udisks2.service": ("Управление накопителями (UDisks2)", "Монтирование, безопасное извлечение и чтение состояния дисков и SSD", "storage", "storage"),
    "gvfs-daemon.service": ("Виртуальная файловая система GVFS", "Работа корзины, сетевых папок (SSH/SFTP, SMB) и подключение телефонов по MTP", "folder_shared", "storage"),
    "gvfs-udisks2-volume-monitor.service": ("Монитор томов GVFS", "Отслеживает подключение дисков и флешек для файлового менеджера", "usb", "storage"),
    "gvfs-mtp-volume-monitor.service": ("Монитор телефонов MTP", "Автоматическое определение смартфонов Android при подключении по USB", "smartphone", "storage"),
    "ollama.service": ("Локальный ИИ-сервер Ollama", "Запуск локальных языковых моделей (LLM) на видеокарте и процессоре", "psychology", "ai"),
    "greetd.service": ("Менеджер входа в систему (Greetd)", "Автоматический вход в сессию Hyprland при загрузке и экран входа", "login", "system"),
    "polkit.service": ("Контроль привилегий (Polkit)", "Безопасный запрос прав администратора для системных действий", "admin_panel_settings", "security"),
    "gnome-keyring-daemon.service": ("Связка ключей и паролей", "Зашифрованное хранилище паролей Wi‑Fi, браузеров и SSH-ключей", "key", "security"),
    "rtkit-daemon.service": ("Реальное время для звука (RealtimeKit)", "Выдаёт высокий приоритет звуковому серверу, чтобы звук не хрипел под нагрузкой", "speed", "audio"),
    "upower.service": ("Управление питанием (UPower)", "Отслеживает заряд аккумулятора ноутбука, мышей и беспроводных гарнитур", "battery_charging_full", "system"),
    "systemd-journald.service": ("Системный журнал (Journald)", "Сбор и хранение логов ядра, служб и приложений", "article", "system"),
    "systemd-logind.service": ("Менеджер сессий пользователей (Logind)", "Управление входом, блокировкой экрана, кнопкой питания и сном", "manage_accounts", "system"),
    "systemd-udevd.service": ("Диспетчер оборудования (udev)", "Обнаружение подключаемых устройств, видеокарт, USB и дисков", "memory", "system"),
    "systemd-timesyncd.service": ("Синхронизация точного времени (NTP)", "Автоматическая настройка системных часов через интернет", "schedule", "system"),
    "systemd-oomd.service": ("Защита от нехватки памяти (OOMD)", "Предотвращает зависание системы при полном исчерпании ОЗУ", "health_and_safety", "system"),
    "nix-daemon.service": ("Демон сборки пакетов Nix", "Управляет хранилищем /nix/store, сборкой пакетов и обновлениями системы", "deployed_code", "system"),
    "docker.service": ("Контейнеры Docker", "Запуск изолированных контейнеров и сред разработки", "view_in_ar", "system"),
    "cups.service": ("Служба печати (CUPS)", "Печать документов на локальных и сетевых принтерах", "print", "system"),
    "sshd.service": ("Сервер удалённого доступа SSH", "Позволяет безопасно подключаться к этому компьютеру по сети", "terminal", "network"),
    "dbus.service": ("Системная шина сообщений D-Bus", "Обмен командами и событиями между службами и графической оболочкой", "hub", "system"),
    "dbus-broker.service": ("Шина сообщений D-Bus", "Быстрый обмен данными между приложениями и службами системы", "hub", "system"),
    "flatpak-session-helper.service": ("Помощник сессии Flatpak", "Обеспечивает работу песочницы для приложений из Flathub", "inventory_2", "desktop"),
    "at-spi-dbus-bus.service": ("Шина специальных возможностей", "Интеграция интерфейса для экранных дикторов и автоматизации", "accessibility_new", "desktop"),
    "dconf.service": ("Хранилище настроек DConf", "Мгновенное сохранение настроек GTK-приложений и тем оформления", "tune", "desktop"),
    "scx.service": ("Планировщик ядра sched-ext (SCX)", "Оптимизирует распределение потоков ЦП для минимальных задержек в играх и отклике", "memory", "system"),
}


def describe_service(unit, raw_desc, scope):
    if unit in SERVICE_CATALOG:
        title, desc, icon, cat = SERVICE_CATALOG[unit]
        return title, desc, icon, cat

    u_low = unit.lower()
    base = unit.replace(".service", "")
    if "bluetooth" in u_low:
        return raw_desc or base, "Служба беспроводного подключения Bluetooth", "bluetooth", "network"
    if "network" in u_low or "wpa" in u_low or "dhcp" in u_low or "dns" in u_low or "vpn" in u_low:
        return raw_desc or base, "Сетевая служба подключения и маршрутизации трафика", "lan", "network"
    if "audio" in u_low or "sound" in u_low or "alsa" in u_low or "pulse" in u_low or "pipewire" in u_low:
        return raw_desc or base, "Системная служба обработки и вывода звука", "volume_up", "audio"
    if "disk" in u_low or "mount" in u_low or "fs" in u_low or "btrfs" in u_low or "fstrim" in u_low or "smart" in u_low:
        return raw_desc or base, "Обслуживание файловой системы и накопителей", "hard_drive", "storage"
    if "portal" in u_low or "gvfs" in u_low or "xdg" in u_low or "gtk" in u_low or "hypr" in u_low:
        return raw_desc or base, "Служба окружения рабочего стола и интеграции приложений", "space_dashboard", "desktop"
    if "nix" in u_low:
        return raw_desc or base, "Служба пакетного менеджера и конфигурации NixOS", "deployed_code", "system"
    if "systemd-" in u_low:
        return raw_desc or base, "Базовая системная служба инициализации и управления ОС (systemd)", "settings_applications", "system"

    cat = "desktop" if scope == "user" else "system"
    icon = "widgets" if scope == "user" else "dns"
    desc = raw_desc if raw_desc else ("Пользовательская служба сессии" if scope == "user" else "Системная фоновая служба")
    return base, desc, icon, cat


def collect_services():
    """
    Собирает список как пользовательских (--user), так и системных служб systemd,
    включая их состояние, PID и точное потребление памяти.
    """
    services = []

    for scope in ("user", "system"):
        cmd = ["systemctl"] + (["--user"] if scope == "user" else []) + [
            "list-units",
            "--type=service",
            "--all",
            "--no-pager",
            "--no-legend",
            "--plain",
        ]
        try:
            out = subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL, timeout=3.0)
        except Exception:
            continue

        unit_names = []
        basic = {}
        for line in out.splitlines():
            parts = line.split(None, 4)
            if len(parts) < 4:
                continue
            unit = parts[0]
            if not unit.endswith(".service") or unit.startswith("systemd-fsck@") or unit.startswith("user@") or unit.startswith("user-runtime-dir@"):
                continue
            load_st, active_st, sub_st = parts[1], parts[2], parts[3]
            if load_st == "not-found":
                continue
            raw_desc = parts[4].strip() if len(parts) > 4 else ""
            unit_names.append(unit)
            basic[unit] = (load_st, active_st, sub_st, raw_desc)

        props_map = {}
        if unit_names:
            show_cmd = ["systemctl"] + (["--user"] if scope == "user" else []) + [
                "show",
                "--property=Id,MainPID,MemoryCurrent,UnitFileState,ActiveEnterTimestamp",
                "--",
            ] + unit_names
            try:
                show_out = subprocess.check_output(show_cmd, text=True, stderr=subprocess.DEVNULL, timeout=4.0)
                for block in show_out.split("\n\n"):
                    kv = {}
                    for l in block.splitlines():
                        if "=" in l:
                            k, v = l.split("=", 1)
                            kv[k] = v
                    uid_id = kv.get("Id", "")
                    if uid_id:
                        props_map[uid_id] = kv
            except Exception:
                pass

        for unit in unit_names:
            load_st, active_st, sub_st, raw_desc = basic[unit]
            kv = props_map.get(unit, {})
            pid_s = kv.get("MainPID", "0")
            pid = int(pid_s) if pid_s.isdigit() else 0
            mem_s = kv.get("MemoryCurrent", "0")
            mem = int(mem_s) if mem_s.isdigit() and int(mem_s) < (1 << 60) else 0
            ufile_st = kv.get("UnitFileState", "")
            started_at = kv.get("ActiveEnterTimestamp", "")

            title, ru_desc, icon, cat_key = describe_service(unit, raw_desc, scope)
            cat_label = CATEGORY_LABELS.get(cat_key, cat_key)

            services.append(
                {
                    "unit": unit,
                    "name": unit.replace(".service", ""),
                    "title": title,
                    "explain": ru_desc,
                    "description": ru_desc,
                    "rawDescription": raw_desc,
                    "icon": icon,
                    "category": cat_label,
                    "categoryKey": cat_key,
                    "scope": scope,
                    "active": active_st,
                    "sub": sub_st,
                    "running": sub_st == "running",
                    "failed": active_st == "failed" or sub_st == "failed",
                    "enabled": ufile_st in ("enabled", "enabled-runtime", "static", "linked"),
                    "unitFileState": ufile_st,
                    "pid": pid,
                    "memory": mem,
                    "memoryBytes": mem,
                    "startedAt": started_at,
                }
            )

    services.sort(
        key=lambda s: (
            0 if s["failed"] else (1 if s["running"] else (2 if s["active"] == "active" else 3)),
            0 if s["unit"] in SERVICE_CATALOG else 1,
            -s["memory"],
            s["title"].lower(),
        )
    )
    return services


def snapshot_proc_counters():
    """Быстрый начальный снимок счётчиков CPU/IO всех процессов для расчёта дельт с первого кадра."""
    snap = {}
    for proc_dir in glob.glob("/proc/[0-9]*"):
        pid_str = proc_dir.rsplit("/", 1)[-1]
        if not pid_str.isdigit():
            continue
        pid = int(pid_str)
        stat_str = read_file(f"{proc_dir}/stat")
        if not stat_str:
            continue
        rparen = stat_str.rfind(")")
        if rparen < 0:
            continue
        rest = stat_str[rparen + 2 :].split()
        if len(rest) < 13:
            continue
        cpu_ticks = int(rest[11]) + int(rest[12])
        r_bytes = 0
        w_bytes = 0
        io_txt = read_file(f"{proc_dir}/io")
        if io_txt:
            for iline in io_txt.splitlines():
                if iline.startswith("read_bytes:"):
                    r_bytes = int(iline.split(":", 1)[1].strip())
                elif iline.startswith("write_bytes:"):
                    w_bytes = int(iline.split(":", 1)[1].strip())
        snap[pid] = (cpu_ticks, r_bytes, w_bytes)
    return snap


def run_monitor(interval=1.0, once=False):
    cpu_static = get_cpu_Static()
    prev_jiffies = read_cpu_jiffies()
    prev_disks = read_disk_counters()
    prev_nets = read_net_counters()
    prev_fd_engines, prev_pid_gpu_ns, _ = scan_fdinfo_gpu()
    prev_procs = snapshot_proc_counters()
    prev_ts = time.monotonic()

    time.sleep(0.15)

    while True:
        now_ts = time.monotonic()
        dt = max(0.05, now_ts - prev_ts)

        # 1. CPU
        cur_jiffies = read_cpu_jiffies()
        t0, i0 = prev_jiffies.get("cpu", (0, 0))
        t1, i1 = cur_jiffies.get("cpu", (0, 0))
        dt_total = max(1, t1 - t0)
        dt_idle = max(0, i1 - i0)
        cpu_pct = round(min(100.0, max(0.0, (dt_total - dt_idle) * 100.0 / dt_total)), 1)

        cores_pct = []
        core_keys = sorted([k for k in cur_jiffies.keys() if k != "cpu" and k[3:].isdigit()], key=lambda k: int(k[3:]))
        for ck in core_keys:
            ct0, ci0 = prev_jiffies.get(ck, (0, 0))
            ct1, ci1 = cur_jiffies.get(ck, (0, 0))
            cdt = max(1, ct1 - ct0)
            cdi = max(0, ci1 - ci0)
            cores_pct.append(round(min(100.0, max(0.0, (cdt - cdi) * 100.0 / cdt)), 1))

        # 2. Memory
        mem_info = get_mem_info()

        # 3. GPU + per-process GPU
        gpu_info, cur_fd_engines, cur_pid_gpu_ns, pid_vram = get_gpu_metrics(prev_fd_engines, prev_ts, now_ts)

        # 4. Processes
        procs, cur_procs, total_threads = scan_processes(
            prev_procs, dt, dt_total, mem_info["total"], cur_pid_gpu_ns, prev_pid_gpu_ns, pid_vram
        )

        # 5. Disks
        cur_disks = read_disk_counters()
        disks_list = []
        max_disk_active = 0.0
        total_disk_r = 0.0
        total_disk_w = 0.0
        for dname, dc in sorted(cur_disks.items()):
            pdc = prev_disks.get(dname, dc)
            r_bps = max(0.0, (dc["r_bytes"] - pdc["r_bytes"]) / dt)
            w_bps = max(0.0, (dc["w_bytes"] - pdc["w_bytes"]) / dt)
            active_pct = round(min(100.0, max(0.0, (dc["io_ms"] - pdc["io_ms"]) * 100.0 / (dt * 1000.0))), 1)
            meta = get_disk_meta(dname)
            max_disk_active = max(max_disk_active, active_pct)
            total_disk_r += r_bps
            total_disk_w += w_bps
            disks_list.append(
                {
                    "name": dname,
                    "model": meta["model"],
                    "kind": meta["kind"],
                    "type": meta["kind"],
                    "size": meta["size"],
                    "sizeBytes": meta["size"],
                    "activePercent": active_pct,
                    "readBps": round(r_bps),
                    "writeBps": round(w_bps),
                    "totalReadBytes": dc["r_bytes"],
                    "totalWriteBytes": dc["w_bytes"],
                }
            )

        # 6. Network
        cur_nets = read_net_counters()
        nets_list = []
        total_rx_bps = 0.0
        total_tx_bps = 0.0
        for iname, nc in sorted(cur_nets.items()):
            pnc = prev_nets.get(iname, nc)
            rx_bps = max(0.0, (nc["rx"] - pnc["rx"]) / dt)
            tx_bps = max(0.0, (nc["tx"] - pnc["tx"]) / dt)
            meta = get_net_meta(iname)
            if meta["up"] or nc["rx"] > 0:
                total_rx_bps += rx_bps
                total_tx_bps += tx_bps
                nets_list.append(
                    {
                        "name": iname,
                        "type": meta["type"],
                        "up": meta["up"],
                        "mac": meta["mac"],
                        "speedMbps": meta["speedMbps"],
                        "rxBps": round(rx_bps),
                        "txBps": round(tx_bps),
                        "totalRx": nc["rx"],
                        "totalTx": nc["tx"],
                    }
                )

        uptime_sec = 0
        up_txt = read_file("/proc/uptime").split()
        if up_txt:
            try:
                uptime_sec = int(float(up_txt[0]))
            except Exception:
                pass
        fd_nr = 0
        fn_txt = read_file("/proc/sys/fs/file-nr").split()
        if fn_txt and fn_txt[0].isdigit():
            fd_nr = int(fn_txt[0])

        payload = {
            "cpu": {
                "model": cpu_static["model"],
                "physicalCores": cpu_static["physicalCores"],
                "logicalCores": cpu_static["logicalCores"],
                "maxGhz": cpu_static["maxGhz"],
                "curGhz": get_cpu_cur_ghz(),
                "percent": cpu_pct,
                "cores": cores_pct,
                "processes": len(procs),
                "threads": total_threads,
                "handles": fd_nr,
                "uptimeSec": uptime_sec,
            },
            "memory": mem_info,
            "gpu": gpu_info,
            "disks": disks_list,
            "diskSummary": {
                "activePercent": round(max_disk_active, 1),
                "readBps": round(total_disk_r),
                "writeBps": round(total_disk_w),
            },
            "network": nets_list,
            "networks": nets_list,
            "netSummary": {
                "rxBps": round(total_rx_bps),
                "txBps": round(total_tx_bps),
            },
            "processes": procs,
        }

        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
        sys.stdout.flush()

        if once:
            break

        prev_jiffies = cur_jiffies
        prev_disks = cur_disks
        prev_nets = cur_nets
        prev_fd_engines = cur_fd_engines
        prev_pid_gpu_ns = cur_pid_gpu_ns
        prev_procs = cur_procs
        prev_ts = now_ts

        time.sleep(interval)


def toggle_autostart_file(path, enabled):
    home = os.path.expanduser("~")
    user_dir = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.join(home, ".config")), "autostart")
    os.makedirs(user_dir, exist_ok=True)
    fname = os.path.basename(path)
    target = os.path.join(user_dir, fname)
    txt = read_file(target) or read_file(path)
    if not txt:
        return
    lines = []
    found_hidden = False
    for line in txt.splitlines():
        if line.lower().startswith("hidden=") or line.lower().startswith("x-gnome-autostart-enabled="):
            continue
        lines.append(line)
    if not enabled:
        lines.append("Hidden=true")
    with open(target, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def add_autostart_file(name, exec_cmd, icon, comment):
    home = os.path.expanduser("~")
    user_dir = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.join(home, ".config")), "autostart")
    os.makedirs(user_dir, exist_ok=True)
    slug = re.sub(r"[^a-zA-Z0-9_-]+", "-", name.strip().lower()).strip("-") or "custom-app"
    target = os.path.join(user_dir, f"{slug}.desktop")
    content = (
        "[Desktop Entry]\n"
        "Type=Application\n"
        f"Name={name}\n"
        f"Exec={exec_cmd}\n"
        f"Icon={icon or 'application-x-executable'}\n"
        f"Comment={comment or exec_cmd}\n"
        "Terminal=false\n"
    )
    with open(target, "w", encoding="utf-8") as f:
        f.write(content)


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "once"
    if mode == "monitor":
        interval = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
        run_monitor(interval=interval, once=False)
    elif mode == "once":
        run_monitor(interval=0.15, once=True)
    elif mode == "autostart":
        print(json.dumps(collect_autostart(), ensure_ascii=False))
    elif mode == "autostart-toggle" and len(sys.argv) >= 4:
        toggle_autostart_file(sys.argv[2], sys.argv[3].lower() == "true")
    elif mode == "autostart-remove" and len(sys.argv) >= 3:
        try:
            if os.path.exists(sys.argv[2]):
                os.remove(sys.argv[2])
        except Exception:
            pass
    elif mode == "autostart-add" and len(sys.argv) >= 4:
        add_autostart_file(
            sys.argv[2],
            sys.argv[3],
            sys.argv[4] if len(sys.argv) > 4 else "application-x-executable",
            sys.argv[5] if len(sys.argv) > 5 else "",
        )
    elif mode == "services":
        print(json.dumps(collect_services(), ensure_ascii=False))
    elif mode == "service-action" and len(sys.argv) >= 5:
        scope, action, unit = sys.argv[2], sys.argv[3], sys.argv[4]
        if action not in ("start", "stop", "restart", "enable", "disable"):
            return
        if not re.fullmatch(r"[A-Za-z0-9@._:\\-]+", unit) or unit.startswith("-"):
            return
        if scope == "user":
            subprocess.run(["systemctl", "--user", action, "--", unit], check=False)
        else:
            subprocess.run(["/run/wrappers/bin/pkexec", "systemctl", action, "--", unit], check=False)
    elif mode in ("service-logs", "logs"):
        scope = sys.argv[2] if len(sys.argv) > 2 else "system"
        unit = sys.argv[3] if len(sys.argv) > 3 else ""
        lines_n = sys.argv[4] if len(sys.argv) > 4 else "80"
        if not re.fullmatch(r"[A-Za-z0-9@._:\\-]+", unit) or unit.startswith("-") or not str(lines_n).isdigit():
            out = "Некорректное имя службы"
        else:
            cmd = ["journalctl"] + (["--user"] if scope == "user" else []) + ["-u", unit, "-n", str(lines_n), "--no-pager", "-o", "short-iso"]
            try:
                out = subprocess.check_output(cmd, text=True, stderr=subprocess.STDOUT, timeout=3.0)
            except Exception as e:
                out = f"Не удалось прочитать журнал: {e}"
        if mode == "service-logs":
            print(json.dumps({"logs": out}, ensure_ascii=False))
        else:
            print(out)
    elif mode in ("kill", "kill-force", "stop", "resume") and len(sys.argv) >= 3:
        try:
            pid = int(sys.argv[2])
            sig = {
                "kill": signal.SIGTERM,
                "kill-force": signal.SIGKILL,
                "stop": signal.SIGSTOP,
                "resume": signal.SIGCONT,
            }[mode]
            os.kill(pid, sig)
        except Exception:
            pass
    elif mode == "renice" and len(sys.argv) >= 4:
        try:
            pid = int(sys.argv[2])
            nice_val = int(sys.argv[3])
            os.setpriority(os.PRIO_PROCESS, pid, nice_val)
        except Exception:
            pass


if __name__ == "__main__":
    main()
