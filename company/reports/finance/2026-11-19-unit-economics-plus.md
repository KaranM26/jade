# Unit economics: Jade Plus, yearly plan, per paying subscriber-month (Austria, launch). SCENARIO MODEL: usage and subscriber counts are assumptions, not data.

Every number below comes from the input file. Nothing is looked up or guessed.

## One Plus subscriber

| line | per Plus subscriber |
| --- | ---: |
| Price | $2.43 |
| Store commission 15% of ex-VAT (small-business rate; verify) | -$0.36 |
| Ask Jade, 30 q/mo on SONNET 5.5 as deployed (prompt.ts:8): system 3.2K cached @$0.10/M + 1.7K uncached @$2/M + ~800 out incl. ASSUMED ~500 thinking @$10/M = $0.012/q | -$0.36 |
| PDF statement parse, 2/mo on Sonnet 5.5 (~10K in / 8K out, $0.10 each) | -$0.20 |
| categorize, 2 calls/mo on Sonnet 5.5 (~3K in / 2K out, $0.026 each) | -$0.05 |
| **Contribution** (what each Plus subscriber leaves to pay the fixed costs) | **$1.45** (60%) |

## The margin that matters

Fixed costs: $533 a month (Enable Banking Y1 ramp (incl. 1,000 accounts) $500, Supabase Pro list price (ASSUMPTION: plan unverified) $25, Apple Developer EUR 99/yr $8).

- **Break-even: 367 Plus subscribers a day.** Below that you lose money every month.
- **Profit margin at your plan** (500 a day): **16%** of every sale, after every cost.

## Year 1, month by month

| month | Plus subscribers a day | revenue | profit | cumulative (after $25 startup) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 500 | $1,215 | $194 | $169 |
| 2 | 500 | $1,215 | $194 | $362 |
| 3 | 500 | $1,215 | $194 | $556 |
| 4 | 500 | $1,215 | $194 | $750 |
| 5 | 500 | $1,215 | $194 | $944 |
| 6 | 500 | $1,215 | $194 | $1,138 |
| 7 | 500 | $1,215 | $194 | $1,331 |
| 8 | 500 | $1,215 | $194 | $1,525 |
| 9 | 500 | $1,215 | $194 | $1,719 |
| 10 | 500 | $1,215 | $194 | $1,912 |
| 11 | 500 | $1,215 | $194 | $2,106 |
| 12 | 500 | $1,215 | $194 | $2,300 |

- **Year 1 operating profit: $2,325** on $14,580 of revenue.
- After the $25 startup spend: $2,300.
- Startup money earned back: month 1.
- Cash you need before it pays for itself: **$25**.

## What if

| scenario | margin at plan | break-even a day | year 1 profit |
| --- | ---: | ---: | ---: |
| Base plan | 16% | 367 | $2,325 |
| Price -10% | 7% | 441 | $867 |
| Volume -20% | 5% | 367 | $580 |
| Unit costs +15% | 10% | 408 | $1,447 |

No red flags in these numbers. They are only as good as the inputs: check every cost against a real quote.
