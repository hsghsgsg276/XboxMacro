/*
 * macro.h —— 宏引擎
 * 输入：真手柄的按键位 + 左右扳机模拟量；输出：叠加了"技能按键/扳机"的完整状态。
 * 每个技能有独立冷却，冷却到了就按一下（MACRO_HOLD_MS），技能之间留 MACRO_GAP_MS。
 * 技能可以是数码键（A/B/X/Y/LB/RB/十字…），也可以是模拟扳机（LT/RT，按下给满值 255）。
 */
#ifndef _MACRO_H_
#define _MACRO_H_

#include <stdint.h>
#include <stdbool.h>

typedef struct {
    uint16_t buttons;
    uint8_t  lt;
    uint8_t  rt;
} macro_out_t;

void macro_init(void);
void macro_process(uint16_t pad_buttons, uint8_t pad_lt, uint8_t pad_rt,
                   uint32_t now_ms, macro_out_t *out);
void macro_stop(void);          /* 手柄被拔掉时强制关宏，避免空放技能 */
bool macro_active(void);

#endif
