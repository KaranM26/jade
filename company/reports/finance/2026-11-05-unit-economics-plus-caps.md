# Unit economics: Jade Plus at the CAPS (300 Ask, 30 PDF parses, 30 categorize per month): worst-case heavy user

Every number below comes from the input file. Nothing is looked up or guessed.

## One Plus subscriber

| line | per Plus subscriber |
| --- | ---: |
| Price | $2.43 |
| Store commission 15% of ex-VAT (small-business rate; verify) | -$0.36 |
| Ask Jade, 300 q/mo on Haiku 5.5 | -$0.21 |
| PDF statement parse, 30/mo on Sonnet 5.5 | -$3.00 |
| categorize, 30 calls/mo on Sonnet 5.5 | -$0.78 |
| **Contribution** (what each Plus subscriber leaves to pay the fixed costs) | **-$1.92** (-79%) |

## The margin that matters

Fixed costs: $533 a month (Enable Banking Y1 ramp (incl. 1,000 accounts) $500, Supabase Pro list price (ASSUMPTION: plan unverified) $25, Apple Developer EUR 99/yr $8).

- **Break-even: never (each unit loses money) Plus subscribers a day.** Below that you lose money every month.
- **Profit margin at your plan** (500 a day): **-123%** of every sale, after every cost.

## Year 1, month by month

| month | Plus subscribers a day | revenue | profit | cumulative (after $25 startup) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 500 | $1,215 | -$1,495 | -$1,520 |
| 2 | 500 | $1,215 | -$1,495 | -$3,016 |
| 3 | 500 | $1,215 | -$1,495 | -$4,511 |
| 4 | 500 | $1,215 | -$1,495 | -$6,006 |
| 5 | 500 | $1,215 | -$1,495 | -$7,501 |
| 6 | 500 | $1,215 | -$1,495 | -$8,996 |
| 7 | 500 | $1,215 | -$1,495 | -$10,492 |
| 8 | 500 | $1,215 | -$1,495 | -$11,987 |
| 9 | 500 | $1,215 | -$1,495 | -$13,482 |
| 10 | 500 | $1,215 | -$1,495 | -$14,978 |
| 11 | 500 | $1,215 | -$1,495 | -$16,473 |
| 12 | 500 | $1,215 | -$1,495 | -$17,968 |

- **Year 1 operating profit: -$17,943** on $14,580 of revenue.
- After the $25 startup spend: -$17,968.
- Startup money earned back: not within year 1.
- Cash you need before it pays for itself: **$17,968**.

## What if

| scenario | margin at plan | break-even a day | year 1 profit |
| --- | ---: | ---: | ---: |
| Base plan | -123% | never | -$17,943 |
| Price -10% | -148% | never | -$19,401 |
| Volume -20% | -134% | never | -$15,634 |
| Unit costs +15% | -150% | never | -$21,862 |

## Red flags

- Each unit loses money before rent and salaries: the price is below the variable cost.
- Year 1 loses money on operations (-$17,943).
- The startup spend is not earned back within year 1.
