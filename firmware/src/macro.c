/*
 * macro.c —— 宏引擎实现
 * 配置来自 macro_config.h（由 scripts/gen_config.ps1 从 config/skills.txt 生成）
 *
 * 支持两类技能：
 *   · 数码键：叠加到 wButtons（A/B/X/Y/LB/RB/LS/RS/十字/START/BACK）
 *   · 模拟扳机：LT/RT 直接给满量程 255（游戏里按到底）
 */
#include "macro.h"
#include "macro_config.h"

#ifndef MACRO_MUTE_MASK
#define MACRO_MUTE_MASK 0u
#endif

typedef struct { uint32_t ready_at; } skill_rt_t;

static skill_rt_t rt[MACRO_SKILL_COUNT];

static bool     active       = false;
static bool     last_trigger = false;
static uint16_t pressing     = 0;   /* 当前正在按的数码键位 */
static uint8_t  pressing_ana = 0;   /* 当前正在按的模拟量：0/1=LT/2=RT */
static uint8_t  pressing_val = 0;
static uint32_t hold_until   = 0;
static uint32_t gap_until    = 0;
static uint32_t rng          = 0x9E3779B9u;

static uint32_t rnd(uint32_t max)
{
    rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5;
    return max ? (rng % max) : 0;
}

void macro_init(void)
{
    for (int i = 0; i < MACRO_SKILL_COUNT; i++) rt[i].ready_at = 0;
    pressing = 0; pressing_ana = 0; pressing_val = 0;
    active = false; last_trigger = false;
}

void macro_stop(void)
{
    active = false;
    pressing = 0; pressing_ana = 0; pressing_val = 0;
    hold_until = 0;
    gap_until  = 0;
}

/* 触发条件：数码键按下，或对应扳机超过阈值 */
static bool trig_now(uint16_t b, uint8_t lt, uint8_t rrt)
{
#if (MACRO_TRIGGER_ANA == 1)
    (void)b; (void)rrt;
    return lt >= MACRO_TRIGGER_THR;
#elif (MACRO_TRIGGER_ANA == 2)
    (void)b; (void)lt;
    return rrt >= MACRO_TRIGGER_THR;
#else
    (void)lt; (void)rrt;
    return (b & MACRO_TRIGGER_BTN) != 0;
#endif
}

static void apply_press(macro_out_t *out)
{
    out->buttons |= pressing;
    if (pressing_ana == 1 && out->lt < pressing_val) out->lt = pressing_val;
    if (pressing_ana == 2 && out->rt < pressing_val) out->rt = pressing_val;
}

void macro_process(uint16_t pad_buttons, uint8_t pad_lt, uint8_t pad_rt,
                   uint32_t now_ms, macro_out_t *out)
{
    bool trig = trig_now(pad_buttons, pad_lt, pad_rt);

#if MACRO_MODE_HOLD
    active = trig;
#else
    if (trig && !last_trigger) {
        active = !active;
        if (!active) { pressing = 0; pressing_ana = 0; }
    }
#endif
    last_trigger = trig;

    /* 独占键（MUTE）：这类键只给宏引擎当触发/技能用，不从手柄输出里发给电脑 */
    out->buttons = (uint16_t)(pad_buttons & (uint16_t)(~MACRO_MUTE_MASK));
    out->lt      = pad_lt;
    out->rt      = pad_rt;

    if (!active) return;

    /* 正在按的技能还在保持时间内 */
    if (pressing || pressing_ana) {
        if ((int32_t)(now_ms - hold_until) < 0) {
            apply_press(out);
            return;
        }
        pressing = 0; pressing_ana = 0; pressing_val = 0;
        gap_until = now_ms + MACRO_GAP_MS;
    }

    if ((int32_t)(now_ms - gap_until) < 0) return;

    /* 找第一个冷却已好的技能 */
    for (int i = 0; i < MACRO_SKILL_COUNT; i++) {
        if ((int32_t)(now_ms - rt[i].ready_at) >= 0) {
            pressing     = MACRO_SKILLS[i].btn;
            pressing_ana = MACRO_SKILLS[i].ana;
            pressing_val = MACRO_SKILLS[i].ana_val;
            hold_until   = now_ms + MACRO_HOLD_MS;
            rt[i].ready_at = now_ms + MACRO_SKILLS[i].cd_ms + rnd(MACRO_SKILLS[i].jit_ms);
            apply_press(out);
            break;
        }
    }
}
