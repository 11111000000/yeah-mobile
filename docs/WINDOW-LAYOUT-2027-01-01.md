# The windows of the phone: the report and the plan of the layout

Date: 2027-01-01. Trees read: yeah `main` at `3d38c73`, and at `614e478`
after the wave i327 merged during the reading; yeah-mobile `main` at
`349bfe4` (the build v0.85). The payload projects the parent at `26fd03a`,
the release of v0.24.0 (`KERNEL.sha`); `lib/yeah-layout.el` and
`lib/yeah-sidebar.el` of the kernel are identical at `26fd03a` and at
`614e478` (`git diff --stat 26fd03a main -- lib/yeah-layout.el
lib/yeah-sidebar.el` is empty), so what this report says about the roads of
the kernel holds for the phone. The Emacs of every measurement is 31.1, the
pinned toolchain of the parent (`nix develop --command emacs --batch`), the
version the APK builds.

Status: a reading of the tree and a proposal. Nothing below is implemented
except the spike of section 6, whose code is in appendix B and in no
library. The stages of section 9 wait for the owner's go-ahead, and
section 10 names the decisions that are the owner's.

## 0. In short

A tap on the model segment of the mode line opened the picker as a second
bottom side window. Emacs lays the side windows of the bottom edge side by
side, by slot, and spends a side window's height only once, when the side
is made: so the picker and the composer each got half the width of a strip
five lines tall. The same algebra turns the approval question into a column
at the left of the composer and the record page into the picker's column; a
transient menu opened beside the composer takes the composer's own window;
the sidebar leaves the journal 22 columns.

No package of the ecosystem models a phone (section 4). The proposal is a
mechanism of Yeah's own, on the stock parts of Emacs: the phone keeps three
kinds of windows, a page, a dock and at most one sheet, all as wide as the
frame (section 5). It lives in the kernel's one owner of the geometry,
`lib/yeah-layout.el`, as a mode that is off until the phone turns it on: a
desktop Emacs that installs Yeah keeps every road it has today. A spike of
the policy held on a frame of 56 by 39 and on one of 56 by 17 (section 6).
The plan has five stages and one optional; the first three close the report
of the owner (section 9).

## 1. What the owner reported

The screenshot of 2027-01-01 (13:07 on the phone, Yeah Mobile): the
composer is open at the bottom; the picker of the models stands to its
right. Each half is about 27 columns wide and 5 lines tall; the picker
shows the word "Model:" and the first line of its list, and the composer
its placeholder and half of its Send button.

The road of the tap, file by file:

1. `payload/yeah-mobile/yeah/yeah-look.el:72-82` binds the model segment
   of the mode line to `yeah-mobile-model-picker`.
2. `yeah-touch.el:477-506` builds the list of the models and calls
   `yeah-touch--command-menu-open`.
3. `yeah-touch.el:1133` draws the buttons into `*Yeah меню*` and hands the
   buffer to `yeah-touch--menu-show`.
4. `yeah-touch.el:1115-1131` calls `display-buffer` with
   `(display-buffer-in-side-window (side . bottom) (slot . 1)
   (window-height . 12))`.
5. The composer had its window from the kernel by the same family of call,
   `(side . bottom) (slot . 0) (window-height . 5)`
   (`lib/yeah-layout.el:111-115`).

The frame of the phone at the font of the screenshot is about 54 columns
wide, and the windows of the frame stand on roughly 45 to 50 lines. Both
numbers are an estimate
read off the picture (954 px at about 18 px per character, lines of about
36 px) and not a measurement: the UI report of the phone writes the
display, the font and the icons and no geometry
(`yeah-selftest.el:166-212`). Measuring it is stage 0.

## 2. Every road that opens a window on the phone

The sizes of the last column are measured on a frame 56 columns wide
(appendix A); the shares move by a column with the width and the order
of the calls.

| # | Surface | The road | The shape it asks for | What the phone shows |
|---|---|---|---|---|
| 1 | The composer | `lib/yeah-layout.el:95-117`, the kernel's projection | bottom side window, slot 0, 5 lines | 56x5. The one resident of the bottom edge. |
| 2 | The menu, the model picker | `yeah-touch.el:1115-1131` | bottom side window, slot 1, 12 lines | 28x5, a column beside the composer (case A56). The report of section 1. |
| 3 | The approval question | `lib/yeah-layout.el:167-188`, the kernel | bottom side window, slot -1, the height of its text up to three fifths of the frame | 28x5, a column at the left of the composer (case B56') |
| 4 | The list of approvals | `yeah-approval-ui.el:435-441` | the window of the question, retargeted | the column of row 3 |
| 5 | The record page of a journal row | `yeah-journal-details.el:422-456` | bottom side window, slot 1, 45 % of the frame | 28x5 while the composer is open: the slot of row 2 (case A56') |
| 6 | The sidebar of sessions | `yeah-sidebar.el:495-524` (the fork); `lib/yeah-sidebar.el:193-196` in the kernel asks the same | left side window, slot 0, 34 columns | the journal at 22x34 beside it (case I) |
| 7 | A transient menu | `payload/yeah-mobile/transient/transient.el:189-193`, the package's default | bottom side window, no slot, dedicated | the window of the composer, 56x5, and the composer gone (case F) |
| 8 | Settings, the splash and its screens, the wizard, the profile question | `yeah-settings.el:225` (the return at `:150`), `yeah-splash.el:283, 343, 475, 750, 771, 853, 1077`, `yeah-touch.el:772` | `switch-to-buffer` in the selected window | the window of the page, its buffer replaced; `the-phone-closes-only-closable-windows` holds the return to the origin |
| 9 | A buffer with no road | `yeah-debrief.el:401`, `yeah-shell.el:73`, the first-run screen (`yeah-splash.el:211`, `switch-to-buffer-other-window`), any buffer of Emacs itself | no action: the fallback of Emacs | two bands of half the height, both 56 wide (case J) |

Three observations on the table.

- Rows 8 and 9 already do what a phone expects of them: a screen replaces
  the screen before it, or a band takes half the frame. The columns come
  from one thing only, the slots of a side (rows 2 to 7). Row 9 is read
  from the code and case J, not seen on the phone.
- Row 7 is a trap and not a report: no button of the phone's tool bar opens
  a transient today, since the journal's `?` is rebound to the tappable menu
  (`yeah-touch.el:1959-1961`). The menu bar of Emacs and a key typed on a
  hardware keyboard still reach `yeah-journal-menu` (`yeah-journal.el:2073`
  of the fork).
- The fork of `yeah-compose.el` requires the touch layer (`:29-31`), so the
  phone turns a new mode on at the place where that layer installs itself;
  nothing of the desktop loads it.

## 3. Why a second bottom window is a column

Four facts of Emacs, each measured on 31.1 in batch (the cases are in
appendix A).

1. **Side windows of the bottom edge are laid along it, by slot.** The
   manual describes `window-sides-slots` as the number of slots on the left,
   the top, the right and the bottom of a frame, and the windows of the top
   and the bottom run from left to right as the slot grows (the Info node
   `Side Window Options and Functions`). Slot -1, slot 0 and slot 1 on the
   bottom are three windows side by side, 18, 19 and 19 columns wide on a
   frame of 56 (case B56; the odd column goes to the window made first,
   so the shares move by one with the order of the calls).
2. **The height of a side window is spent once.** `window-height` counts
   when the side is made; a second window on the side gets a share of the
   width of the strip and none of the height it asked for. The menu asks 12
   lines and stands on 5 (case A56); the record page asks 45 % of the
   frame and stands on the same 5 (case A56').
3. **A taken slot is reused.** A request for a side and a slot that a live
   window already holds shows the buffer in that window. The default of
   transient asks for the bottom and for no slot, which is slot 0, the
   slot of the composer: the composer leaves the screen (case F). With
   the variable `window-sides-slots` set to one slot a side, a request
   for a second bottom slot does the same: it lands in the window whose
   slot is nearest, the composer's (case E). The function reads the
   variable (`lisp/window.el:1112-1118` of the port's tree, the binding
   of `max-slots`); set as the frame parameter of the same name, the
   limit does nothing (case E'). The option trades a column for an eviction:
   a guard, and not a layout.
4. **A buffer that asks for nothing makes a band.** On the frame of 56 by
   39 the fallback of Emacs splits the page in two bands of equal height,
   both as wide as the frame, above the composer (case J). The stock split
   is not the enemy of the phone; the slots are.

And one fact about the evidence. The verifier of
`the-menu-is-a-bottom-scratch-window` (`tests/check-menu-bottom-window.el`)
asserts the side of the menu window (`bottom`), its cross and the buffer of
the origin; it asserts no width. A window 28 columns wide passes it: the
verifier answers 0 on the tree of `main` (the command of its claim,
2027-01-01). The
claim is green while the screen cannot be read: its stated limit is the
glass ("a batch frame proves the window placement and the keymap roads, not
the finger on glass"), and the column fits under that limit.

## 4. What the ecosystem offers

The owner's premise holds for the packages below and not for Emacs
itself: the packages presume a frame with room, and Emacs carries the
parts.

- **Emacs itself** carries the parts: `display-buffer-at-bottom` makes a
  band as wide as the frame over the page and keeps the side windows where
  they are (case C); `window-sides-slots` caps the slots of a side (case
  E, as a variable); an action function of one's own in `display-buffer-alist`
  sees every buffer before any other rule; `split-width-threshold` and
  `window-min-width` bound what a split may leave; the window parameters
  carry a role from the call to the close. `winner-mode` is already on the
  phone for the edge gesture (`the-winner-forward-follows-an-undo`); a band
  is a change of the window configuration to it, and whether its undo
  carries the parameters of a sheet was not measured here.
- **transient** has the one option to move its menu,
  `transient-display-buffer-action`; its default is the bottom side window
  of row 7.
- **popper** (`karthink/popper`) keeps the popup buffers of a session in
  one popup window that the person toggles and cycles. It names a buffer a
  popup by its mode or its name and advises `display-buffer` for those. The
  model presumes other windows around the popup and says nothing of a
  keyboard dock, of a least size, or of a frame that must not be split.
  What is worth taking is the idea: one slot for every popup.
- **shackle** (`depp.brause.cc/shackle`) is a rule language over
  `display-buffer-alist`. The surfaces of Yeah name their action at the
  call and one module owns the geometry, so the language would add a second
  place to read the same rule.
- **popwin** (`emacsorphanage/popwin`) is the older popup manager: one
  popup window, rules of its own. It lives in an archive of orphaned
  packages.
- **single-window.el** (`jamescherti/single-window.el`) shows every buffer
  in the selected window. That is the replace model for everything, and it
  would take the dock and the sheet away with the columns.

Four passes of a web search (the queries are in appendix C) found no
package that models a phone: a dock under a keyboard, a sheet over a page,
a least size. That is a finding of the search and not a proof of absence.

The verdict: a mechanism of Yeah's own, on the parts Emacs carries, in the
module that already owns the geometry. No new dependency rides the APK. The
policy of the spike is under 80 lines of Lisp with its docstrings.

## 5. The layout the phone needs: three roles and one owner

### 5.1 The roles

The phone keeps three kinds of live windows and no others.

- **The page**: the one plain window. The journal, or the screen that took
  its place: the settings, the wizard, doctor, the list of sessions. A page
  replaces a page by a change of the buffer in the same window, as row 8
  of section 2 does today.
- **The dock**: the composer's bottom side window, slot 0. The only side
  window the bottom edge ever carries.
- **The sheet**: at most one visitor. A menu, the approval question and its
  list, the record page, a transient menu, the help of Emacs. As wide as
  the frame, standing on the dock, as tall as its text.

The sidebar is the one surface outside the three: a left side window on a
frame that has the columns to spare, and a page on a frame that has not
(stage 3).

### 5.2 The invariants

1. Every live window is as wide as the root window. There is no column.
2. The dock keeps its lines while a sheet is open.
3. The page keeps `page-min-height` lines under the sheet, or the sheet
   takes the page's place and the close brings the page back.
4. The sheet takes the lines of its text plus two (its header line and its
   mode line), never more than `sheet-max-share` of the page's lines, never
   less than `sheet-min-height`.
5. A second visitor retargets the live sheet; no second band is made.
6. The roads of the page never choose the window of the sheet.

### 5.3 The algorithm

The names are proposals; the spike of appendix B is the same algorithm
under its own prefix.

```
show-sheet (buffer, select):
  a live sheet exists
    -> lift its dedication, show the buffer there, put the dedication back,
       fit the height again                                   (invariant 5)
  otherwise
    height := min(lines of the text + 2, sheet-max-share * lines of the page)
    height := max(height, sheet-min-height)
    lines of the page - height >= page-min-height
      -> display-buffer-at-bottom, (window-height . height), (dedicated . t),
         the window parameter yeah-sheet                     (invariants 1-4)
    otherwise
      -> the window of the page keeps its buffer in yeah-sheet-origin,
         shows the sheet, carries yeah-sheet                 (invariant 3)

hide-sheet ():
  the window carries yeah-sheet-origin
    -> the origin's buffer returns to the window, both parameters go
  otherwise
    -> delete-window: the page takes its lines back
```

Three details the spike taught, which the wave must keep.

- A dedicated window refuses `set-window-buffer` for another buffer
  (`Window is dedicated to <buffer>`): a retarget lifts the dedication and
  puts it back.
- The fit counts the lines the window will show (`count-screen-lines` with
  the window), not the newlines of the buffer: a row of buttons wraps.
- `frame-width` lags on the batch frame after `set-frame-size`; the width
  of the root window is the measure.

### 5.4 The roads under the mode

| Road | Today (the desktop, and the phone until stage 2) | Under the mode |
|---|---|---|
| `yeah-layout-show-composer` | bottom side window, slot 0 | the same |
| `yeah-layout-show-question` | bottom side window, slot -1 | the sheet |
| `yeah-layout-show` (a page) | the buffer in the main window | the same; the main window is never the sheet |
| A menu, the record page (mobile) | bottom side window, slot 1 | the sheet (stage 2) |
| `transient-display-buffer-action` | bottom side window | the sheet (stage 2) |
| `yeah-sidebar-show` | left side window, 34 columns | the page when the frame cannot spare the columns (stage 3) |
| A buffer with no road | the fallback of Emacs | the sheet or the page by the first entry of `display-buffer-alist` (stage 4) |

### 5.5 The desktop

The mode is a global minor mode, off by default, and the kernel calls its
sheet API only from inside it. A user who installs Yeah in a desktop Emacs
gets the same functions, the same slots, the same claims as at `main`: the
checks of section 9 run each case twice, with the mode off and with it on.
The phone turns the mode on where its touch layer installs itself, and
nowhere else.

### 5.6 The close roads of the phone

A sheet must answer to every road that closes a window on the phone today:
the cross of the menu's own header (`yeah-touch--menu-close`,
`yeah-touch.el:1091`, a plain `delete-window`); the cross of a header
(`yeah-touch--close-window-at-event`, `:1456`), the system back
(`yeah-touch--close-screen`, `:1462`) and the close of the logs and of the
session list (`yeah-touch--close-window`, `:1449`), which all ask
`yeah-touch--window-closable-p` (`:1433`) first; and the undo of
`winner-mode` on the edge swipe. The question refuses a window whose
deletion would leave no plain window on the frame: that is exactly the
sheet that took the page's place. The back still carries a clause for the
recursive edit of the old menu (`:1470-1471`); nothing sets that flag
today. The roads learn one clause: a window that carries `yeah-sheet`
closes by `yeah-layout-hide-sheet`, which brings the page back or gives
it its lines.

## 6. The spike

The policy of appendix B ran in batch on Emacs 31.1, on a frame of the
order of the owner's phone and with the composer open. It is the second
half of `docs/window-layout-spike-2027-01-01.el`; the command is in
appendix A.

| Case | Frame | What was asked | What stood on the frame |
|---|---|---|---|
| G1 | 56x39 | a menu of 6 rows, the composer open | page 56x26, sheet 56x8, dock 56x5; no window narrower than the frame |
| G2 | 56x39 | a question while the menu is open | the same window shows the question; 3 windows before and after |
| G3 | 56x39 | the close | page 56x34, dock 56x5: the lines of the page are back |
| H1 | 56x17 | a menu, the composer open | the page cannot keep 8 lines: the sheet takes the window of the page (56x12) and keeps the buffer of the page |
| H2 | 56x17 | the close | the page is back (56x12), the dock untouched |

The spike proves the algebra and the API on the Emacs of the APK. It
proves nothing of the glass: section 7 says what stays open.

## 7. What this report does not know

1. **The frame of the phone, in columns and lines.** The numbers of
   sections 1 and 6 are an estimate from one screenshot. The keyboard
   changes the frame, and no report of the device says by how much. Stage 0
   measures both.
2. **The thresholds.** Eight lines for the page and four for the sheet are
   the spike's. Whether a journal of 8 lines is a page the owner accepts
   under a menu is a question for the walk, after stage 0.
3. **The soft keyboard and the bands.** Whether the Android port shrinks
   the frame when the keyboard rises, and whether the bands keep their
   lines when it does, was not measured here.
4. **The follow of the journal under a sheet.** The fork of the journal
   remembers the follow of the end on the window
   (`the-journal-follows-the-end-it-shows`). What it does when a sheet
   takes lines from its window and gives them back is not known; the
   device smoke of stage 2 reads it.
5. **A child frame as the sheet.** A sheet in a child frame would cover
   the page without taking its lines: the shape of a native sheet. The
   scroll hint is a child frame that shows one glyph
   (`the-scroll-hint-frame-is-the-arrow`), which proves the frame and not
   the taps, the focus and the keyboard. Stage 5 decides by a walk.
6. **The rows of section 2 that are not reports.** Rows 3, 5, 6, 7 and 9
   are read from the code and the algebra, not seen on a device: the owner
   reported the picker alone.
7. **The undo of `winner-mode` over a sheet.** Whether the edge swipe that
   undoes the opening of a sheet leaves the parameters of the layout whole
   was not measured; the device smoke of stage 2 reads it.

## 8. Where the work lives

The routing is the one rule of `AGENTS-MOBILE.md` of the parent.

| Part | Repository | Record |
|---|---|---|
| The mode, the sheet API, the question road, the main window that skips the sheet, the catch-all entry | yeah: `lib/yeah-layout.el`, a check in `tests/checks/` | a wave by `./scripts/dev wave-next`, with its claim and its control |
| The sidebar on a narrow frame | yeah: `lib/yeah-sidebar.el`; the fork of the payload follows | the same |
| The geometry in the UI report | yeah-mobile: `yeah-selftest.el` | `the-ui-writes-its-diagnostic-report`, amended |
| The menu, the record page, the transient action, the close roads, the mode turned on | yeah-mobile: `yeah-touch.el`, `yeah-journal-details.el`, the place the layer installs itself | the three claims of section 9, stage 2, amended |
| The walk on the device | yeah-mobile | `docs/INSTALL-REPORT-TEMPLATE.md` |

Three facts of the evidence today, read on 2027-01-01.

- `the-menu-is-a-bottom-scratch-window` is `active` in `spec.json`, its
  verifier answers 0, and a column passes it (section 3).
- `the-journal-tap-unfolds-its-row` names the record page "in a bottom
  side window without replacing the journal" and lists "a page that
  replaces the journal on the screen" among its falsifiers.
- In the kernel, `the-question-is-a-visitor-not-a-resident` holds and is
  current in the map (`./scripts/dev map`: verdict unknown, 13 claims
  waiting for a fresh check); `the-layout-owns-the-windows` is `dormant` in
  `spec.json` and absent from the map.

## 9. The plan

Each stage lands green under its own check, and each check has a control
that breaks the subject. Stages 0 to 2 close the report of the owner; 3
and 4 close the other ways to lose the screen; 5 refines the sheet.

| Stage | Repository | What lands | The check that can fail | The control |
|---|---|---|---|---|
| 0. Measure | yeah-mobile | The UI report writes the columns and the lines of the root window and the size of every live window, with the keyboard closed and open; the owner runs it on the phone and the numbers land here | `the-ui-writes-its-diagnostic-report` gains "or omits the geometry of the frame" | a `sed` that drops the geometry from the report |
| 1. The compact layout | yeah | `yeah-layout-compact-mode`, off by default; the sheet API; the question under the mode; `yeah-layout--main-window` skips a sheet; a check on a frame of 56 columns, each case run with the mode off and on; the module's commentary and the documentation that changes | new claim `the-compact-layout-keeps-one-sheet`: no column, the dock keeps its lines, the page keeps its minimum or the sheet takes its place, a second visitor adds no window, the close returns the page; with the mode off, `check-the-layout-owns-the-windows` and the approval visitor answer as at `main` | a `sed` that returns the question to the side slot |
| 2. The phone adopts the sheet | yeah-mobile, after `./scripts/sync-kernel.sh` | The menu and the picker, the record page and the transient action go through the sheet; the cross, the back and the swipe close a sheet by the layout, and the back's clause of the recursive menu goes with it (section 5.6); the mode is turned on where the layer installs itself; the three claims are amended with the decision of section 10 | `tests/check-menu-bottom-window.el` asserts the width (the gap of section 3) and the band above the dock; `check-journal-inline-details.el` and `scripts/check-mobile-windows.el` follow; a device smoke reads the flow of the screenshot, a question beside an open composer, the record page, the follow under a sheet and the undo of the edge swipe (section 7, items 4 and 7) | the controls of the three claims, re-aimed at the new roads |
| 3. The sidebar on a narrow frame | yeah, then the fork | `yeah-sidebar-show` asks the layout: a left window when the frame keeps `page-min-width` columns for the journal beside it, the page with a return when it does not | a check on 56 columns (the list is as wide as the frame; the cross brings the journal back) and on 120 (the side window of today) | a `sed` that returns the unconditional side window |
| 4. The catch-all | yeah | The mode installs the first entry of `display-buffer-alist`: a road that names its role passes, every other buffer becomes the sheet or the page; `yeah-debrief.el:401` and `yeah-shell.el:73` are named and decided | a check that displays ten foreign buffers with no action and finds every window as wide as the frame and at most one sheet | a `sed` that removes the entry |
| 5. The sheet in a child frame (optional) | yeah-mobile | Decided after a walk: the page keeps its lines under the sheet | the claims of the tap, the focus and the keyboard on the device | by the design of that stage |

Stage 1 takes the thresholds of stage 0 as its defaults. The owner places
its wave in the order of `docs/PLAN.md` §18 of the parent.

## 10. The decisions that are the owner's

Taken on 2027-01-01 (the owner's form): the sheet may take the page's
place when the frame cannot spare both (1); the sidebar becomes a page
on a narrow frame (2); the kernel claim `the-layout-owns-the-windows`
wakes with the compact-layout wave (3); stages 0 and 1 start (4).
Stage 1 landed in the parent at `be678d8` (the merge of wave i329,
pushed and installed; its gate answered red only on the journal/31.1
gap that section 7 names, measured green on 30.2 at 1214/1214).  The
numbered decisions below are the reasoning of the day they were
asked.

1. **The fallback.** Two claims say that a visitor never replaces the
   screen that opened it (`the-menu-is-a-bottom-scratch-window`, from the
   walk of 2026-12-29; `the-journal-tap-unfolds-its-row`, from the request
   of 2026-12-31). The owner's words of 2027-01-01: when a window cannot be
   split, open a new one or replace the current one. The plan follows the
   words of 2027-01-01: the band is the rule, the replacement happens only
   where the frame has no room for both, and the close brings the page
   back. The menu of 2026-12-29 broke on a recursive edit whose close
   buttons answered nothing; the sheet closes by the roads the phone
   already answers (section 5.6). Both claims change in stage 2, and the
   change is the owner's to confirm.
2. **The sidebar.** A page on a narrow frame (the proposal) or the column
   of 34 that leaves the journal 22.
3. **The order of the kernel wave** in the parent's plan.
4. **`the-layout-owns-the-windows`.** Wake it under stage 1, or leave it
   dormant.

## Appendix A. The measurements

Every case ran in the dev shell of the parent on 2027-01-01:

```sh
nix develop --command emacs --batch -Q -l <script>
```

The script is `docs/window-layout-spike-2027-01-01.el`. Each case sets a
frame by `set-frame-size`, shows the composer by the kernel's own call,
then asks for the next window exactly as the road of section 2 asks, and
prints `window-total-width` and `window-total-height` of every live
window; a case that changes `window-sides-slots` resets it after itself.
The two roads of today:

```elisp
(display-buffer composer '(display-buffer-in-side-window
                           (side . bottom) (slot . 0) (window-height . 5)))
(display-buffer menu '(display-buffer-in-side-window
                       (side . bottom) (slot . 1) (window-height . 12)))
```

| Case | Frame | The calls | The windows that stood (width x height) |
|---|---|---|---|
| A | 80x25 | composer slot 0; menu slot 1, 12 lines | page 80x19; composer 40x5; menu 40x5 |
| A56 | 56x38 | the same on the frame of the phone | page 56x33; composer 28x5; menu 28x5 |
| A56' | 56x38 | composer slot 0; a record page at slot 1, 45 % | page 56x33; composer 28x5; record page 28x5 |
| B | 80x25 | A, and a question at slot -1 | page 80x19; question 26x5; composer 27x5; menu 27x5 |
| B56 | 56x38 | the same on the frame of the phone | page 56x33; question 18x5; composer 19x5; menu 19x5 |
| B56' | 56x38 | composer slot 0; a question at slot -1 | page 56x33; question 28x5; composer 28x5 |
| C | 80x25 | composer slot 0; two bands by `display-buffer-at-bottom` | page 80x4; band 80x7; band 80x8; composer 80x5: the bands stack, so the policy owns the one slot |
| D | 56 wide | sidebar left of 34; composer slot 0 | journal 22x19; composer 56x5; sidebar 34x19 |
| E | 56x24 | the variable `window-sides-slots` `(1 1 1 1)`; composer slot 0; menu slot 1 | one bottom window 56x5 with the menu; the composer not shown |
| E' | 56x24 | the same value as the frame parameter; composer slot 0; menu slot 1 | composer 28x5; menu 28x5: no limit holds |
| F | 56x39 | composer slot 0; transient's default action | page 56x34; dock 56x5 with the menu; the composer not shown |
| G1 to G3 | 56x39 | the policy of appendix B | section 6 |
| H1, H2 | 56x17 | the policy of appendix B | section 6 |
| I | 56x39 | sidebar left of 34; composer slot 0 | journal 22x34; composer 56x5; sidebar 34x34 |
| J | 56x39 | composer slot 0; `(display-buffer "*Help*")` with no action | journal 56x17; `*Help*` 56x17; composer 56x5 |

A frame set by `set-frame-size` on a batch frame answers a stale
`frame-width`; the widths above are those of the windows.

## Appendix B. The spike

The policy, as it stands in `docs/window-layout-spike-2027-01-01.el`
(copied verbatim); a spike and not the implementation (the names carry
no `yeah-`).

```elisp
(defvar spike-sheet-min 4   "The least height of a sheet, in lines (total).")
(defvar spike-page-min 8    "The least height the page keeps under a sheet.")
(defvar spike-sheet-share 0.5 "The greatest share of the page's height a sheet takes.")

(defun spike-side-p (window)
  (and (window-live-p window) (window-parameter window 'window-side)))

(defun spike-sheet-window ()
  "The live window that shows the sheet, or nil."
  (cl-find-if (lambda (w) (and (window-live-p w) (window-parameter w 'spike-sheet)))
              (window-list)))

(defun spike-page-window ()
  "The plain window that is neither a side window nor the sheet."
  (or (cl-find-if (lambda (w)
                    (and (window-live-p w) (not (spike-side-p w))
                         (not (window-parameter w 'spike-sheet))
                         (not (eq w (minibuffer-window)))))
                  (window-list))
      (user-error "spike: the frame has no page window")))

(defun spike-sheet-height (buffer page)
  "Fit the BUFFER in the PAGE's room: its own lines, at most the share."
  (let* ((need (+ 2 (with-current-buffer buffer
                        (count-screen-lines (point-min) (point-max) nil page))))
         (most (max spike-sheet-min
                    (floor (* spike-sheet-share (window-total-height page))))))
    (min need most)))

(defun spike--at-bottom (buffer alist)
  "display-buffer-at-bottom under the spike's own name, for the report."
  (display-buffer-at-bottom buffer alist))

(defun spike-show-sheet (buffer &optional select)
  "Show BUFFER as the one sheet of the frame; return its window.
A live sheet is retargeted.  A new sheet is a full-width band above
the dock when the page keeps its minimum; otherwise it takes the
page's place and remembers the buffer to bring back."
  (unless (buffer-live-p buffer) (user-error "spike: BUFFER is not live"))
  (let ((live (spike-sheet-window)))
    (if (window-live-p live)
        (progn (set-window-dedicated-p live nil)
               (set-window-buffer live buffer)
               (set-window-dedicated-p live t)
               (when select (select-window live))
               live)
      (let* ((page (spike-page-window))
             (height (spike-sheet-height buffer page))
             (left (- (window-total-height page) height)))
        (if (>= left spike-page-min)
            (let ((window (display-buffer buffer
                             `(spike--at-bottom (window-height . ,height)
                                                (dedicated . t)))))
              (set-window-parameter window 'spike-sheet t)
              (when select (select-window window))
              window)
          (set-window-parameter page 'spike-sheet-origin (window-buffer page))
          (set-window-parameter page 'spike-sheet t)
          (set-window-buffer page buffer)
          (when select (select-window page))
          page)))))

(defun spike-hide-sheet ()
  "Close the sheet: delete its band, or bring the page back.  Return non-nil."
  (when-let* ((window (spike-sheet-window)))
    (if (window-parameter window 'spike-sheet-origin)
        (progn
          (set-window-buffer window (window-parameter window 'spike-sheet-origin))
          (set-window-parameter window 'spike-sheet-origin nil)
          (set-window-parameter window 'spike-sheet nil)
          t)
      (delete-window window)
      t)))
```

The spike leaves two things to the wave: a retargeted sheet keeps the
height of the first (the algorithm of 5.3 fits it again), and a page opened
while the sheet has the page's place meets no page window.

## Appendix C. The queries

Four passes of a web search on 2027-01-01:

- `popper.el emacs popup window management small screen bottom`
- `transient-display-buffer-action small screen emacs android split-width-threshold nil`
- `Emacs Android phone window layout one window at a time popper popwin bottom sheet small screen configuration`
- `"emacs" android phone "single window" layout package display-buffer-alist bottom sheet touch UI best practices termux emacs window management`

The pages read from the results: the repository of popper, the manual of
Emacs on the action functions of buffer display (`display-buffer-at-bottom`
among them), the article on the window management of Emacs by Karthik
Chikmagalur, the repository of popwin, the repository of single-window.el.
