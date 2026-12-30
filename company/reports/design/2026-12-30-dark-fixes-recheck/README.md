# Recheck of A, B and dark mode 1-5 at 182f3be6 (Design, 2026-12-30)

Simulator, iOS 26.5, English, normal text size, made-up data only. Not checked: German, largest text, a real phone.

| Item | Result | Evidence |
|---|---|---|
| A. Done in a bill's amount box | **Pass**, also after Back and with a hardware keyboard | - |
| B. Done blank after typing a name | **Pass**: name, income, bill amount, savings | - |
| Dark 1. Door icons | **Pass** | [doors](shots/doors.jpg) |
| Dark 2. Setup boxes, hints, plan card | **Pass** | [boxes](shots/setup-boxes.jpg), [plan](shots/plan-card.jpg) |
| Dark 3. Savings tree and story tree | **Pass**; the light tree is unchanged | [savings](shots/savings-tree.jpg), [story](shots/story-tree.jpg) |
| Dark 4. Empty circles, ticks | **Pass** in setup, Find & edit and Import review | [ticks](shots/find-edit.jpg), [review](shots/import-review.jpg) |
| Dark 5. Cream instead of white | **Fail**: see 1 below | [test](shots/list-colour-test.jpg) |
| Dark 5. Solid bar in Find & edit | **Fail**: rows still show through and between the buttons | [shot](shots/find-edit.jpg) |

## To fix
1. **`ListInk` (in `jadeList()`, used by every list) recolours more than white text, in light mode too.** A colour set on the whole list, even `.primary`, replaces the button, heading, footer and value colours.
   - "Delete everything on this phone" and both "Start fresh" rows are no longer red ([light](shots/delete-light.jpg)).
   - "Sync now", "Add another bank" and "Refresh" are no longer green ([light](shots/settings-light.jpg)).
   - The label on "What moved it?" is cream on pale green in dark, 1.43:1 ([shot](shots/button-dark.jpg)), and black on dark green in light, 2.5:1 ([shot](shots/button-light.jpg)). Before: white, 1.81 and 8.4.
   - List headings and footers are as bright as the content. They were grey.
   - **Proposal:** remove `ListInk`. Set `ink` only on row text that has no colour of its own. If that is too much work, leave those rows white: it is a small flaw, and this is a bigger one.
2. **Find & edit's bottom bar.** `toolbarBackground` has no visible effect here. Build it the way Import review does: `safeAreaInset(edge: .bottom)` on `Jade.bg`.

## Small, fine to leave
- Text typed into setup's boxes is still pure white, and so are the unselected tab labels (not grey).
- Done ignored two taps made while the keyboard was still moving. It worked once the keyboard had settled.

The before/after comparison in list-colour-test.jpg comes from a tiny test app with the same modifiers, not from an old build of the app: left half light, right half dark; OLD = no list colour, NEW = as in 182f3be6.
