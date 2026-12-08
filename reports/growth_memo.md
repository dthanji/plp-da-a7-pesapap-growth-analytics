# Growth Memo: Roll out the simplified sign-up screen

**To:** Head of Growth | **From:** Growth Analytics | **Data:** PesaPap users, transactions and onboarding experiment (seed 77), Jan to Jun 2026

## Result
Group B (simplified sign-up screen, n = 1,557) converted at **13.81%** vs **10.46%** for control A (n = 1,443): **+3.34 percentage points, a +32% relative lift**. A chi-square test gives p = 0.0052, so we reject "no difference" at the 5% level. The 95% confidence interval for the true uplift is **+1.0 to +5.7 pp**, which excludes zero.

## Impact
- Per **10,000 new sign-ups**, about **+334 extra conversions** (plausible range 101 to 567).
- Illustrative value: if a converted user is worth the average GMV of an active user (KES 4,034 over the window), that is about **KES 1.35M GMV per 10,000 sign-ups** (KES 0.41M to 2.29M across the interval).
- At today's volume (about 750 sign-ups a month) that is roughly **+25 conversions, about KES 100k GMV, per month**. Worthwhile for a one-off design change, but modest until acquisition scales.
- Context: the business is growing (valid GMV +19.8% in May vs April; 90.5% of sign-ups activate; 54.6% transact within 30 days), so every extra converted sign-up compounds.

## Recommendation
**Roll out the simplified screen to 100% of new sign-ups**, via a staged ramp (for example 50% then 100% over two weeks) while tracking conversion, 30-day activation and first-month retention against a small holdout. Before the ramp, ask engineering to audit the randomisation (see caveats). Plan on the lower half of the interval (about +1 to +3 pp), not the +3.3 pp point estimate.

## Caveats
1. **Randomisation check is borderline.** Group sizes are 1,443 vs 1,557 (50/50 test p = 0.037). County, channel and signup date are balanced, so this may be chance, but it should be audited.
2. **"Converted" is a single binary outcome.** The data has no revenue, time window or retention for experiment users, so we cannot confirm that extra conversions are valuable, repeat users. The GMV figures above are illustrative.
3. **Significance is not size.** The CI is wide (+1.0 to +5.7 pp); one test, no segment analysis, and novelty effects are possible.
4. **Data quality:** 31.1% of raw transactions (3,737 of 12,000; 1,749 users; KES 5.0M GMV) are dated before the user's signup date. We excluded them from KPIs, cohorts and RFM and did not guess which date is wrong. The KPI figures above use valid transactions only (GMV KES 10.96M vs 15.98M raw). The signup/transaction timestamp pipeline should be fixed.
5. **Partial months:** Jan 2026 starts on the 15th and Jun 2026 ends on the 13th, so those months and the related cohort cells are flagged as incomplete.
