#!/usr/bin/env python3
"""Mirror of the GDScript simulation core (engine_model.gd, drivetrain_model.gd, vehicle_spec.gd).

Godot is not needed to run this. It checks:
  * every part referenced by a vehicle exists and fits its slot,
  * the stock car produces plausible numbers (power, torque, 0-100, top speed),
  * every taught lesson actually happens in the model (bolt-ons small, cams move the peak,
    injectors without ECU calibration lose power, rev limit follows weakest part, etc.).

Keep the constants here in sync with the GDScript files. Run:  python3 tools/validate_sim.py
"""
import json, math, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PARTS = {p["id"]: p for p in json.load(open(os.path.join(ROOT, "data/parts.json")))["parts"]}
VEHICLES = {v["id"]: v for v in json.load(open(os.path.join(ROOT, "data/vehicles.json")))["vehicles"]}

# ---- constants (keep in sync with engine_model.gd) ----
NM_PER_LITRE_REF = 98.0
CR_REF = 9.5
IDLE_RPM = 900.0
HP_PER_KW = 1.341
INJ_HP_PER_CC = 0.152
PUMP_HP_PER_LPH = 1.9
INLET_K = 300.0
KNOCK_LIMIT = 13.5
ENGINE_SLOTS = ["block", "crankshaft", "rods", "pistons", "head", "camshaft", "valve_springs", "timing",
                "intake_manifold", "throttle_body", "injectors", "fuel_pump", "exhaust_manifold", "exhaust",
                "ecu", "radiator", "water_pump", "oil_pump"]


def lerp(a, b, t):
    return a + (b - a) * t


def soft_min(values, p):
    # normalised so equal values return that value; the most restrictive part dominates
    s = sum(v ** -p for v in values) / len(values)
    return s ** (-1.0 / p)


def soft_cap(x, cap, n):
    return x / (1.0 + (x / cap) ** n) ** (1.0 / n)


class Build:
    def __init__(self, vid):
        self.v = VEHICLES[vid]
        self.installed = {s: dict(e) for s, e in self.v["starting_parts"].items()}
        self.tune = {}

    def install(self, slot, pid, cond=1.0):
        self.installed[slot] = {"id": pid, "condition": cond}

    def part(self, slot):
        e = self.installed.get(slot)
        return PARTS[e["id"]] if e else None

    def stat(self, slot, key, default=0.0):
        p = self.part(slot)
        if not p:
            return default
        return p["stats"].get(key, default)

    def cond(self, slot):
        e = self.installed.get(slot)
        return e["condition"] if e else 0.0

    def has(self, slot):
        return slot in self.installed

    def mass(self):
        return self.v["chassis_mass"] + sum(PARTS[e["id"]]["weight"] for e in self.installed.values())


def smoothstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def cal_factor(r):
    if r >= 1.0:
        return max(0.35, 1.0 - 0.9 * (r - 1.0) ** 1.3)
    d = 1.0 - r
    return max(0.35, 1.0 + 0.4 * d - 2.5 * d * d)


class Engine:
    def __init__(self, b):
        self.disp = b.stat("block", "displacement_l", 1.6)
        self.cyl = int(b.stat("block", "cylinders", 4))
        self.cr = b.stat("pistons", "compression", 9.5)
        self.profile = min(1, max(0, b.stat("camshaft", "profile", 0.45) + b.stat("intake_manifold", "profile_shift", 0)))
        self.flow_hp = soft_min([b.stat(s, "airflow_hp", 150) for s in
                                 ["head", "intake_manifold", "throttle_body", "exhaust_manifold", "exhaust"]], 6.0)
        self.tunable = b.stat("ecu", "tunable", 0) > 0.5
        self.aware = self.tunable or b.stat("ecu", "boost_aware", 0) > 0.5
        ecu_lim = b.stat("ecu", "rev_limit", 7000)
        if self.tunable:
            ecu_lim = min(max(b.tune.get("rev_limit", ecu_lim), 4000), ecu_lim)
        limits = {"ecu": ecu_lim, "camshaft": b.stat("camshaft", "rpm_limit", 8000),
                  "valve_springs": b.stat("valve_springs", "rpm_limit", 8000), "rods": b.stat("rods", "rpm_limit", 8000),
                  "crankshaft": b.stat("crankshaft", "rpm_limit", 8000), "pistons": b.stat("pistons", "rpm_limit", 8000),
                  "timing": b.stat("timing", "rpm_limit", 8000), "oil_pump": b.stat("oil_pump", "rpm_limit", 8000)}
        self.rev_source = min(limits, key=lambda k: limits[k])
        self.rev_limit = limits[self.rev_source]
        inj = b.stat("injectors", "cc_min", 220)
        self.fuel_hp = min(inj * self.cyl * INJ_HP_PER_CC, b.stat("fuel_pump", "lph", 90) * PUMP_HP_PER_LPH)
        cal = inj if self.tunable else b.stat("ecu", "calibrated_cc", 220)
        self.fuel_ratio = inj / cal
        self.fi = 0; self.boost = 0; self.ic_eff = 0; self.ic_drop = 0; self.parasitic = 0; self.comp_hp = 0
        if b.has("forced_induction"):
            self.fi = int(b.stat("forced_induction", "type", 1))
            mx = b.stat("forced_induction", "max_boost", 1)
            dflt = b.stat("forced_induction", "default_boost", 0.5)
            self.boost = min(max(b.tune.get("boost_bar", dflt), 0.2), mx) if self.tunable else dflt
            self.boost *= 0.75 + 0.25 * b.cond("forced_induction")
            self.s0 = b.stat("forced_induction", "spool_start", 3000)
            self.s1 = b.stat("forced_induction", "spool_full", 4500)
            self.comp_hp = b.stat("forced_induction", "compressor_hp", 250)
            self.parasitic = b.stat("forced_induction", "parasitic_kw", 0)
            self.ceff = 0.72 if self.fi == 1 else 0.55
            if b.has("intercooler"):
                self.ic_eff = b.stat("intercooler", "efficiency", 0.6) * (0.8 + 0.2 * b.cond("intercooler"))
                self.ic_drop = b.stat("intercooler", "pressure_drop", 0.04)
        core = ["block", "pistons", "head", "camshaft", "valve_springs", "rods", "crankshaft"]
        self.condition_factor = 0.8 + 0.2 * sum(b.cond(s) for s in core) / len(core)
        self.weakest = min(b.stat(s, "strength_nm", 999) for s in ["block", "pistons", "rods", "crankshaft"])
        self.cooling_kw = b.stat("radiator", "cooling_kw", 70) * b.stat("water_pump", "flow", 1.0) * (0.6 + 0.4 * b.cond("radiator"))
        self.scan()

    def boost_at(self, rpm):
        if not self.fi:
            return 0.0
        f = smoothstep(self.s0, self.s1, rpm)
        if self.fi == 2:
            f = lerp(0.35, 1.0, f)
        return max(0.0, self.boost * f - self.ic_drop * f)

    def charge_heat(self, pr):
        if pr <= 1:
            return 0.0
        return INLET_K * (pr ** 0.286 - 1) / self.ceff * (1 - self.ic_eff)

    def knock(self, pr):
        return self.cr * pr ** 0.45 * (1 + self.charge_heat(pr) / INLET_K)

    def raw_kw(self, rpm, fr=None):
        fr = self.fuel_ratio if fr is None else fr
        peak = lerp(3800, 6800, self.profile)
        width = lerp(3400, 2300, self.profile)
        x = (rpm - peak) / (width * 1.4 if rpm < peak else width)
        ve = max(0.3, lerp(0.88, 0.97, self.profile) * math.exp(-0.5 * x * x))
        eff = (1 - self.cr ** -0.3) / (1 - CR_REF ** -0.3)
        t = self.disp * NM_PER_LITRE_REF * ve * eff * self.condition_factor * cal_factor(fr)
        return t * rpm / 9549.0

    def torque(self, rpm, frac=1.0):
        rpm = min(max(rpm, IDLE_RPM * 0.5), self.rev_limit)
        pr = 1 + self.boost_at(rpm) * frac
        dens = pr * INLET_K / (INLET_K + self.charge_heat(pr))
        fr = self.fuel_ratio / pr if (pr > 1 and not self.aware) else self.fuel_ratio
        k = self.knock(pr)
        kf = 1.0 if k <= KNOCK_LIMIT else 1 - min(0.3, (k - KNOCK_LIMIT) * 0.1)
        kw = self.raw_kw(rpm, fr) * dens * kf
        kw = soft_cap(kw, self.flow_hp * pr / HP_PER_KW, 8.0)
        if self.fi:
            kw = soft_cap(kw, self.comp_hp / HP_PER_KW, 6.0)
        kw = soft_cap(kw, self.fuel_hp / HP_PER_KW, 12.0)
        kw -= self.parasitic * (rpm / self.rev_limit) ** 2
        return kw * 9549.0 / rpm

    def scan(self):
        self.pt = self.ptr = self.pp = self.ppr = self.kpeak = 0
        rpm = 1000.0
        while rpm <= self.rev_limit:
            t = self.torque(rpm)
            kw = t * rpm / 9549
            if t > self.pt:
                self.pt, self.ptr = t, rpm
            if kw > self.pp:
                self.pp, self.ppr = kw, rpm
            self.kpeak = max(self.kpeak, self.knock(1 + self.boost_at(rpm)))
            rpm += 50
        self.detonation = self.kpeak > KNOCK_LIMIT and not self.aware


def tire_radius(b):
    return (b.stat("tires", "rim_in", 14) * 25.4 / 2 + b.stat("tires", "width_mm", 185) * b.stat("tires", "aspect", 60) / 100) / 1000


def accel_test(b, verbose=False):
    """Straight-line point-mass launch with traction limit, shift time and drag. Returns (0-100 s, top km/h)."""
    e = Engine(b)
    ratios = b.stat("transmission", "ratios", [3.5, 2, 1.4, 1, 0.85])
    fd = b.stat("differential", "final_drive", 4.1)
    r = tire_radius(b)
    m = b.mass() + 75  # driver
    mu = b.stat("tires", "grip", 0.9) * (0.75 + 0.25 * b.cond("tires"))
    clutch = b.stat("clutch", "capacity_nm", 180) * (0.7 + 0.3 * b.cond("clutch"))
    cda = b.v["drag_cd"] * b.v["frontal_area"]
    ff = b.v.get("layout") == "FF"
    drive_static = b.v["front_weight_fraction"] if ff else 1 - b.v["front_weight_fraction"]
    dt, v, t, gear, shift = 0.005, 0.0, 0.0, 0, 0.0
    t100 = None
    top = 0
    while t < 120:
        rpm = max(v / r * 60 / (2 * math.pi) * ratios[gear] * fd, 2500 if gear == 0 and v < 8 else IDLE_RPM)
        if rpm >= e.rev_limit * 0.98 and gear < len(ratios) - 1 and shift <= 0:
            gear += 1
            shift = b.stat("transmission", "shift_time", 0.3)
        force = 0
        if shift > 0:
            shift -= dt
        else:
            tq = min(e.torque(min(rpm, e.rev_limit)), clutch)
            force = tq * ratios[gear] * fd * 0.88 / r
        accel_guess = force / m
        transfer = m * accel_guess * b.v["cg_height"] / b.v["wheelbase"]
        drive_load = m * 9.81 * drive_static + (-transfer if ff else transfer)
        force = min(force, mu * drive_load)
        drag = 0.5 * 1.225 * cda * v * v + 0.013 * m * 9.81
        v += (force - drag) / m * dt
        t += dt
        top = max(top, v)
        if t100 is None and v >= 100 / 3.6:
            t100 = t
    return t100, top * 3.6



def fitment(b):
    """Mirror of the wheel/tyre/suspension checks in vehicle_spec.gd."""
    notes, blockers = [], []
    tw, asp, rim = b.stat("tires", "width_mm", 185), b.stat("tires", "aspect", 60), b.stat("tires", "rim_in", 14)
    wd, ww, off = b.stat("wheels", "diameter_in", 14), b.stat("wheels", "width_in", 6), b.stat("wheels", "offset_mm", 35)
    r = tire_radius(b)
    if rim != wd:
        blockers.append("tyre/rim mismatch")
    stretch = ww - tw / 25.4 * 0.85
    if stretch > 1.0: notes.append("stretch")
    poke = (ww * 25.4 / 2 - off) - (5.5 * 25.4 / 2 - b.v["stock_offset_mm"])
    drop = b.stat("springs", "drop_mm", 0) / 1000
    intrusion = drop * 0.6 + (r - 0.289) + max(0, poke / 1000) * 0.5 + (tw - 185) / 1000 * 0.3
    if intrusion > b.v["fender_clearance_mm"] / 1000: notes.append("rubbing")
    if wd < b.stat("rotors", "min_wheel_in", 0): blockers.append("rotor clearance")
    m = b.mass() + 75
    freq = math.sqrt(b.stat("springs", "rate_front", 24) * 1000 / (m * b.v["front_weight_fraction"] / 2)) / (2 * math.pi)
    zb = b.stat("dampers", "zeta_bump", 0.25) * (0.4 + 0.6 * b.cond("dampers"))
    if freq > 2.3 and zb < 0.28: notes.append("pogo")
    return notes, blockers, freq

FAIL = []


def check(cond, msg):
    print(("  PASS " if cond else "  FAIL ") + msg)
    if not cond:
        FAIL.append(msg)


def main():
    print("== Data integrity ==")
    for vid, v in VEHICLES.items():
        for slot in v["slots"]:
            if slot in v.get("optional_slots", []):
                continue
            e = v["starting_parts"].get(slot)
            check(e is not None and e["id"] in PARTS and PARTS[e["id"]]["slot"] == slot, f"{vid}: slot {slot} filled with matching part")
    for pid, p in PARTS.items():
        check(p["brand"] in json.load(open(os.path.join(ROOT, "data/parts.json")))["brands"], f"{pid}: brand exists")

    print("\n== Stock Kestrel ==")
    b = Build("hoshino_kestrel_87")
    e = Engine(b)
    t100, top = accel_test(b)
    print(f"  mass {b.mass():.0f} kg | {e.pp*HP_PER_KW:.0f} hp @ {e.ppr:.0f} | {e.pt:.0f} Nm @ {e.ptr:.0f} | limit {e.rev_limit:.0f} ({e.rev_source})")
    print(f"  0-100 {t100:.1f} s | top {top:.0f} km/h | tyre radius {tire_radius(b)*1000:.0f} mm | flow cap {e.flow_hp:.0f} hp")
    check(850 <= b.mass() <= 1050, "stock mass plausible (850-1050 kg)")
    check(95 <= e.pp * HP_PER_KW <= 125, "stock power plausible for worn 1.6 NA (95-125 hp)")
    check(8.5 <= t100 <= 11.5, "stock 0-100 plausible (8.5-11.5 s)")
    check(170 <= top <= 205, "stock top speed plausible (170-205 km/h)")

    print("\n== Lessons ==")
    def hp(build):
        return Engine(build).pp * HP_PER_KW
    stock = hp(b)

    b2 = Build("hoshino_kestrel_87"); b2.install("exhaust", "takuma_catback_225")
    gain = hp(b2) - stock
    print(f"  cat-back alone: +{gain:.1f} hp")
    check(0.5 < gain < 10, "single bolt-on gives a small gain")

    b3 = Build("hoshino_kestrel_87"); b3.install("camshaft", "orochi_cam_280")
    e3 = Engine(b3)
    check(e3.ptr > e.ptr, "race cam moves torque peak higher")
    check(e3.torque(2500) < e.torque(2500), "race cam loses low-end torque")
    check(e3.rev_limit == e.rev_limit, "race cam alone can't raise rev limit (springs/ECU still limit)")

    b4 = Build("hoshino_kestrel_87"); b4.install("injectors", "vexel_inj_330")
    check(hp(b4) < stock * 0.85, f"330cc injectors on stock ECU lose power ({hp(b4):.0f} hp vs {stock:.0f})")
    b4.install("ecu", "redwire_ecu_standalone")
    e4 = Engine(b4)
    check(abs(e4.fuel_ratio - 1) < 1e-6, "tunable ECU recalibrates for injectors")
    check(e4.rev_limit == 7600 and e4.rev_source == "valve_springs", f"standalone ECU: limit now set by valve springs ({e4.rev_limit}, {e4.rev_source})")

    full = Build("hoshino_kestrel_87")
    for s, p in [("camshaft", "orochi_cam_280"), ("valve_springs", "orochi_springs_uprated"), ("head", "sakai_head_ported"),
                 ("intake_manifold", "sakai_intake_short"), ("throttle_body", "sakai_tb_52"), ("exhaust_manifold", "sakai_header_421"),
                 ("exhaust", "takuma_catback_225"), ("ecu", "redwire_ecu_standalone"), ("pistons", "kinetic_pistons_105"),
                 ("injectors", "vexel_inj_330"), ("fuel_pump", "vexel_fuelpump_190")]:
        full.install(s, p)
    ef = Engine(full)
    full_hp = ef.pp * HP_PER_KW
    print(f"  full NA build: {full_hp:.0f} hp @ {ef.ppr:.0f}, {ef.pt:.0f} Nm, limit {ef.rev_limit:.0f} ({ef.rev_source}); weakest {ef.weakest} Nm")
    check(140 <= full_hp <= 190, "full NA build (stock rods, 7800 limit) lands in a believable 140-190 hp range")
    check(ef.rev_source == "rods", "after springs+ECU, stock rods become the rev limiter")

    nofuel = Build("hoshino_kestrel_87")
    for s in ["camshaft", "valve_springs", "head", "intake_manifold", "throttle_body", "exhaust_manifold", "exhaust", "ecu", "pistons"]:
        nofuel.installed[s] = full.installed[s]
    check(hp(nofuel) < full_hp - 5, f"stock injectors/pump cap a built engine ({hp(nofuel):.0f} vs {full_hp:.0f} hp)")

    short = Build("hoshino_kestrel_87"); short.install("differential", "takuma_lsd_478")
    t_s, top_s = accel_test(short)
    print(f"  4.78 final drive: 0-100 {t_s:.1f}s, top {top_s:.0f} km/h")
    v_lim_stock = Engine(b).rev_limit / (b.stat("transmission","ratios")[-1] * 4.3) * 2*math.pi/60 * tire_radius(b) * 3.6
    v_lim_short = Engine(short).rev_limit / (short.stat("transmission","ratios")[-1] * 4.778) * 2*math.pi/60 * tire_radius(short) * 3.6
    print(f"  speed at limiter in 5th: {v_lim_stock:.0f} -> {v_lim_short:.0f} km/h")
    check(t_s < t100, "shorter final drive accelerates harder")
    check(v_lim_short < v_lim_stock, "shorter final drive reaches the limiter at a lower speed")

    print("\n== Forced induction ==")
    def turbo_build(fi="takuma_tr25_turbo", ecu=True, ic="polar_ic_fmic", fuel=True, boost=None, pistons=None):
        t = Build("hoshino_kestrel_87")
        t.install("forced_induction", fi)
        if fi != "orochi_roots_sc":
            t.install("exhaust_manifold", "sakai_turbo_manifold")
        if ic:
            t.install("intercooler", ic)
        if ecu:
            t.install("ecu", "redwire_ecu_standalone")
        if fuel:
            t.install("injectors", "vexel_inj_330"); t.install("fuel_pump", "vexel_fuelpump_190")
        if pistons:
            t.install("pistons", pistons)
        if boost is not None:
            t.tune["boost_bar"] = boost
        return t
    tb = turbo_build(); et = Engine(tb)
    print(f"  TR25 0.6 bar, FMIC, tuned: {et.pp*HP_PER_KW:.0f} hp @ {et.ppr:.0f}, {et.pt:.0f} Nm @ {et.ptr:.0f}, knock {et.kpeak:.1f}")
    check(150 <= et.pp * HP_PER_KW <= 200, "mild turbo build lands at 150-200 hp")
    check(et.torque(2500) < e.torque(2500) * 1.1, "turbo makes little extra torque before it spools (2500 rpm)")
    check(et.torque(5000) > e.torque(5000) * 1.3, "turbo makes big torque once spooled (5000 rpm)")
    check(et.torque(5000, 0.0) < et.torque(5000) * 0.8, "unspooled turbo (lag) gives much less torque")
    check(not et.detonation, "properly built turbo engine doesn't detonate")
    raw = Engine(turbo_build(ecu=False, fuel=False))
    check(raw.detonation or raw.torque(5000) < et.torque(5000), "turbo on stock ECU is lean and/or detonates")
    noic = Engine(turbo_build(ic=None, boost=1.0))
    ic = Engine(turbo_build(boost=1.0))
    print(f"  1.0 bar: knock with IC {ic.kpeak:.1f}, without {noic.kpeak:.1f}; {ic.pp*HP_PER_KW:.0f} vs {noic.pp*HP_PER_KW:.0f} hp")
    check(noic.kpeak > ic.kpeak and noic.pp < ic.pp, "intercooler lowers knock and raises power")
    hc = Engine(turbo_build(boost=1.0, pistons="kinetic_pistons_105"))
    check(hc.kpeak > KNOCK_LIMIT, f"10.5:1 pistons at 1.0 bar hit the knock limit ({hc.kpeak:.1f})")
    check(ic.pt > ic.weakest, f"1.0 bar torque ({ic.pt:.0f} Nm) exceeds stock rods ({ic.weakest} Nm)")
    sc = Engine(turbo_build(fi="orochi_roots_sc"))
    print(f"  Roots SC: {sc.pp*HP_PER_KW:.0f} hp, 2500 rpm {sc.torque(2500):.0f} Nm vs turbo {et.torque(2500):.0f} Nm")
    check(sc.torque(2500) > et.torque(2500), "supercharger has more low-rpm torque than the turbo")
    lim = Build("hoshino_kestrel_87"); lim.install("ecu", "redwire_ecu_standalone"); lim.tune["rev_limit"] = 7000
    check(Engine(lim).rev_limit == 7000, "tunable ECU honours a lower tuned rev limit")
    lim.tune["rev_limit"] = 9999
    check(Engine(lim).rev_limit == 7600, "tuned rev limit can't exceed the mechanical limit (springs)")

    print("\n== Car line-up ==")
    for vid, lo_hp, hi_hp, lo_t, hi_t in [("hoshino_mira_89", 95, 125, 8.0, 10.5), ("akira_vesper_91", 180, 225, 6.0, 8.0),
                                          ("kurogane_strada_93", 255, 305, 5.5, 7.5)]:
        cb = Build(vid)
        for sl in cb.installed: cb.installed[sl]["condition"] = 1.0
        ce = Engine(cb)
        ct, ctop = accel_test(cb)
        print(f"  {vid}: {ce.pp*HP_PER_KW:.0f} hp, {ce.pt:.0f} Nm, {cb.mass():.0f} kg, 0-100 {ct:.1f} s, top {ctop:.0f} km/h, knock {ce.kpeak:.1f}, detonation {ce.detonation}")
        check(lo_hp <= ce.pp * HP_PER_KW <= hi_hp, f"{vid} power in range")
        check(lo_t <= ct <= hi_t, f"{vid} 0-100 in range")
        check(not ce.detonation, f"{vid} factory setup doesn't detonate")
        check(ce.pt < ce.weakest, f"{vid} factory torque within internals' strength")

    print("\n== Fitment ==")
    n, bl, f = fitment(Build("hoshino_kestrel_87"))
    print(f"  stock ride frequency {f:.2f} Hz")
    check(not n and not bl, "stock car has no fitment issues")
    w = Build("hoshino_kestrel_87"); w.install("wheels", "stancelab_mesh_15x7")
    check("tyre/rim mismatch" in fitment(w)[1], "15in wheels with 14in tyres can't be mounted")
    bbk = Build("hoshino_kestrel_87"); bbk.install("rotors", "ironbridge_rotors_276")
    check("rotor clearance" in fitment(bbk)[1], "big brake kit doesn't clear 14in steel wheels")
    st = Build("hoshino_kestrel_87")
    st.install("springs", "stancelab_coilover_springs"); st.install("wheels", "kinetic_forged_15x8"); st.install("tires", "gripline_rcomp_205_50_15")
    n, bl, f = fitment(st)
    print(f"  slammed build: {n}, {f:.2f} Hz")
    check(not bl and {"stretch", "rubbing", "pogo"} <= set(n), "slammed build warns about stretch, rubbing and pogo")

    print("\nRESULT:", "ALL PASS" if not FAIL else f"{len(FAIL)} FAILED")
    sys.exit(1 if FAIL else 0)


if __name__ == "__main__":
    main()
