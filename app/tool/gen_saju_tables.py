"""사주 계산에 쓰는 표와 검증용 기준 자료를 만든다 (개발할 때만 돌린다).

만드는 것
  lib/features/saju/data/solar_terms_table.dart  12절(節)의 시각, 1899~2101년
  lib/features/saju/data/lunar_table.dart        한국 음력 달력, 1899~2049년
  test/fixtures/saju_reference.json              다른 구현으로 낸 기준 답

출처
  절기 시각   PyEphem(VSOP87)으로 태양의 겉보기 황경을 구해 근을 찾는다.
              lunar_python(寿星天文历 계열)의 절기 시각과 견줘 차이를 출력한다.
  음력        korean_lunar_calendar (한국천문연구원 음양력 자료 기반, MIT)
  팔자·대운   lunar_python (MIT). 베이징 시각 기준이라, 시간대를 따로 받는 핵심 계산을 검증한다.
  법정시      tzdata 의 Asia/Seoul

실행
  pip install ephem lunar_python korean_lunar_calendar tzdata
  python tool/gen_saju_tables.py        (app 폴더에서)
"""

import datetime as dt
import json
import math
import os
import random
import sys
import zoneinfo

import ephem
from korean_lunar_calendar import KoreanLunarCalendar
from lunar_python import EightChar, Solar

APP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EPOCH = dt.datetime(1970, 1, 1)

FIRST_YEAR, LAST_YEAR = 1899, 2101
# 달력의 1월부터 12월까지, 그 달에 드는 절(節)과 태양 황경
JEOL = [
    ("소한", 285), ("입춘", 315), ("경칩", 345), ("청명", 15),
    ("입하", 45), ("망종", 75), ("소서", 105), ("입추", 135),
    ("백로", 165), ("한로", 195), ("입동", 225), ("대설", 255),
]
JEOL_HANJA = ["小寒", "立春", "惊蛰", "清明", "立夏", "芒种",
              "小暑", "立秋", "白露", "寒露", "立冬", "大雪"]


# ── 절기 ──────────────────────────────────────────────────────────

def sun_apparent_lon(d):
    """태양의 겉보기 황경(도). d 는 ephem.Date (UTC)."""
    s = ephem.Sun()
    s.compute(d, epoch=d)
    ra, dec = float(s.g_ra), float(s.g_dec)  # 겉보기 지심 좌표 (그날의 참 적도·분점)
    # 참 황도 경사 = 평균 경사 + 장동
    t = (ephem.julian_date(d) - 2451545.0) / 36525.0
    eps0 = 23.4392911 - 0.0130042 * t - 1.64e-7 * t * t + 5.04e-7 * t ** 3
    om = math.radians(125.04452 - 1934.136261 * t)
    ls = math.radians(280.4665 + 36000.7698 * t)
    lm = math.radians(218.3165 + 481267.8813 * t)
    deps = (9.20 * math.cos(om) + 0.57 * math.cos(2 * ls)
            + 0.10 * math.cos(2 * lm) - 0.09 * math.cos(2 * om)) / 3600.0
    eps = math.radians(eps0 + deps)
    lon = math.atan2(math.sin(ra) * math.cos(eps) + math.tan(dec) * math.sin(eps),
                     math.cos(ra))
    return math.degrees(lon) % 360.0


def find_term(year, month, target):
    """그 해 그 달에 태양 황경이 target 도가 되는 시각 (UTC datetime)."""
    lo = ephem.Date(dt.datetime(year, month, 1))
    hi = ephem.Date(dt.datetime(year, month, 14))

    def f(d):
        return (sun_apparent_lon(d) - target + 180.0) % 360.0 - 180.0

    assert f(lo) < 0 < f(hi), (year, month, f(lo), f(hi))
    for _ in range(60):
        mid = ephem.Date((lo + hi) / 2)
        if f(mid) < 0:
            lo = mid
        else:
            hi = mid
    return ephem.Date((lo + hi) / 2).datetime()


def lunar_python_terms(year):
    """lunar_python 의 절기 시각 (UTC datetime), 달력 월 → 시각."""
    out = {}
    for probe in (Solar.fromYmd(year, 3, 1), Solar.fromYmd(year, 12, 20)):
        table = probe.getLunar().getJieQiTable()
        for name, s in table.items():
            if s.getYear() != year:
                continue
            # 이름이 영문으로 된 중복 항목(DA_XUE 등)도 같은 시각이다
            hanja = {"XIAO_HAN": "小寒", "LI_CHUN": "立春", "JING_ZHE": "惊蛰",
                     "DA_XUE": "大雪"}.get(name, name)
            if hanja in JEOL_HANJA and JEOL_HANJA.index(hanja) + 1 == s.getMonth():
                local = dt.datetime(s.getYear(), s.getMonth(), s.getDay(),
                                    s.getHour(), s.getMinute(), s.getSecond())
                out[s.getMonth()] = local - dt.timedelta(hours=8)
    return out


def build_terms():
    minutes = []
    worst = (0.0, None)
    for y in range(FIRST_YEAR, LAST_YEAR + 1):
        ref = lunar_python_terms(y)
        for m, (name, lon) in enumerate(JEOL, start=1):
            t = find_term(y, m, lon)
            minutes.append(round((t - EPOCH).total_seconds() / 60.0))
            if m in ref:
                diff = abs((t - ref[m]).total_seconds())
                if diff > worst[0]:
                    worst = (diff, (y, name, t, ref[m]))
    print(f"절기: {len(minutes)}개, lunar_python 과의 최대 차이 {worst[0]:.0f}초 {worst[1]}")
    return minutes


# ── 음력 ──────────────────────────────────────────────────────────

LUNAR_FIRST, LUNAR_LAST = 1899, 2049


def build_lunar():
    """음력 해마다: 설날의 양력 날짜, 윤달, 달의 크기.

    묶음 = (설날이 양력 1월 1일에서 며칠 뒤인지) | 윤달 << 6 | 큰달 비트 << 10
    큰달 비트의 i번째 = 그 해의 i번째 달(윤달 포함, 순서대로)이 30일이면 1.
    """
    cal = KoreanLunarCalendar()
    months = {}  # 음력 해 → [(월, 윤달 여부, 첫날 양력, 날 수)]
    d = dt.date(LUNAR_FIRST, 1, 1)
    # 마지막 음력 해의 섣달은 다음 양력 해로 넘어가므로 한 해 더 훑는다
    end = dt.date(LUNAR_LAST + 1, 12, 31)
    while d <= end:
        cal.setSolarDate(d.year, d.month, d.day)
        key = (cal.lunarMonth, bool(cal.isIntercalation))
        seq = months.setdefault(cal.lunarYear, [])
        if not seq or seq[-1][0] != key:
            seq.append([key, d, 0, cal.lunarDay])
        seq[-1][2] += 1
        d += dt.timedelta(days=1)

    packed = []
    for y in range(LUNAR_FIRST, LUNAR_LAST + 1):
        seq = months[y]
        assert seq[0][0] == (1, False) and seq[0][3] == 1, (y, seq[0])
        new_year = seq[0][1]
        offset = (new_year - dt.date(y, 1, 1)).days
        assert 0 <= offset < 64, (y, offset)
        leap = 0
        bits = 0
        for i, (key, first, days, _) in enumerate(seq):
            if key[1]:
                leap = key[0]
            assert days in (29, 30), (y, key, days)
            if days == 30:
                bits |= 1 << i
        assert len(seq) == (13 if leap else 12), (y, len(seq), leap)
        packed.append(offset | (leap << 6) | (bits << 10))
    print(f"음력: {len(packed)}년 ({LUNAR_FIRST}~{LUNAR_LAST})")
    return packed


# ── 기준 답 ───────────────────────────────────────────────────────

def build_reference(rng):
    ref = {}

    # 1) 팔자·대운: lunar_python (베이징 시각, 보정 없음)
    charts = []
    for i in range(400):
        y = rng.randint(1900, 2099)
        m = rng.randint(1, 12)
        d = rng.randint(1, 28)
        # 자시(23시대)와 자정 무렵을 넉넉히 넣는다
        h = rng.choice([23, 0, 23, 0] + list(range(24)))
        mi = rng.randint(0, 59)
        solar = Solar.fromYmdHms(y, m, d, h, mi, 0)
        lunar = solar.getLunar()
        row = {"t": [y, m, d, h, mi]}
        for sect in (1, 2):
            ec = EightChar.fromLunar(lunar)
            ec.setSect(sect)
            row[f"sect{sect}"] = [ec.getYear(), ec.getMonth(), ec.getDay(), ec.getTime()]
        ec = EightChar.fromLunar(lunar)
        ec.setSect(1)
        for gender, key in ((1, "male"), (0, "female")):
            yun = ec.getYun(gender, 2)  # 분 단위로 셈 (3일 = 1년)
            start = yun.getStartSolar()
            row[key] = {
                "forward": yun.isForward(),
                "start": [start.getYear(), start.getMonth(), start.getDay()],
                "daeun": [x.getGanZhi() for x in yun.getDaYun()[1:9]],
            }
        charts.append(row)
    ref["charts"] = charts

    # 2) 한국 음력 ↔ 양력: korean_lunar_calendar
    cal = KoreanLunarCalendar()
    lunar_rows = []
    known = [(2024, 2, 10), (2025, 1, 29), (2026, 2, 17), (2024, 9, 17), (2025, 10, 6),
             (2023, 3, 22), (2025, 7, 25), (2020, 5, 23), (1900, 1, 1), (1900, 1, 31),
             (2049, 12, 31), (1984, 2, 2), (2000, 1, 1)]
    picks = list(known)
    for _ in range(300):
        day = dt.date(1899, 1, 1) + dt.timedelta(days=rng.randint(400, 55000))
        if day.year <= LUNAR_LAST:
            picks.append((day.year, day.month, day.day))
    for (y, m, d) in picks:
        cal.setSolarDate(y, m, d)
        lunar_rows.append([y, m, d, cal.lunarYear, cal.lunarMonth, cal.lunarDay,
                           1 if cal.isIntercalation else 0])
    ref["lunar"] = lunar_rows

    # 3) 한국 법정시: tzdata Asia/Seoul. 벽시계 시각 → UTC 와의 차이(분)
    seoul = zoneinfo.ZoneInfo("Asia/Seoul")
    tz_rows = []
    eras = [(1900, 2030)] * 2 + [(1908, 1912), (1948, 1951), (1954, 1961), (1987, 1988)]
    for _ in range(600):
        a, b = rng.choice(eras)
        wall = dt.datetime(rng.randint(a, b), rng.randint(1, 12), rng.randint(1, 28),
                           rng.randint(0, 23), rng.randint(0, 59))
        aware = wall.replace(tzinfo=seoul)
        # 서머타임이 시작되는 날의 없는 시각은 건너뛴다
        back = aware.astimezone(dt.timezone.utc).astimezone(seoul).replace(tzinfo=None)
        if back != wall:
            continue
        off = aware.utcoffset()
        dst = aware.dst() or dt.timedelta(0)
        tz_rows.append([wall.year, wall.month, wall.day, wall.hour, wall.minute,
                        round(off.total_seconds() / 60), round(dst.total_seconds() / 60)])
    ref["koreaTime"] = tz_rows
    return ref


def dump_seoul_transitions():
    """Asia/Seoul 의 UTC 차이가 바뀌는 때를 찍는다 (korea_time.dart 의 표를 확인하는 용도)."""
    seoul = zoneinfo.ZoneInfo("Asia/Seoul")
    t = dt.datetime(1899, 12, 31, 12, tzinfo=dt.timezone.utc)
    end = dt.datetime(2030, 1, 1, tzinfo=dt.timezone.utc)
    step = dt.timedelta(minutes=30)
    prev = None
    while t < end:
        local = t.astimezone(seoul)
        cur = (local.utcoffset(), local.dst())
        if prev is not None and cur != prev:
            print(f"  UTC {t:%Y-%m-%d %H:%M}  → +{cur[0]}  (dst {cur[1]})")
        prev = cur
        t += step


# ── 쓰기 ──────────────────────────────────────────────────────────

def write_dart_list(path, header, name, values, per_line):
    lines = [header, f"const {name} = <int>["]
    for i in range(0, len(values), per_line):
        lines.append("  " + ", ".join(str(v) for v in values[i:i + per_line]) + ",")
    lines.append("];")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def main():
    if "--transitions" in sys.argv:
        dump_seoul_transitions()
        return
    rng = random.Random(20261214)
    data_dir = os.path.join(APP, "lib", "features", "saju", "data")

    terms = build_terms()
    write_dart_list(
        os.path.join(data_dir, "solar_terms_table.dart"),
        "// tool/gen_saju_tables.py 가 만든 파일. 손으로 고치지 않는다.\n"
        "//\n"
        "// 12절(節)의 시각: 1970-01-01 00:00 UTC 부터의 분.\n"
        f"// {FIRST_YEAR}년 1월의 소한부터 달력 순서로 한 해에 12개"
        " (소한·입춘·경칩·청명·입하·망종·소서·입추·백로·한로·입동·대설).\n"
        "// PyEphem(VSOP87)으로 태양의 겉보기 황경을 구해 냈다.\n\n"
        f"const kJeolFirstYear = {FIRST_YEAR};\n"
        f"const kJeolLastYear = {LAST_YEAR};\n",
        "kJeolMinutes", terms, 6)

    lunar = build_lunar()
    write_dart_list(
        os.path.join(data_dir, "lunar_table.dart"),
        "// tool/gen_saju_tables.py 가 만든 파일. 손으로 고치지 않는다.\n"
        "//\n"
        "// 한국 음력. 음력 해마다 한 값:\n"
        "//   아래 6비트   설날(음력 1월 1일)이 그 해 양력 1월 1일에서 며칠 뒤인지\n"
        "//   다음 4비트   윤달 (없으면 0)\n"
        "//   그 위 13비트 i번째 달(윤달 포함, 순서대로)이 30일이면 1\n"
        "// 출처: korean_lunar_calendar (한국천문연구원 음양력 자료 기반, MIT).\n\n"
        f"const kLunarFirstYear = {LUNAR_FIRST};\n"
        f"const kLunarLastYear = {LUNAR_LAST};\n",
        "kLunarYears", lunar, 8)

    ref = build_reference(rng)
    fixtures = os.path.join(APP, "test", "fixtures")
    os.makedirs(fixtures, exist_ok=True)
    with open(os.path.join(fixtures, "saju_reference.json"), "w",
              encoding="utf-8", newline="\n") as f:
        json.dump(ref, f, ensure_ascii=False, separators=(",", ":"))
        f.write("\n")
    print(f"기준 답: 팔자 {len(ref['charts'])}, 음력 {len(ref['lunar'])}, "
          f"법정시 {len(ref['koreaTime'])}")


if __name__ == "__main__":
    main()
