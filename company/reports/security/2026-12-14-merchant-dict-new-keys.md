# merchant-dict: new category keys (PROPOSAL for Karan, 2026-12-14)

Draft only. Nothing built, deployed or committed. It widens what leaves the phone, so it needs Karan's yes.

## Recommendation
Share **utilities, phone_internet, insurance, fun, transport**. Do not share housing, debt_repayments, credit_card, health, household, cash, bills, other, gambling, gaming.

## Old to new keys (read from Model.swift, MoneyModel.swift, Model.kt)
| Old key | New state | Shared today | Proposed |
|---|---|---|---|
| eating_out, groceries, subscriptions, shopping, travel, fitness, gifting | unchanged | yes | yes |
| bills | split by `refineBills` into housing / utilities / phone_internet / insurance; rest stays bills | no | the three except housing |
| (new) fun | no auto-remap from gaming found | no | yes |
| (new) debt_repayments, credit_card | payees are people or the user's own lender | no | no |
| transport | unchanged | no | yes |
| health, household, cash, other | unchanged | no | no |
| gambling, gaming | legacy: counted, not offered | iOS no; Android + old web yes | stop accepting |

## Why the exclusions
- housing, debt_repayments: landlords, private lenders, family: personal names.
- health: a "name -> health" vote tied to a device hash says this person visited that doctor or therapist; practice names are often personal names. GDPR Art. 9 territory (issue-spotting, not legal advice).
- gambling: sensitive for the same reason, and no longer a category the app offers.
- cash: ATM names carry locations. household: little value, shops are already groceries/shopping (weakest exclusion; safe either way).
- **personal_care** (in Engineering's spec): not in `Categories.builtIn` on iOS or Android. Do not add.

## k-anonymity impact
- The rule is unchanged: public only with >= K devices (default 5, floor 2) AND an absolute majority. New keys do not lower K.
- What changes is the **private** table: the first vote is stored (name + category + salted device hash) before K. More categories means more rows there. Account deletion removes them.
- K protects publication, not storage. The server has no person-name detection: only letters-only names, a transfer-word list and the client's filters (senders of money, own name). A private individual paid by 5+ users (insurance agent, coach) could be published.
- Split votes: the same telecom voted `subscriptions` earlier and `phone_internet` now can fall below the majority, and the function then deletes the public entry until a majority returns. Cheap now if the table is nearly empty (check below).
- Old clients are safe: a key they do not know is ignored on lookup.

## Changes if approved (not written)
1. `supabase/functions/merchant-dict/index.ts` CATEGORIES: add utilities, phone_internet, insurance, fun, transport; remove gambling, gaming. Lookup does not read this list, so existing public entries still resolve (the Engineering spec's "keep them" is not needed).
2. **The server change alone does nothing for new keys**: iOS `Crowd.contributable` excludes utilities, phone_internet, insurance, fun and transport. Remove those five from its exclusion list.
3. Android `Categories.builtIn` still has the old list and its filter has no housing/debt/credit-card exclusion. When it gets the new keys, port the iOS exclusion list in the same change.
4. Tests: one server test per key (accepted / dropped), one per platform for the filter.
5. Legal: check the "help others" toggle and privacy policy text do not promise a narrower set.

## Check before deciding (Karan, Supabase SQL editor, read-only)
```sql
select category, count(*) from merchant_votes group by 1 order by 2 desc;
select category, count(*) from merchant_dictionary group by 1 order by 2 desc;
```
And that `MERCHANT_DICT_K` is unset or >= 5.

## Decision
**D-security-15:** share utilities, phone_internet, insurance, fun and transport in the merchant dictionary, and stop accepting gambling and gaming? Recommended: yes. If you want the minimum, drop transport (Engineering's list is the other four).
