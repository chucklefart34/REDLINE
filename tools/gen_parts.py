#!/usr/bin/env python3
"""Generates engine-family and platform part sets into data/parts.json and the extra vehicles
into data/vehicles.json. Hand-written parts (no "gen": true flag) are left untouched.

Run after editing:  python3 tools/gen_parts.py && python3 tools/validate_sim.py
"""
import json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PARTS = os.path.join(ROOT, "data/parts.json")
VEH = os.path.join(ROOT, "data/vehicles.json")

ALL_PLATFORMS = ["kestrel", "mira", "vesper", "strada"]


def P(pid, slot, name, brand, price, weight, quality, fits, stats, info):
    return {"id": pid, "slot": slot, "name": name, "brand": brand, "price": price, "weight": weight,
            "quality": quality, "fits": fits, "stats": stats, "info": info, "gen": True}


def engine_family(fam, label, brand, disp, cyl, s):
    """s: dict of stock numbers. Returns stock part ids by slot, plus a list of parts (stock + upgrades)."""
    f = [fam]
    k = s["k"]  # price scale
    parts = [
        P(f"{fam}_block_oem", "block", f"{label} block", brand, int(1200 * k), s["block_w"], 2, f,
          {"displacement_l": disp, "cylinders": cyl, "strength_nm": s["block_str"]}, "Engine block: sets displacement and the torque the bottom end can survive."),
        P(f"{fam}_crank_oem", "crankshaft", f"{label} crankshaft", brand, int(450 * k), 16 if cyl == 4 else 22, 2, f,
          {"rpm_limit": 8000, "strength_nm": s["crank_str"], "inertia": 0.045 if cyl == 4 else 0.06}, "Stock forged-steel crank."),
        P(f"{fam}_rods_oem", "rods", f"{label} connecting rods", brand, int(320 * k), 0.65 * cyl, 2, f,
          {"rpm_limit": s["rod_rpm"], "strength_nm": s["rod_str"]}, "Factory rods: the first thing to go when torque climbs."),
        P(f"{fam}_rods_forged", "rods", "Forged H-beam rods", "kinetic", int(900 * k), 0.55 * cyl, 4, f,
          {"rpm_limit": s["rod_rpm"] + 1400, "strength_nm": int(s["rod_str"] * 1.7)}, "Much stronger rods for big boost and high rpm."),
        P(f"{fam}_pistons_oem", "pistons", f"{label} cast pistons {s['cr']}:1", brand, int(280 * k), 0.5 * cyl, 2, f,
          {"compression": s["cr"], "strength_nm": s["pis_str"], "rpm_limit": 8200}, "Low compression for boost."),
        P(f"{fam}_pistons_forged", "pistons", f"Forged pistons {s['cr']}:1", "kinetic", int(850 * k), 0.45 * cyl, 4, f,
          {"compression": s["cr"], "strength_nm": int(s["pis_str"] * 1.6), "rpm_limit": 9300}, "Same compression, far stronger crowns and ring lands."),
        P(f"{fam}_head_oem", "head", f"{label} DOHC head", brand, int(800 * k), 20 if cyl == 4 else 28, 2, f,
          {"airflow_hp": s["head"]}, "The ports and valves decide how much air the engine breathes."),
        P(f"{fam}_head_ported", "head", "Ported & polished head", "sakai", int(1500 * k), 20 if cyl == 4 else 28, 4, f,
          {"airflow_hp": int(s["head"] * 1.25)}, "Reshaped ports flow more air."),
        P(f"{fam}_cam_oem", "camshaft", f"{label} stock cams", brand, int(320 * k), 4, 2, f,
          {"profile": 0.5, "rpm_limit": 7800}, "Mild cams for a broad torque curve."),
        P(f"{fam}_cam_264", "camshaft", "Orochi 264° cams", "orochi", int(700 * k), 4, 3, f,
          {"profile": 0.65, "rpm_limit": 8500}, "More top end, slightly softer low end."),
        P(f"{fam}_springs_oem", "valve_springs", "Stock valve springs", brand, 110, 1.0, 2, f,
          {"rpm_limit": s["spring_rpm"]}, "Too weak and the valves float at high rpm."),
        P(f"{fam}_springs_up", "valve_springs", "Uprated valve springs", "orochi", 300, 1.1, 4, f,
          {"rpm_limit": s["spring_rpm"] + 1100}, "Stiffer springs keep valves under control."),
        P(f"{fam}_timing_oem", "timing", "Timing belt kit", brand, 160, 1.2, 2, f,
          {"rpm_limit": 8600}, "Interference engine: if the belt snaps, valves hit pistons."),
        P(f"{fam}_intake_oem", "intake_manifold", "Stock intake manifold", brand, 280, 6, 2, f,
          {"airflow_hp": s["intake"], "profile_shift": 0.0}, "Tuned runners for mid-range."),
        P(f"{fam}_intake_race", "intake_manifold", "Sakai cast plenum", "sakai", 650, 5, 3, f,
          {"airflow_hp": int(s["intake"] * 1.25), "profile_shift": 0.05}, "Bigger plenum, shorter runners, more top end."),
        P(f"{fam}_tb_oem", "throttle_body", "Stock throttle body", brand, 150, 1.2, 2, f,
          {"airflow_hp": s["tb"]}, "The valve your accelerator opens."),
        P(f"{fam}_tb_big", "throttle_body", "Big-bore throttle body", "sakai", 330, 1.3, 3, f,
          {"airflow_hp": int(s["tb"] * 1.25)}, "Less restriction for built engines."),
        P(f"{fam}_inj_oem", "injectors", f"Stock injectors {s['inj']} cc", brand, 220, 0.5, 2, f,
          {"cc_min": s["inj"]}, "Must match the ECU calibration."),
        P(f"{fam}_inj_550", "injectors", "Vexel 550 cc injectors", "vexel", 480, 0.5, 3, f,
          {"cc_min": 550}, "Fuel for serious boost. Needs a tunable ECU."),
        P(f"{fam}_exhmani_oem", "exhaust_manifold", "Factory turbo manifold", brand, 300, 10, 2, f,
          {"airflow_hp": s["exhmani"], "turbo_flange": 1}, "Cast manifold feeding the turbo."),
        P(f"{fam}_exhmani_tubular", "exhaust_manifold", "Tubular turbo manifold", "sakai", 900, 7, 4, f,
          {"airflow_hp": int(s["exhmani"] * 1.3), "turbo_flange": 1}, "Equal-length tubular manifold: faster spool, more flow."),
        P(f"{fam}_ecu_oem", "ecu", "Factory turbo ECU", brand, 400, 1.5, 2, f,
          {"rev_limit": s["ecu_rev"], "calibrated_cc": s["inj"], "tunable": 0, "boost_aware": 1},
          "Knows about boost and has knock control, but nothing is adjustable."),
        P(f"{fam}_waterpump_oem", "water_pump", "Stock water pump", brand, 120, 2.5, 2, f, {"flow": 1.0}, "Circulates coolant."),
        P(f"{fam}_oilpump_oem", "oil_pump", "Stock oil pump", brand, 140, 2.5, 2, f, {"rpm_limit": 8200}, "Feeds the bearings."),
        P(f"{fam}_flywheel_oem", "flywheel", "Stock flywheel", brand, 180, 9.0 if cyl == 6 else 8.0, 2, f, {"inertia": 0.14 if cyl == 6 else 0.12}, "Smooth idle, easy launches."),
        P(f"{fam}_flywheel_light", "flywheel", "Chromoly flywheel", "kinetic", 420, 5.0, 4, f, {"inertia": 0.075}, "Revs faster; launches are trickier."),
        P(f"{fam}_turbo_oem", "forced_induction", s["turbo_name"], brand, int(1800 * k), 14 if cyl == 4 else 22, 2, f,
          {"type": 1, "max_boost": s["tmax"], "default_boost": s["tdef"], "spool_start": s["t0"], "spool_full": s["t1"], "compressor_hp": s["tcomp"], "lag": s["tlag"], "needs_turbo_manifold": 1},
          "Factory turbo setup."),
        P(f"{fam}_turbo_big", "forced_induction", "Takuma big single turbo", "takuma", int(3600 * k), 18, 4, f,
          {"type": 1, "max_boost": 1.5, "default_boost": 0.8, "spool_start": s["t0"] + 800, "spool_full": s["t1"] + 1300, "compressor_hp": int(s["tcomp"] * 1.6), "lag": s["tlag"] + 0.5, "needs_turbo_manifold": 1},
          "Huge top end, more lag. Plan the fuel system and internals around it."),
    ]
    stock = {p["slot"]: p["id"] for p in parts if p["id"].endswith("_oem")}
    return parts, stock


def platform(plat, label, s):
    f = [plat]
    parts = [
        P(f"{plat}_exhaust_oem", "exhaust", f"{label} exhaust", "hoshino" if plat in ("kestrel", "mira") else s["brand"], 280, 16, 2, f,
          {"airflow_hp": s["exhaust"]}, "Quiet and restrictive."),
        P(f"{plat}_radiator_oem", "radiator", f"{label} radiator", s["brand"], 220, 7, 2, f, {"cooling_kw": s["rad"]}, "Rejects engine heat."),
        P(f"{plat}_mounts_oem", "engine_mounts", "Rubber engine mounts", s["brand"], 100, 4, 2, f, {"stiffness": 0.4}, "Isolate vibration."),
        P(f"{plat}_trans_oem", "transmission", f"{label} 5-speed manual", s["brand"], 900, s["trans_w"], 2, f,
          {"type": 0, "ratios": s["ratios"], "reverse": 3.4, "torque_limit": s["trans_tq"], "shift_time": 0.28}, "Factory gearbox."),
        P(f"{plat}_clutch_oem", "clutch", "Factory clutch", s["brand"], 220, 6.5, 2, f, {"capacity_nm": s["clutch"]}, "Smooth engagement."),
        P(f"{plat}_diff_oem", "differential", s["diff_name"], s["brand"], 500, 26, 2, f,
          {"final_drive": s["fd"], "lsd_lock": s["lsd"]}, "Factory differential."),
        P(f"{plat}_springs_oem", "springs", "Stock springs", s["brand"], 150, 10, 2, f,
          {"rate_front": s["sf"], "rate_rear": s["sr"], "drop_mm": 0, "travel_mm": 130}, "Comfort-biased springs."),
        P(f"{plat}_dampers_oem", "dampers", "Stock dampers", s["brand"], 200, 12, 2, f,
          {"zeta_bump": 0.24, "zeta_rebound": 0.38}, "Factory dampers."),
        P(f"{plat}_pads_oem", "brake_pads", "Factory pads", s["brand"], 80, 2, 2, f, {"mu": 0.38, "fade_c": 380}, "Fade when hot."),
        P(f"{plat}_rotors_oem", "rotors", f"Factory {s['rotor']} mm rotors", s["brand"], 180, 26, 2, f,
          {"diameter_mm": s["rotor"], "min_wheel_in": s["rim"] - 1}, "Brake torque = clamp force x friction x radius."),
        P(f"{plat}_sway_oem", "sway_bars", "Factory anti-roll bars", s["brand"], 120, 6, 2, f,
          {"front": s["arb_f"], "rear": s["arb_r"]}, "Resist body roll by linking left and right suspension."),
    ]
    stock = {p["slot"]: p["id"] for p in parts}
    return parts, stock


UNIVERSAL = [
    P("stancelab_sway_adj", "sway_bars", "Stance Lab adjustable anti-roll bars", "stancelab", 420, 7, 3, [],
      {"front": 32, "rear": 26}, "Stiffer bars: flatter cornering. Front-heavy bias = understeer, rear = oversteer."),
    P("hoshino_tyre_205_60_15", "tires", "205/60 R15 touring", "hoshino", 360, 36, 2, [],
      {"width_mm": 205, "aspect": 60, "rim_in": 15, "grip": 0.94, "temp_opt": 70}, "Hard-wearing factory tyre."),
    P("hoshino_tyre_215_55_16", "tires", "215/55 R16 touring", "hoshino", 440, 40, 2, [],
      {"width_mm": 215, "aspect": 55, "rim_in": 16, "grip": 0.96, "temp_opt": 70}, "Factory tyre for big sedans."),
    P("gripline_sport_225_45_16", "tires", "Gripline Sport 225/45 R16", "gripline", 620, 40, 3, [],
      {"width_mm": 225, "aspect": 45, "rim_in": 16, "grip": 1.05, "temp_opt": 80}, "Sticky street tyre."),
    P("gripline_rcomp_235_45_16", "tires", "Gripline R-Comp 235/45 R16", "gripline", 900, 42, 4, [],
      {"width_mm": 235, "aspect": 45, "rim_in": 16, "grip": 1.2, "temp_opt": 92}, "Semi-slick: needs heat, wears fast."),
    P("akira_alloy_15x65", "wheels", "Akira 15x6.5 ET40 alloys", "hoshino", 520, 30, 2, [],
      {"diameter_in": 15, "width_in": 6.5, "offset_mm": 40, "style": 1}, "Factory alloys."),
    P("kurogane_alloy_16x7", "wheels", "Kurogane 16x7 ET40 alloys", "hoshino", 680, 34, 2, [],
      {"diameter_in": 16, "width_in": 7.0, "offset_mm": 40, "style": 2}, "Factory alloys."),
    P("stancelab_mesh_16x8", "wheels", "Stance Lab Mesh 16x8 ET20", "stancelab", 900, 31, 3, [],
      {"diameter_in": 16, "width_in": 8.0, "offset_mm": 20, "style": 1}, "Classic mesh, aggressive offset."),
    P("kinetic_forged_16x9", "wheels", "Kinetic Forged 16x9 ET5 deep dish", "kinetic", 2100, 26, 5, [],
      {"diameter_in": 16, "width_in": 9.0, "offset_mm": 5, "style": 2}, "Deep-dish forged. Maximum stance, maximum poke."),
    P("ironbridge_rotors_300", "rotors", "Ironbridge 300 mm big brake kit", "ironbridge", 1250, 28, 4, [],
      {"diameter_mm": 300, "min_wheel_in": 16}, "Big rotors, 4-pot calipers. Needs 16-inch wheels."),
    P("takuma_trans_6sp", "transmission", "Takuma 6-speed dog box", "takuma", 4200, 34, 5, [],
      {"type": 0, "ratios": [3.2, 2.2, 1.65, 1.3, 1.07, 0.9], "reverse": 3.2, "torque_limit": 650, "shift_time": 0.16, "adjustable": 1},
      "Close ratios, very fast shifts, handles huge torque."),
]

VEHICLES = [
    dict(id="hoshino_mira_89", name="Hoshino Mira SR", year=1989, platform="mira", engine_family="hk16", layout="FF",
         chassis_mass=540, wheelbase=2.43, track_front=1.43, track_rear=1.42, front_weight_fraction=0.62, cg_height=0.5,
         drag_cd=0.34, frontal_area=1.85, fender_clearance_mm=45, stock_offset_mm=35, max_steer_deg=33,
         body_color=[0.7, 0.08, 0.06], price=7500, tier=0,
         description="Featherweight front-drive hot hatch. Twin-cam 1.6, eager and nimble, but it pushes wide when you're greedy.",
         body={"style": "hatch", "L": 1.98, "W": 0.82, "cowl": 0.72, "roof_f": 0.15, "roof_r": -1.15, "glass_r": -1.86,
               "roof_h": 1.34, "belt_f": 0.82, "belt_r": 0.86, "nose_h": 0.66, "deck_h": 0.95, "tail_h": 0.95,
               "headlights": "slim", "taillights": "split", "engine": "transverse"}),
    dict(id="akira_vesper_91", name="Akira Vesper RS Turbo", year=1991, platform="vesper", engine_family="ak20", layout="FR",
         chassis_mass=690, wheelbase=2.475, track_front=1.465, track_rear=1.465, front_weight_fraction=0.55, cg_height=0.48,
         drag_cd=0.33, frontal_area=1.9, fender_clearance_mm=48, stock_offset_mm=40, max_steer_deg=34,
         body_color=[0.1, 0.1, 0.11], price=16500, tier=1,
         description="Pop-up headlights, a long fastback and a turbo 2.0. The tuner's favourite: light, rear-drive, hugely upgradable.",
         body={"style": "fastback", "L": 2.25, "W": 0.85, "cowl": 0.52, "roof_f": -0.08, "roof_r": -0.66, "glass_r": -1.78,
               "roof_h": 1.27, "belt_f": 0.77, "belt_r": 0.83, "nose_h": 0.6, "deck_h": 0.86, "tail_h": 0.84,
               "headlights": "popup", "taillights": "bar", "engine": "inline"}),
    dict(id="kurogane_strada_93", name="Kurogane Strada GT-T", year=1993, platform="strada", engine_family="kg25", layout="FR",
         chassis_mass=920, wheelbase=2.72, track_front=1.48, track_rear=1.49, front_weight_fraction=0.54, cg_height=0.5,
         drag_cd=0.32, frontal_area=2.05, fender_clearance_mm=50, stock_offset_mm=40, max_steer_deg=34,
         body_color=[0.55, 0.57, 0.6], price=29000, tier=2,
         description="A four-door with a twin-turbo straight six. Heavy, stable, and absurdly strong once you open up the boost.",
         body={"style": "sedan", "L": 2.4, "W": 0.875, "cowl": 0.82, "roof_f": 0.25, "roof_r": -0.98, "glass_r": -1.48,
               "roof_h": 1.38, "belt_f": 0.84, "belt_r": 0.88, "nose_h": 0.7, "deck_h": 0.93, "tail_h": 0.88,
               "headlights": "quad", "taillights": "bar", "engine": "inline"}),
]


# Late-career parts: bigger turbo kits per engine, fuel to match, and rain tyres.
BIG_KITS = [
    P("hk16_turbo_tr32", "forced_induction", "Takuma TR32 big turbo kit", "takuma", 4200, 17, 5, ["hk16"],
      {"type": 1, "max_boost": 1.8, "default_boost": 0.9, "spool_start": 3900, "spool_full": 5800, "compressor_hp": 430, "lag": 1.7, "needs_turbo_manifold": 1},
      "Enormous for a 1.6: nothing below 4,000 rpm, then everything. Needs 550 cc injectors, forged internals and a tunable ECU."),
    P("hk16_inj_550", "injectors", "Vexel 550 cc injectors", "vexel", 480, 0.5, 3, ["hk16"],
      {"cc_min": 550}, "Fuel for serious boost. Needs a tunable ECU."),
    P("ak20_turbo_bb", "forced_induction", "Takuma ball-bearing T25 turbo", "takuma", 2600, 13, 4, ["ak20"],
      {"type": 1, "max_boost": 1.1, "default_boost": 0.7, "spool_start": 2100, "spool_full": 3200, "compressor_hp": 290, "lag": 0.5, "needs_turbo_manifold": 1},
      "Same size as stock, ball bearings: spools 500 rpm sooner and answers the throttle faster."),
    P("kg25_turbo_single", "forced_induction", "Takuma TR45 single-turbo conversion", "takuma", 6200, 24, 5, ["kg25"],
      {"type": 1, "max_boost": 1.7, "default_boost": 0.9, "spool_start": 3900, "spool_full": 5600, "compressor_hp": 780, "lag": 1.6, "needs_turbo_manifold": 1},
      "One huge turbo instead of two small ones. 600+ hp potential, a dead zone below 4,000 rpm. Built bottom end strongly advised."),
    P("gripline_aqua_195_55_15", "tires", "Gripline Aqua 195/55 R15", "gripline", 560, 37, 3, [],
      {"width_mm": 195, "aspect": 55, "rim_in": 15, "grip": 0.97, "temp_opt": 62, "wet": 0.95},
      "Rain tyre: deep grooves clear water, so it barely notices a wet road. Soft: overheats and wears fast in the dry."),
    P("gripline_aqua_215_45_16", "tires", "Gripline Aqua 215/45 R16", "gripline", 680, 39, 3, [],
      {"width_mm": 215, "aspect": 45, "rim_in": 16, "grip": 0.99, "temp_opt": 62, "wet": 0.95},
      "Rain tyre: deep grooves clear water, so it barely notices a wet road. Soft: overheats and wears fast in the dry."),
]


def main():
    data = json.load(open(PARTS))
    data["brands"]["akira"] = {"name": "Akira Motors", "kind": "OEM"}
    data["brands"]["kurogane"] = {"name": "Kurogane", "kind": "OEM"}
    data["parts"] = [p for p in data["parts"] if not p.get("gen")]
    hand = {p["id"]: p for p in data["parts"]}
    gen = []
    ak, ak_stock = engine_family("ak20", "AK20T 2.0", "akira", 1.998, 4, dict(
        k=1.2, block_w=110, block_str=330, crank_str=420, rod_rpm=7700, rod_str=300, cr=8.5, pis_str=320, head=190,
        spring_rpm=7500, intake=210, tb=220, inj=370, exhmani=200, ecu_rev=7200, turbo_name="Factory T25-type turbo",
        tmax=0.85, tdef=0.55, t0=2500, t1=3700, tcomp=250, tlag=0.8))
    kg, kg_stock = engine_family("kg25", "KG25DET 2.5 I6", "kurogane", 2.498, 6, dict(
        k=1.5, block_w=150, block_str=450, crank_str=560, rod_rpm=7500, rod_str=400, cr=8.5, pis_str=420, head=280,
        spring_rpm=7400, intake=300, tb=320, inj=370, exhmani=290, ecu_rev=7000, turbo_name="Factory twin turbos",
        tmax=0.95, tdef=0.6, t0=2600, t1=3900, tcomp=380, tlag=0.7))
    gen += ak + kg
    mira, mira_stock = platform("mira", "Mira", dict(brand="hoshino", exhaust=125, rad=72, trans_w=28,
        ratios=[3.17, 1.904, 1.31, 0.969, 0.815], trans_tq=220, clutch=190, diff_name="Open differential 4.31", fd=4.31, lsd=0.0,
        sf=26, sr=21, rotor=240, rim=14, arb_f=18, arb_r=10))
    ves, ves_stock = platform("vesper", "Vesper", dict(brand="akira", exhaust=200, rad=100, trans_w=32,
        ratios=[3.321, 1.902, 1.308, 1.0, 0.759], trans_tq=360, clutch=320, diff_name="Viscous LSD 4.08", fd=4.08, lsd=0.3,
        sf=34, sr=30, rotor=270, rim=15, arb_f=22, arb_r=16))
    stra, stra_stock = platform("strada", "Strada", dict(brand="kurogane", exhaust=290, rad=130, trans_w=38,
        ratios=[3.321, 1.902, 1.308, 1.0, 0.752], trans_tq=480, clutch=440, diff_name="Viscous LSD 3.92", fd=3.92, lsd=0.35,
        sf=40, sr=36, rotor=296, rim=16, arb_f=26, arb_r=18))
    kes, kes_stock = platform("kestrel", "Kestrel", dict(brand="hoshino", exhaust=122, rad=75, trans_w=30,
        ratios=[3.587, 2.022, 1.384, 1.0, 0.861], trans_tq=220, clutch=180, diff_name="-", fd=4.3, lsd=0.0,
        sf=24, sr=20, rotor=242, rim=14, arb_f=16, arb_r=8))
    gen += mira + ves + stra + [p for p in kes if p["slot"] == "sway_bars"] + UNIVERSAL + BIG_KITS
    # Upgrades that physically fit every platform.
    for pid in ["takuma_catback_225", "polar_radiator_2row", "stancelab_lowering_springs", "stancelab_coilover_springs",
                "stancelab_dampers_sport", "ironbridge_pads_sport", "takuma_clutch_stage2", "polar_ic_small", "polar_ic_fmic",
                "takuma_lsd_430", "takuma_lsd_478", "kestrel_diff_open_adjustable", "takuma_t50_closeratio", "kestrel_mounts_oem"]:
        if pid in hand and pid not in ("kestrel_mounts_oem",):
            hand[pid]["fits"] = []
    for pid in ["ironbridge_rotors_276"]:
        hand[pid]["fits"] = []
    for p in hand.values():
        if p["slot"] == "brake_pads" and "fade_c" not in p["stats"]:
            p["stats"]["fade_c"] = 550 if p["stats"]["mu"] > 0.4 else 350
        if p["slot"] == "tires" and "temp_opt" not in p["stats"]:
            p["stats"]["temp_opt"] = 92 if p["stats"]["grip"] > 1.1 else (80 if p["stats"]["grip"] > 1.0 else 70)
    data["parts"] = list(hand.values()) + gen
    json.dump(data, open(PARTS, "w"), indent=1)

    v = json.load(open(VEH))
    v["vehicles"] = [x for x in v["vehicles"] if x["id"] == "hoshino_kestrel_87"]
    kestrel = v["vehicles"][0]
    if "sway_bars" not in kestrel["slots"]:
        kestrel["slots"].insert(kestrel["slots"].index("dampers") + 1, "sway_bars")
    kestrel["starting_parts"]["sway_bars"] = {"id": "kestrel_sway_oem", "condition": 0.8}
    kestrel["tier"] = 0
    kestrel["body"] = {"style": "notch", "L": 2.22, "W": 0.845, "cowl": 0.62, "roof_f": 0.0, "roof_r": -0.72, "glass_r": -1.3,
                       "roof_h": 1.275, "belt_f": 0.79, "belt_r": 0.84, "nose_h": 0.64, "deck_h": 0.885, "tail_h": 0.81,
                       "headlights": "slim", "taillights": "bar", "engine": "inline"}
    slots = kestrel["slots"]
    hk = {s: kestrel["starting_parts"][s]["id"] for s in kestrel["starting_parts"]}
    for veh in VEHICLES:
        sp = {}
        fam_stock = {"ak20": ak_stock, "kg25": kg_stock}.get(veh["engine_family"])
        plat_stock = {"mira": mira_stock, "vesper": ves_stock, "strada": stra_stock}[veh["platform"]]
        for s in slots:
            pid = None
            if fam_stock and s in fam_stock:
                pid = fam_stock[s]
            elif s in plat_stock:
                pid = plat_stock[s]
            elif s in ("fuel_pump",):
                pid = "vexel_fuelpump_190" if fam_stock else "hk16_fuelpump_oem"
            else:
                pid = hk.get(s)
            sp[s] = {"id": pid, "condition": 0.95}
        if veh["engine_family"] == "ak20":
            sp["intercooler"] = {"id": "polar_ic_small", "condition": 0.95}
            sp["tires"]["id"] = "hoshino_tyre_205_60_15"
            sp["wheels"]["id"] = "akira_alloy_15x65"
        if veh["engine_family"] == "kg25":
            sp["intercooler"] = {"id": "polar_ic_fmic", "condition": 0.95}
            sp["tires"]["id"] = "hoshino_tyre_215_55_16"
            sp["wheels"]["id"] = "kurogane_alloy_16x7"
        sp = {k: e for k, e in sp.items() if e and e.get("id")}
        if "forced_induction" not in sp and fam_stock:
            sp["forced_induction"] = {"id": fam_stock["forced_induction"], "condition": 0.95}
        veh["slots"] = slots
        veh["optional_slots"] = ["forced_induction", "intercooler"]
        veh["starting_parts"] = sp
        v["vehicles"].append(veh)
    json.dump(v, open(VEH, "w"), indent=1)
    print("parts:", len(data["parts"]), "vehicles:", [x["id"] for x in v["vehicles"]])


if __name__ == "__main__":
    main()
