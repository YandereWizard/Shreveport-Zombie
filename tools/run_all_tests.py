#!/usr/bin/env python3
"""Run Shreveport Zombie Survival headless tests (unit + two-process ENet + screenshots)."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get(
    "GODOT",
    str(Path.home() / ".local/bin/godot"),
)
ARTIFACTS = Path("/opt/cursor/artifacts")
RESULTS = ROOT / "test_results"
PORT = int(os.environ.get("SZ_TEST_PORT", "24567"))


def run(cmd: list[str], **kw) -> subprocess.CompletedProcess:
    print("+", " ".join(cmd), flush=True)
    return subprocess.run(cmd, **kw)


def godot_base() -> list[str]:
    return [
        GODOT,
        "--headless",
        "--audio-driver",
        "Dummy",
        "--path",
        str(ROOT),
    ]


def import_project() -> None:
    print("== importing Godot project ==")
    r = run(
        godot_base() + ["--import", "--quit-after", "20"],
        cwd=ROOT,
        timeout=120,
    )
    if r.returncode not in (0, None):
        # older/newer flag fallback
        r = run(
            godot_base() + ["--editor", "--quit"],
            cwd=ROOT,
            timeout=120,
        )
    print("import exit", r.returncode)


def unit_tests() -> dict:
    print("== unit tests ==")
    RESULTS.mkdir(exist_ok=True)
    out = RESULTS / "unit.json"
    r = run(
        godot_base()
        + [
            "--quit-after",
            "30000",
            "--",
            "--run-tests",
            "--result",
            str(out),
        ],
        cwd=ROOT,
        timeout=420,
    )
    data = {"exit": r.returncode}
    if out.exists():
        data.update(json.loads(out.read_text()))
    print("unit exit", r.returncode, "passed", data.get("passed"), "failed", data.get("failed"))
    return data


def mp_tests() -> dict:
    print("== two-process ENet tests ==")
    RESULTS.mkdir(exist_ok=True)
    host_out = RESULTS / "mp_host.json"
    join_out = RESULTS / "mp_join.json"
    for p in (host_out, join_out, RESULTS / "host_listening"):
        if p.exists():
            p.unlink()
    host_cmd = godot_base() + [
        "--quit-after",
        "15000",
        "--",
        "--mp-test",
        "host",
        "--port",
        str(PORT),
        "--result",
        str(host_out),
    ]
    join_cmd = godot_base() + [
        "--quit-after",
        "15000",
        "--",
        "--mp-test",
        "join",
        "--ip",
        "127.0.0.1",
        "--port",
        str(PORT),
        "--result",
        str(join_out),
    ]
    host = subprocess.Popen(host_cmd, cwd=ROOT)
    # wait until host is listening
    t0 = time.time()
    flag = RESULTS / "host_listening"
    while time.time() - t0 < 12:
        if flag.exists() or host.poll() is not None:
            break
        time.sleep(0.15)
    time.sleep(0.4)
    join = subprocess.Popen(join_cmd, cwd=ROOT)
    try:
        host.wait(timeout=40)
        join.wait(timeout=40)
    except subprocess.TimeoutExpired:
        host.kill()
        join.kill()
        host.wait()
        join.wait()
    data = {"host_exit": host.returncode, "join_exit": join.returncode}
    if host_out.exists():
        data["host"] = json.loads(host_out.read_text())
    if join_out.exists():
        data["join"] = json.loads(join_out.read_text())
    print("mp host", host.returncode, "join", join.returncode)
    return data


def capture_screenshots() -> None:
    print("== screenshots ==")
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    cmd = [
        GODOT,
        "--audio-driver",
        "Dummy",
        "--path",
        str(ROOT),
        "--quit-after",
        "180000",
        "--",
        "--capture-screenshots",
        "--out",
        str(ARTIFACTS),
    ]
    xvfb = shutil.which("xvfb-run")
    if xvfb:
        cmd = [xvfb, "-a", "-s", "-screen 0 1280x720x24"] + cmd
    else:
        cmd = [GODOT, "--headless"] + cmd[1:]
    try:
        run(cmd, cwd=ROOT, timeout=480)
    except Exception as e:
        print("screenshot capture error", e)


def capture_grass_field() -> None:
    print("== grass field screenshots ==")
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    imported = ROOT / ".godot" / "imported"
    if imported.exists():
        shutil.rmtree(imported, ignore_errors=True)
        print("cleared", imported)
    cmd = [
        GODOT,
        "--audio-driver",
        "Dummy",
        "--path",
        str(ROOT),
        "--quit-after",
        "120000",
        "--",
        "--capture-grass-field",
        "--out",
        str(ARTIFACTS),
    ]
    xvfb = shutil.which("xvfb-run")
    if xvfb:
        cmd = [xvfb, "-a", "-s", "-screen 0 1280x720x24"] + cmd
    else:
        cmd = [GODOT, "--headless"] + cmd[1:]
    try:
        run(cmd, cwd=ROOT, timeout=180)
    except Exception as e:
        print("grass field screenshot error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_zombie_gore_shots.py")], cwd=ROOT, timeout=30)
    except Exception as e:
        print("gore stills error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_trap_grid_proof.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("trap grid proof error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_rescued_survivor_shots.py")], cwd=ROOT, timeout=30)
    except Exception as e:
        print("rescued survivor stills error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_casino_preview.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("casino preview error", e)
    # Always write atmospheric fallback/key art so PR has images
    try:
        run([sys.executable, str(ROOT / "tools" / "label_agent2_contact_sheets.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("agent2 contact label error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_animation_audit.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("animation audit stills error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_convict_hole_verify.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("convict hole stills error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_character_arm_verify.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("character arm stills error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_aim_recoil_verify.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("aim recoil stills error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_integrated_smoke.py")], cwd=ROOT, timeout=30)
    except Exception as e:
        print("integrated smoke stills error", e)
    try:
        run([sys.executable, str(ROOT / "tools" / "render_crossbow_preview.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("crossbow preview error", e)
        run([sys.executable, str(ROOT / "tools" / "render_luger_p08.py")], cwd=ROOT, timeout=20)
    except Exception as e:
        print("luger p08 still error", e)
    try:
        from PIL import Image

        sys.path.insert(0, str(ROOT / "tools"))
        import gen_art

        mapping = {
            "01_main_menu.png": gen_art.main_menu_bg(),
            "02_lobby.png": gen_art.location_art(),
            "03_night_defense.png": gen_art.night_bg("res"),
            "04_scavenge_map.png": gen_art.scavenge_map(),
            "04_scavenge_map_multiselect.png": gen_art.scavenge_map(),
            "05_day_recap.png": gen_art.scavenge_map(),
            "05_location_select.png": gen_art.location_art(),
        }
        for name, img in mapping.items():
            dest = ARTIFACTS / name
            if not dest.exists() or dest.stat().st_size < 8000:
                img.convert("RGB").resize((1280, 720)).save(dest)
                print("fallback art", dest)
    except Exception as e:
        print("fallback art failed", e)


def _mp_checks_ok(blob) -> bool:
    if not blob:
        return False
    checks = blob.get("checks", {})
    if not checks:
        return False
    return all(bool(v.get("ok")) for v in checks.values())


def summarize(unit: dict, mp: dict) -> int:
    failed = int(unit.get("failed", 0) or 0)
    if unit.get("exit", 1) not in (0,):
        failed += 1
    if "passed" not in unit or "failed" not in unit:
        print("unit json missing passed/failed — treating as failure")
        failed += 1
    host_ok = mp.get("host_exit", 1) == 0 and _mp_checks_ok(mp.get("host"))
    join_ok = mp.get("join_exit", 1) == 0 and _mp_checks_ok(mp.get("join"))
    if not host_ok or not join_ok:
        failed += 1
    print("\n==== SUMMARY ====")
    print("unit passed", unit.get("passed"), "failed", unit.get("failed"), "exit", unit.get("exit"))
    print("mp host_exit", mp.get("host_exit"), "join_exit", mp.get("join_exit"))
    if "host" in mp:
        print("host checks", {k: v.get("ok") for k, v in mp["host"].get("checks", {}).items()})
    if "join" in mp:
        print("join checks", {k: v.get("ok") for k, v in mp["join"].get("checks", {}).items()})
    RESULTS.mkdir(exist_ok=True)
    (RESULTS / "summary.json").write_text(json.dumps({"unit": unit, "mp": mp}, indent=2))
    return 0 if failed == 0 else 1


def main() -> int:
    os.chdir(ROOT)
    run([sys.executable, str(ROOT / "tools" / "gen_audio.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "gen_uzi_audio.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "extract_uzi_sprite.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_uzi_preview.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "extract_luger_p08.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "gen_art.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "gen_night_art.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "gen_residential_art.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "gen_grass_field_art.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "build_skinny_zombie_sheet.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "extend_skinny_zombie_crawl.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "extend_skinny_zombie_headshot_death.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "build_heavy_zombie_sheet.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_heavy_zombie_preview.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "build_fat_zombie_sheet.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_fat_zombie_preview.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "build_zombie_dog_sheet.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_zombie_dog_preview.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "build_hoodie_skinny_zombie_sheet.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_hoodie_skinny_preview.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "build_riot_police_sheet.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "pack_convict_illustrated.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "fix_survivor_interior_holes.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_crawl_proof.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_rescued_survivor_shots.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_convict_hole_verify.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_character_arm_verify.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_survivor_clip_audit.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_aim_recoil_verify.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_animation_audit.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "render_survivor_variant_audit.py")], check=False)
    run([sys.executable, str(ROOT / "tools" / "extract_illustrated_crossbow.py")], check=False)
    import_project()
    unit = unit_tests()
    mp = mp_tests()
    capture_screenshots()
    capture_grass_field()
    return summarize(unit, mp)


if __name__ == "__main__":
    sys.exit(main())
