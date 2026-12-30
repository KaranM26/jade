# Dark mode 1-5: values for Engineering (2026-12-30)

Every value is already in `JadePalette.swift`, so no new colour is added. Light mode stays as it is unless a line says otherwise.
Contrast is calculated from the hex values in 0f87a6a4, not measured on a rendered screen. Needed: 3:1 for icons, outlines and ticks; 4.5:1 for text.

| # | Where | Now (dark) | Change to (dark) | Contrast |
|---|---|---|---|---|
| 1 | Setup doors, icon (`OnboardingFlow.door`) | `2E6E8E` in both modes | `6FA6C4`, the dark step of `categoryColors["travel"]`. The circle behind it: the same colour at 12% | 2.03 → **3.86** (light stays 4.49) |
| 1 | Setup doors, page tint | `stationBlue` at 13% | No change: keep `2E6E8E` for the tint | – |
| 2 | Setup boxes: name, country, month start, income, bill name, bill amount, savings (`field`, `menuField`, `billRow`) | Fill `353432`, no outline | Same fill, plus a 1 pt outline inside the edge: `ink3` (`A59D8E`) at 75%. Dark only | Outline on its page: 1.04–1.13 → **3.15–3.73**; on the fill 3.30 |
| 2 | Hint text in those boxes | System grey | `ink3`, through the field's `prompt:` | **4.63** dark, 5.29 light. Use it in both modes |
| 2 | Plan card ("Here's your plan") | Fill only | 1 pt outline in `hairline` (`4C4A47`), like the door cards. Dark only | 1.35, decoration only: it is not a control and its text already passes |
| 3 | Savings tree and the story's streak card, box | Season's pale paper | `bg` (`242321`), flat, for every season | – |
| 3 | Trunk and limbs | `3B3428` | `ink3` (`A59D8E`); the ridge line `ink2` (`C4BAA8`) at 50% | 1.28 → **5.84** |
| 3 | Leaves | `B4C795`, `93AF6E`, `6E8F55`, `4B6B44` | No change | 8.63, 6.43, 4.28, 2.61. The darkest sits among lighter leaves |
| 3 | Snow on the ground, when it snows | `FCFCFA` | `ink2` (`C4BAA8`) | 8.18, and no longer the brightest thing |
| 4 | Empty choice circles in setup (`choice`, `picker`) | `ink3` at 50% | `ink3` at full strength, **in both modes** (light fails too) | 2.25 → **4.63** dark; 2.05 → **5.29** light |
| 4 | Ticked circle in Find & edit | `B7C792` with a white tick | List tint `7D8A6E`, the light step of `otherCategory` | White tick 1.81 → **3.66**; circle on the row 3.39 |
| 5 | Pure white text: list rows, screen titles, tab labels | `FFFFFF` | `ink` (`EDE4D2`) | **12.43** on the page, 9.85 on cards |
| 5 | Find & edit, bottom bar | See-through | Solid `bg` (`242321`) behind the bar, as Import review does. Labels `ink`, switched off `ink3` | 12.43 and 5.84 |

**Take care**
- **Tree:** only the Savings tree and the story change. The login tree keeps its light page. Tree colours are shared constants, so pass the dark set in; don't replace them.
- **Tick:** `7D8A6E` is for the ticked circle only. As text on a card it is 3.39 and fails, so "Select all shown" needs its own `accent` colour.
- **Import review** uses the same system tick, so it needs the same tint.
- **Not in reach:** the *empty* circles in Find & edit are drawn by iOS. Leave them.
- **White text:** if the system won't take a colour for the tab labels, leave them and tell me.

**Tree check:** I recoloured a screenshot of the Savings tree with these values and it reads well: [shots/tree-dark-preview.jpg](shots/tree-dark-preview.jpg) (left: now; right: this proposal with a slightly darker trunk; the brown around the box comes from the recolouring). It is a rough recolouring, not a render. Only the winter tree was tried.
