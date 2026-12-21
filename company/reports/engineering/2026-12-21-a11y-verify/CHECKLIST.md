# a11y re-application checklist (worktree co-security-f72b20)
A. swift test: all pass except 4 CategoriseCorpusTests + fiveThousandLinesAreFast (rerun alone). Any other failure = FAIL.
B. Contrast >= 4.5:1 on bg+13% tint for each chapter tint (warn, stationBlue, positive, accent) x light/dark:
   (a) kickerInk as selected by code, (b) ink2. Script: contrast.py. Also: do code comment numbers (warn 4.08, blue 3.87/2.50, ink2>=5.17) still hold?
C. Render with scratch package: onboarding fixed step, ExtraPayCard, ReviewCard; default + AX5; light + dark; look for clipping/overlap.
D. Static: no hard-coded "Jade" in new user-facing strings; each new localized literal has "de" in xcstrings; xcstrings valid JSON.
E. (extra) git index has UU conflict states; no conflict markers in files.
