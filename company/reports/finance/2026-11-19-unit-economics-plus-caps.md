# Unit economics: Jade Plus at the CAPS (300 Ask, 30 PDF parses, 30 categorize per month): worst-case heavy user

Every number below comes from the input file. Nothing is looked up or guessed.

## One Plus subscriber

| line | per Plus subscriber |
| --- | ---: |
| Price | $2.43 |
| Store commission 15% of ex-VAT (small-business rate; verify) | -$0.36 |
| Ask Jade, 300 q/mo on SONNET 5.5 as deployed (prompt.ts:8): system 3.2K cached @$0.10/M + 1.7K uncached @$2/M + ~800 out incl. ASSUMED ~500 thinking @$10/M = $0.012/q | -$3.60 |
| PDF statement parse, 30/mo on Sonnet 5.5 | -$3.00 |
| categorize, 30 calls/mo on Sonnet 5.5 | -$0.78 |
| **Contribution** (what each Plus subscriber leaves to pay the fixed costs) | **-$5.31** (-219%) |

## The margin that matters

Fixed costs: $533 a month (Enable Banking Y1 ramp (incl. 1,000 accounts) $500, Supabase Pro list price (ASSUMPTION: plan unverified) $25, Apple Developer EUR 99/yr $8).

- **Break-even: never (each unit loses money) Plus subscribers a day.** Below that you lose money every month.
- **Profit margin at your plan** (500 a day): **-263%** of every sale, after every cost.

## Year 1, month by month

| month | Plus subscribers a day | revenue | profit | cumulative (after $25 startup) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 500 | $1,215 | -$3,190 | -$3,215 |
| 2 | 500 | $1,215 | -$3,190 | -$6,406 |
| 3 | 500 | $1,215 | -$3,190 | -$9,596 |
| 4 | 500 | $1,215 | -$3,190 | -$12,786 |
| 5 | 500 | $1,215 | -$3,190 | -$15,976 |
| 6 | 500 | $1,215 | -$3,190 | -$19,167 |
| 7 | 500 | $1,215 | -$3,190 | -$22,357 |
| 8 | 500 | $1,215 | -$3,190 | -$25,547 |
| 9 | 500 | $1,215 | -$3,190 | -$28,737 |
| 10 | 500 | $1,215 | -$3,190 | -$31,928 |
| 11 | 500 | $1,215 | -$3,190 | -$35,118 |
| 12 | 500 | $1,215 | -$3,190 | -$38,308 |

- **Year 1 operating profit: -$38,283** on $14,580 of revenue.
- After the $25 startup spend: -$38,308.
- Startup money earned back: not within year 1.
- Cash you need before it pays for itself: **$38,308**.

## What if

| scenario | margin at plan | break-even a day | year 1 profit |
| --- | ---: | ---: | ---: |
| Base plan | -263% | never | -$38,283 |
| Price -10% | -303% | never | -$39,741 |
| Volume -20% | -274% | never | -$31,906 |
| Unit costs +15% | -310% | never | -$45,253 |

## Red flags

- Each unit loses money before rent and salaries: the price is below the variable cost.
- Year 1 loses money on operations (-$38,283).
- The startup spend is not earned back within year 1.
