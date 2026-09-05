# Token discrepancy report — `web/app.html`
Generated 2026-08-02 against the Jade Figma design system ([file](https://www.figma.com/design/KKhtHA4aew0b4QsAyFkTNz)).
Every row is a value in the code that is **off** the agreed Figma scale, with the token it snaps to. Nothing here has been changed in the code — this is the diff to review.

## 0. Font weight — a real bug, not drift
`font-weight:800` is used **4×** (lines 4286, 4389, 5251, 6146) but the Google Fonts request loads DM Sans at `wght@400;500;700` only (line 16).
The browser synthesises a fake bold at those sites. Figma has the real `DM Sans ExtraBold`, so the design system and the shipped app **will not match** until this is resolved.

**Fix is one of:** add `800` to the font URL, or change those four to `700`.

## 1. Font size — 153 off-ramp declarations
Ramp: `10 · 11 · 12 · 13 · 14 · 16 · 20 · 24 · 40 · 54`

| current | → token | count | lines |
|---|---|---|---|
| `12.5px` | `size/12` | 53 | 270, 315, 378, 399, 446, 488, 490, 580, 589, 627, 695, 719 … +41 |
| `11.5px` | `size/11` | 29 | 265, 324, 356, 426, 450, 473, 585, 651, 769, 787, 822, 845 … +17 |
| `10.5px` | `size/10` | 28 | 256, 321, 382, 384, 395, 529, 562, 621, 661, 700, 709, 745 … +16 |
| `13.5px` | `size/13` | 10 | 331, 449, 469, 476, 648, 776, 802, 856, 924, 964 |
| `9.5px` | `size/10` | 6 | 440, 491, 667, 701, 786, 945 |
| `19px` | `size/20` | 6 | 600, 646, 672, 852, 3751, 3752 |
| `14.5px` | `size/14` | 4 | 479, 927, 943, 3634 |
| `15px` | `size/14` | 3 | 292, 457, 566 |
| `22px` | `size/20` ⚠️ visible change | 3 | 425, 577, 5251 |
| `23px` | `size/24` | 2 | 206, 616 |
| `26px` | `size/24` ⚠️ visible change | 2 | 377, 3830 |
| `9px` | `size/10` | 2 | 703, 829 |
| `25px` | `size/24` | 1 | 284 |
| `18px` | `size/16` ⚠️ visible change | 1 | 411 |
| `38px` | `size/40` ⚠️ visible change | 1 | 423 |
| `17px` | `size/16` | 1 | 751 |
| `44px` | `size/40` ⚠️ visible change | 1 | 816 |

## 2. Border radius — 36 off-scale declarations
Scale: `xs 5 · sm 9 · md 12 · lg 16` (99px pills excluded — deliberate)

| current | → token | count | lines |
|---|---|---|---|
| `18px` | `radius/lg` (16px) | 8 | 237, 327, 520, 776, 794, 913, 2233, 3632 |
| `11px` | `radius/md` (12px) | 8 | 532, 539, 560, 719, 748, 842, 941, 1826 |
| `14px` | `radius/md` (12px) | 5 | 801, 926, 937, 5267, 6226 |
| `20px` | `radius/lg` (16px) | 3 | 246, 396, 883 |
| `10px` | `radius/sm` (9px) | 3 | 634, 745, 1436 |
| `2px` | `radius/xs` (5px) | 2 | 435, 691 |
| `6px` | `radius/xs` (5px) | 2 | 566, 945 |
| `15px` | `radius/lg` (16px) | 2 | 725, 840 |
| `3px` | `radius/xs` (5px) | 1 | 391 |
| `8px` | `radius/sm` (9px) | 1 | 655 |
| `7px` | `radius/xs` (5px) | 1 | 738 |

## 3. Gap — 50 off-scale declarations
Scale: `2 · 4 · 6 · 8 · 10 · 12 · 16 · 20 · 24`. **No `--space-*` tokens exist in the code yet** — this scale was authored in Figma, so every one of these is currently a literal.

| current | → token | count | lines |
|---|---|---|---|
| `9px` | `spacing/8` | 19 | 290, 330, 452, 458, 545, 604, 666, 793, 964, 4285, 4423, 4428 … +7 |
| `7px` | `spacing/6` | 10 | 207, 294, 390, 547, 562, 589, 716, 718, 1828, 5074 |
| `5px` | `spacing/4` | 8 | 389, 472, 478, 588, 709, 769, 787, 6449 |
| `11px` | `spacing/10` | 5 | 203, 466, 949, 963, 5191 |
| `14px` | `spacing/12` | 3 | 264, 387, 620 |
| `3px` | `spacing/2` | 2 | 243, 899 |
| `13px` | `spacing/12` | 2 | 300, 638 |
| `1px` | `spacing/2` | 1 | 827 |

## 4. Totals

| axis | off-scale | total | % on-scale |
|---|---|---|---|
| `font-size` | 153 | 340 | 55% |
| `border-radius` | 36 | 92 | 60% |
| `gap` | 50 | 132 | 62% |
