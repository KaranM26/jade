# Unit economics: Jade Plus, yearly plan, per paying subscriber-month (Austria, launch). SCENARIO MODEL: usage and subscriber counts are assumptions, not data.

Every number below comes from the input file. Nothing is looked up or guessed.

## One Plus subscriber

| line | per Plus subscriber |
| --- | ---: |
| Price | $2.43 |
| Store commission 15% of ex-VAT (small-business rate; verify) | -$0.36 |
| Ask Jade, 30 q/mo on Haiku 5.5 (~4.9K in / 300 out, $0.0007/q) | -$0.02 |
| PDF statement parse, 2/mo on Sonnet 5.5 (~10K in / 8K out, $0.10 each) | -$0.20 |
| categorize, 2 calls/mo on Sonnet 5.5 (~3K in / 2K out, $0.026 each) | -$0.05 |
| **Contribution** (what each Plus subscriber leaves to pay the fixed costs) | **$1.79** (74%) |

## The margin that matters

Fixed costs: $533 a month (Enable Banking Y1 ramp (incl. 1,000 accounts) $500, Supabase Pro list price (ASSUMPTION: plan unverified) $25, Apple Developer EUR 99/yr $8).

- **Break-even: 298 Plus subscribers a day.** Below that you lose money every month.
- **Profit margin at your plan** (500 a day): **30%** of every sale, after every cost.

## Year 1, month by month

| month | Plus subscribers a day | revenue | profit | cumulative (after $25 startup) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 500 | $1,215 | $363 | $338 |
| 2 | 500 | $1,215 | $363 | $702 |
| 3 | 500 | $1,215 | $363 | $1,065 |
| 4 | 500 | $1,215 | $363 | $1,428 |
| 5 | 500 | $1,215 | $363 | $1,791 |
| 6 | 500 | $1,215 | $363 | $2,154 |
| 7 | 500 | $1,215 | $363 | $2,518 |
| 8 | 500 | $1,215 | $363 | $2,881 |
| 9 | 500 | $1,215 | $363 | $3,244 |
| 10 | 500 | $1,215 | $363 | $3,608 |
| 11 | 500 | $1,215 | $363 | $3,971 |
| 12 | 500 | $1,215 | $363 | $4,334 |

- **Year 1 operating profit: $4,359** on $14,580 of revenue.
- After the $25 startup spend: $4,334.
- Startup money earned back: month 1.
- Cash you need before it pays for itself: **$25**.

## What if

| scenario | margin at plan | break-even a day | year 1 profit |
| --- | ---: | ---: | ---: |
| Base plan | 30% | 298 | $4,359 |
| Price -10% | 22% | 345 | $2,901 |
| Volume -20% | 19% | 298 | $2,207 |
| Unit costs +15% | 26% | 315 | $3,786 |

No red flags in these numbers. They are only as good as the inputs: check every cost against a real quote.
