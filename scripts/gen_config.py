"""
gen_config.py —— 把 config/skills.txt 变成固件能编译的 macro_config.h
用法：python scripts/gen_config.py
由 build.bat 自动调用；设置界面 XboxMacro.bat 保存后写入 skills.txt。

按键分两类：
  数码键（A/B/X/Y/LB/RB/十字/摇杆按下/START/BACK）→ 占一个按键位
  模拟扳机（LT/RT）→ 占一个 0~255 的模拟量，宏按下时给满值 255
"""
import os
import sys
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "config", "skills.txt")
DST = os.path.join(ROOT, "firmware", "src", "macro_config.h")

BIT = {
    "DPAD_UP": 0x0001, "DPAD_DOWN": 0x0002, "DPAD_LEFT": 0x0004, "DPAD_RIGHT": 0x0008,
    "START": 0x0010, "BACK": 0x0020, "LS": 0x0040, "LTHUMB": 0x0040,
    "RS": 0x0080, "RTHUMB": 0x0080, "LB": 0x0100, "RB": 0x0200,
    "A": 0x1000, "B": 0x2000, "X": 0x4000, "Y": 0x8000,
}
# 模拟量：1 = LT（左扳机），2 = RT（右扳机）
ANA = {"LT": 1, "LTRIGGER": 1, "RT": 2, "RTRIGGER": 2}
ANA_FULL = 255

trigger, mode, gap, hold = "DPAD_LEFT", "toggle", 40, 60
skills = []

if os.path.exists(SRC):
    for raw in open(SRC, encoding="utf-8"):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        line = re.sub(r"\s+#.*$", "", line)
        m = re.match(r"^TRIGGER\s*=\s*(\S+)", line, re.I)
        if m:
            trigger = m.group(1).upper()
            continue
        m = re.match(r"^MODE\s*=\s*(\S+)", line, re.I)
        if m:
            mode = m.group(1).lower()
            continue
        m = re.match(r"^GAP_MS\s*=\s*(\d+)", line, re.I)
        if m:
            gap = int(m.group(1))
            continue
        m = re.match(r"^HOLD_MS\s*=\s*(\d+)", line, re.I)
        if m:
            hold = int(m.group(1))
            continue
        m = re.match(r"^SKILL\s+(\S+)\s+(\S+)\s+(\d+)\s+(\d+)", line, re.I)
        if m:
            skills.append((m.group(1), m.group(2).upper(), int(m.group(3)), int(m.group(4))))

if not skills:
    skills = [("技能1", "Y", 8000, 120), ("技能2", "B", 12000, 150),
              ("技能3", "X", 6000, 80), ("技能4", "RB", 20000, 200),
              ("技能5", "LB", 15000, 180)]

def is_key(k):
    return k in BIT or k in ANA

bad = [s for s in skills if not is_key(s[1])]
if bad or not is_key(trigger):
    print("配置里有不认识的按键: %s / TRIGGER=%s" % (bad, trigger))
    print("可用：%s" % ", ".join(list(BIT.keys()) + ["LT", "RT"]))
    sys.exit(1)

if trigger in ANA:
    trig_btn, trig_ana = 0, ANA[trigger]
else:
    trig_btn, trig_ana = BIT[trigger], 0

lines = [
    "/* 本文件由 scripts/gen_config.py 从 config/skills.txt 自动生成，不要手改 */",
    "#ifndef _MACRO_CONFIG_H_",
    "#define _MACRO_CONFIG_H_",
    "",
    "#define MACRO_TRIGGER_BTN 0x%04Xu" % trig_btn,
    "#define MACRO_TRIGGER_ANA %d" % trig_ana,
    "#define MACRO_TRIGGER_THR 60u   /* 扳机触发阈值 0~255 */",
    "#define MACRO_MODE_HOLD   %d" % (1 if mode == "hold" else 0),
    "#define MACRO_GAP_MS      %du" % max(0, gap),
    "#define MACRO_HOLD_MS     %du" % max(10, hold),
    "#define MACRO_SKILL_COUNT %d" % len(skills),
    "",
    "static const struct { uint16_t btn; uint8_t ana; uint8_t ana_val; uint32_t cd_ms; uint32_t jit_ms; }",
    "MACRO_SKILLS[MACRO_SKILL_COUNT] = {",
]
for name, key, cd, jit in skills:
    if key in ANA:
        btn_v, ana_v = 0, ANA[key]
    else:
        btn_v, ana_v = BIT[key], 0
    lines.append("    { 0x%04Xu, %d, %du, %du, %du },  /* %s = %s */"
                 % (btn_v, ana_v, ANA_FULL if ana_v else 0, cd, jit, name, key))
lines += ["};", "", "#endif", ""]

os.makedirs(os.path.dirname(DST), exist_ok=True)
with open(DST, "w", encoding="utf-8") as f:
    f.write("\n".join(lines))

print("macro_config.h: trigger=%s mode=%s gap=%d hold=%d skills=%s"
      % (trigger, mode, gap, hold, ", ".join("%s(%s,%dms)" % (s[0], s[1], s[2]) for s in skills)))
