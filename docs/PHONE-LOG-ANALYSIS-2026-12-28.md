# The phone message log of 2026-12-28, read line by line

The owner supplied the echo-area / `*Messages*` journal of the phone
(Yeah Mobile v0.69) on 2026-12-28:
`phone-messages-2026-12-28.log`, 76 lines,
`sha256 c06d57eeb20582f4d2981ac03f3c1648e747e0f347f2e01505b9b3629bfc225a`.
Every distinct line is classified here: what it is, which code echoes it
(file and line in the tree of this repository or its parent), whether a
branch already fixes it, and where the rest belongs.

The build on the phone is v0.69 (the tree of `c226f015`).  Since that
tag-day, `main` of this repository has merged the three fix branches
(`4b887f26` scroll road, `627883ba` session list, `cf4b0a4a` touch
guards; `git merge-base --is-ancestor` answers YES for
`f4cb08eb`, `df6481fd`, `b4f72464`).  Those fixes are real but
**undelivered**: no APK was built from them yet, so the phone still
shows them until v0.70 ships.  (`main` has since moved to `4bdf01d7`.)

The port of the phone is Emacs 31.1 (`build/emacs/configure.ac`,
`AC_INIT([GNU Emacs], [31.1])`); the local reproductions below run on
the host's stock Emacs 30.2 unless named otherwise, and where the
version matters this file says so.  (`build/emacs` lives in the main
checkout `/home/az/Projects/yeah-mobile`, not in this worktree; paths
to it below are relative to that checkout.)

## Reading the log as classes

| Class | Lines | Verdict |
|---|---|---|
| Startup and loading noise | 2-7, 13, 51, 74 | normal |
| Motion and editing echoes | 8, 9, 15, 19, 24, 28, 32, 33, 46, 50, 53, 58, 61, 66, 72 | normal |
| Session and wizard events | 12, 14 | normal |
| Key reaches no binding | 11, 34, 39, 40, 42, 52, 62, 63, 65, 68 | undefined-key, section "Keys with no road" |
| Touch road defects | 17, 29-31, 44, 49/54-57/60/69/70, 76 | three defects, two fixed on main |
| Input method | 16-19 | recursive toggle, own section |
| Editing the payload on the phone | 25-27, 35-38, 47-48, 51 | working clone, own section |
| Approval road | 67, 71, 73 | one by design, one real defect |
| Sidebar tap | 75 | fixed on main (`bfcd750b`) |

## Normal lines, with their source

**`INFO Scraping 19 files for loaddefs...` / `loaddefs-gen: loading file
gptel-anthropic (for cl-defun)` / `Loading .../gptel-anthropic.el
(source)...done`.**  The self-update regenerates the autoloads of the
gptel package: `payload/yeah-mobile/yeah/yeah-update.el:404-408` calls
`loaddefs-generate` on `lib/gptel`; the scraping line is
`lisp/emacs-lisp/loaddefs-gen.el:584-587` wrapped in
`byte-compile-info` (`lisp/emacs-lisp/byte-run.el:756-765` — the two
leading spaces and the `INFO` column come from its `"%-9s"` format), the
loading line is `loaddefs-gen.el:216` (`loaddefs-gen: loading file %s
(for %s)`).  The payload ships 18 `.el` under `gptel/` (counted in
`c226f015`); the scrape's own 19 is one file above the shipped set — the
device directory had outgrown the package, itself a small sign of the
live editing named in the payload-editing section.  Normal otherwise.

**`Loading .../lib/yeah/version.el (source)...done` (3 times)** — the
startup read of the version of the installed kernel.  Normal.

**`For information about GNU Emacs and the GNU system, type C-h C-a.`**
— the standard greeting, `lisp/startup.el:2666`.  Normal.

**`Mark set` (5 log lines, 8 echoes)** — `lisp/simple.el:7504`, the echo of
`set-mark-command`; the port binds `C-;` to it
(`payload/yeah-mobile/yeah/yeah-touch.el:1139`).  Normal.

**`Beginning of buffer` (80 echoes across 11 lines — 62 bare, 15 under
`delete-backward-char`, 3 under `line-move-visual`), `End of buffer`, and their
prefixed forms `delete-backward-char: Beginning of buffer`,
`line-move-visual: End of buffer`, `scroll-up-command: End of buffer`,
`funcall-interactively: End of buffer`** — the boundary user-errors of
the editor, `src/data.c:4158` (`PUT_ERROR (Qbeginning_of_buffer, ...,
"Beginning of buffer")` and its end sibling), echoed with the command
name by `command-error-default-function` (`src/keyboard.c:1049`).
`funcall-interactively:` names the prefix because the failing command
was dispatched through the C `funcall_interactively`
(`src/callint.c:239`) — the dispatcher is the innermost *named* frame
when the failing command is an anonymous lambda from a keymap, which is
exactly what the touch road binds (`yeah-touch--press-keymap`,
`payload/yeah-mobile/yeah/yeah-touch.el:340+`).  These are the
finger walking past the edge of the buffer.  Normal — the sheer count
(13+15+30 in one burst) is what a phone keyboard at a buffer edge looks
like, not a stall loop.

**`Winner undo (1 / 2)`, `Winner undo (1 / 30)`** — `lisp/winner.el:401`
(`message "Winner undo (%d / %d)"`): `winner` restoring the window
configuration after a change (the composer window opening and closing).
Normal; the `/ 30` is the undo-ring depth, not an error count.

**`Quit` (2 lines)** — the echo of `keyboard-quit` (`C-g`).  Normal.

**`Resume the last session (files-20261228-041442)? n`** — the startup
question, `payload/yeah-mobile/yeah/yeah.el:33`
(`(y-or-n-p (format "Resume the last session (%s)? " latest))`).  The
owner answered no.  Normal.

**`Мастер: провайдер записан и загружен`** — the provider wizard's own
completion echo, `payload/yeah-mobile/yeah/yeah-splash.el:734`
(`(message "Мастер: провайдер записан и загружен")`).  Normal — and the
reason it is in this log is the walk of 2026-12-27 recorded at
`yeah-splash.el:513`: the echo is what tells the person the provider
really landed.

**`Loading quail/cyrillic...done`** — the leim autoload of the Cyrillic
package, registered through `lisp/leim/leim-list.el:144-150`
(`(register-input-method ... 'quail-use-package ...)`, the loader spec
consumed by `lisp/international/mule-cmds.el:1498-1501`: `(require
(cdr func))` then `(apply (car func) ...)`).  See the input-method
section for what happened around it.

## Errors the merged fix branches already carry (fixed on main, undelivered to the phone)

### `eq: Args out of range: 99` — twelve echoes, nine positions

Lines 20, 21, 49, 54 (`×3`), 55, 56, 57, 60, 69, 70: the distinct
positions are `18, 94, 99, 101, 157, 159, 162, 166, 168`; the count of
distinct positions is the "nine times" named in the fix commit.  The
shape of the error — `args-out-of-range` carrying **one** number —
reproduces on the host with `emacs -Q --batch --eval '(with-temp-buffer
(insert "ab") (eq (get-char-property 99 (quote keymap)) t))'`: the
signal data is `(99)`.  On v0.69 the call came from the old shape of
`yeah-touch--drag-stayed-on-map` (`git show c226f015:...yeah-touch.el`,
line 282 of that revision):

```elisp
(eq (get-char-property (posn-point end) 'keymap) map)
```

The journal re-renders between press and release; a stale release point
past the shrunk buffer makes `get-char-property` signal inside the
guarded press, and each echo killed the tap the guard was supposed to
keep alive.  **Fixed** by `b4f72464` (merged in `cf4b0a4a`, on main):
`yeah-touch--posn-point-here` (`payload/yeah-mobile/yeah/yeah-touch.el:319-334`)
reads the stale position as gone — `(integerp point)` and inside
`(point-min)..(point-max)` — never as a signal; mirrored from the
kernel's wave i275; `tests/check-touch-event-guards.el` (on the merge)
holds both guards at their borders.

The `eq:` prefix, read from the port's own C (this is 31.1, and its
`./src/emacs` binary runs on the host with `EMACSDATA`/`EMACSLOADPATH`
pointed at the build tree): `eval_sub` records a backtrace frame for a
call **before evaluating its arguments** (`src/eval.c:2616-2618`, with
the argument loop at `:2683-2690`), and `signal` sets
`Vsignaling_function` to the frame **above** the top one
(`src/eval.c:1986-1993`); `print_error_message`
(`src/print.c:1070-1091`, reached from `src/keyboard.c:1100`) prints it
as `NAME: message`.  So when `(get-char-property (posn-point end)
'keymap)` signals inside the argument evaluation of `eq`, the top
frame is `get-char-property` and the one above is `eq` — the echo names
the **caller** of the failing subr, and the defect is never inside
`eq`.  The same rule gives `byte-code:` when the failing call sits
directly in a byte-code form.  What is taken from the C rather than
re-echoed here: batch Emacs prints the plain message and the full
traceback instead of the echo-area prefix, so this attribution chain
was verified in the source and by the traceback shape (`get-char-property(99 keymap)`
first, `(eq ...)` next), not by watching the phone's echo.

### `pixel-scroll-precision-scroll-up-page: Wrong type argument: wholenump, -342`

`build/emacs/lisp/pixel-scroll.el:560-572`: `posn-at-x-y` receives
`(+ tab header (- max-y delta))` — a fling longer than the window makes
that y negative, and `posn-at-x-y` wants a `wholenump`.  The docstring
of the function says in so many words it does not work when DELTA is
larger than the window height; the finger does not read docstrings.
**Fixed** by the same `b4f72464`: `yeah-touch--clamp-page-delta` /
`yeah-touch--install-page-scroll-guard`
`payload/yeah-mobile/yeah/yeah-touch.el:122-154` clamp the delta to
`(window-text-height nil t)` through an around-advice on both page
scrolls, installed with the activation step (`:1308`).

### `yeah-scroll: child frames are not available: "Symbol's function definition is void: set-frame-buffer" -- the hints stay off`

`payload/yeah-mobile/yeah/yeah-scroll.el:213` (v0.69 tree; :232 on
main, beside the fixed call site) emits this
message from the condition-case of the hint setup — and `set-frame-buffer`
was the killer: **no Emacs ever defined it**.  The void-function error
rode the child-frame condition-case, read itself as a refusal of the
port, and switched the edge hints off on a name.  **Fixed** by
`df6481fd` (merged in `4b887f26`): the hint buffer goes through
`yeah-scroll-hints--set-buffer` with `set-window-buffer` on the frame's
root window; `f4cb08eb` moved the enablement onto `yeah-touch-activate`
as a guarded step (on a cold start no frame exists at require time).
The commit records live proof under Xvfb: the old file reproduced both
refusal messages with no frames; the fixed file shows both arrows bound.

### `command-execute: yeah-sidebar-open-at-event must be bound to an event with parameters`

The message is `src/callint.c:608`: a command with `(interactive "e")`
ran with no event in the input.  `yeah-sidebar-open-at-event`
(carried by `forks/yeah-sidebar.el.patch`, the tap keymap of the session
line via `yeah-touch--press-keymap`) was exactly such a command.  The
road that delivers a tap does not always carry parameters, and the
pressed line refused to open.  **Fixed** by `bfcd750b` (merged in
`627883ba` — session-list-ux): the command reads `last-nonmenu-event`,
and an eventless open resolves the line at point;
`check-sidebar-touch` proves it.

## Not fixed on main: the two touch-state nils (wave 2)

### `touch-screen-handle-scroll: Wrong type argument: integer-or-marker-p, nil` (2 echoes)

`build/emacs/lisp/touch-screen.el:239` — the precision branch computes
`(- dy)` (and `touch-screen-scroll`, `:364`, passes
`(nth 3 event)` straight in).  The echo names `touch-screen-handle-scroll`
as the signaler, so the nil was consumed inside its body.  Which exact
subcall — `(> dy 0)`, `(- dy)` or the accumulator's `setcar` — the log
alone cannot separate, and the host's stock 30.2
`touch-screen.el` is not what ran.  The class is what matters: the
port delivered a `touchscreen-scroll` whose delta was nil — a tool
state left behind when the window or buffer under the finger went away.
The candidates in the 31.1 body, narrowed by the echo's type: the
precision arm `(> dy 0)` (`:249`) and `(- dy)` (`:251`), or the
horizontal arm's `(+ accumulator dx)` (`:307`) — which sits **outside**
the `condition-case`, so a nil dx from the port's event walks out of the
function and into the echo area; the conventional arm's `(+ accumulator
dy)` (`:265`) answers `number-or-marker-p` too, but a nil tool reads
`consp, nil` (probed on the host), so the tool was alive and one delta
field was nil.  Nothing on main guards this: `grep touchscreen-scroll`
in `payload/yeah-mobile/yeah/` answers zero.

### `touch-screen-handle-point-up: Wrong type argument: number-or-marker-p, nil` (1 echo)

`build/emacs/lisp/touch-screen.el:1338`, called at `:1817` with
`(cadr event)` — the same nil-tool-state class, the release arm of it:
`number-or-marker-p, nil` names a position (the tool's point), not a
delta; the body compares POINT against buffer positions from `:1344`.

**Wave 2**: a guard in the port's touch road (advice or a shadow
command, in the shape of `yeah-touch--guard-page-scroll`), plus a check
in the style of `tests/check-touch-event-guards.el` that the old nil
shapes still bite.

## Keys with no road — the `is undefined` family

All ten lines share one mechanism: the event arrived, no keymap bound
it, and `undefined-command` (`lisp/subr.el:1301-1307`) echoes
`%s is undefined` with `key-description` of the sequence.  The
bindings of the port's global map were probed on the host
(`emacs -Q --batch`): `Q`, `й`, `ф` are `self-insert-command` there and
`C-<tab>` is nil — so the Cyrillic echoes did **not** come from an
empty global map (see the honest note below), and the hardware keys
have no slot anywhere: `grep volume / break / side-arrow` over
`payload/yeah-mobile/yeah/*.el` names no keymap at all.  The v0.69
`lib/yeah` has no hardware-key road to speak of; each key reaches
Emacs through the port's tables and lands on `undefined`.

Where the events come from (port C code, `build/emacs/src`):

- `<volume-down>` — keycode 25 maps to the name `volume-down`
  (`keyboard.c:5157`, the `lispy_function_keys` table at
  `:5121-5157`); the port intercepts multimedia buttons unless
  `android-pass-multimedia-buttons-to-system` is non-nil
  (`androidfns.c:3677-3686`, default nil — and the doc says there you
  could quit Emacs with volume down; no lisp ever binds it).
- `<1102>` — the owner reads this press as volume-up.  The table maps
  KEYCODE 24 to `volume-up` (`keyboard.c:5155`); 1102 is `0x44E`, and
  on Android `FUNCTION_KEY_OFFSET` is 0 (`keyboard.c:5107`), the named
  table reaches code 337 at most, and the `0x400..` kana block is
  `#if 0`'d out (`keyboard.c:5458-5500`), so 1102 runs past every table
  into the system-key fallback (`keyboard.c:6402-6412`) that interns the
  raw number — which is why the echo shows `<1102>` and not a name.
  Honest note: 1102 is `0x44E`, Unicode for `ю`, and codes 1100-1119 are
  Android's stylus-button block (`KEYCODE_STYLUS_*`) — the device may be
  reporting a stylus button rather than volume-up.  One probe settles it
  (see the open list); this file keeps the owner's reading and records
  the alternatives.
- `<break>` — keycode 121 maps to `break` (`keyboard.c:5121`); nothing
  binds the event.
- `C-<tab>`, `C-c C-v`, `Q`, `Й` — ordinary key events with no binding
  in the buffer's effective keymaps: the compose field binds `C-c C-c`,
  `C-c C-k`, `C-c C-f`, `C-c C-b`, `C-c C-l`
  (`yeah-compose.el:398-402`) — `C-c C-v` is the gap; `Q` is bound to
  `yeah-service-ui-stop` only inside service buffers
  (`yeah-service-ui.el:643,655`), so a `Q` pressed elsewhere echoes.
- `й` / `ф` (2 echoes) — Cyrillic characters that reached a buffer
  whose effective map had no fallback for them.  Where exactly is not
  derivable from the log alone (the stock global map self-inserts
  them — probed above); the placement matters only as a guess, the
  mechanism (`undefined-command`) is established.  It sits beside the
  input-method failure next section: the person was trying to type
  Russian into the session during a broken toggle.

**Proposals to the owner (decisions, not done)** — the port has one
spare multimedia slot per button and the keymap space is free:

- `volume-down` → scroll the journal one page down, `volume-up` →
  page up (or set `android-pass-multimedia-buttons-to-system` to t and
  let Android keep them — the port's own doc offers quit-by-volume-down
  as the third reading);
- `<break>` → `keyboard-quit` (it is exactly what the key means);
- `C-<tab>` → cycle windows / sessions;
- `C-c C-v` in the compose field → voice input — the port already
  names a hardware `dictate` key (`keyboard.c` table, `[319]`), so a
  voice road has a place to grow;
- `Q` outside service buffers → leave unbound and stop typing it is
  also a legitimate answer.

## toggle-input-method: Recursive use, and й undefined before Loading quail/cyrillic

The sequence in the log (lines 15-19):

```
delete-backward-char: Beginning of buffer
Quit
toggle-input-method: Recursive use of `toggle-input-method'
Loading quail/cyrillic...done
line-move-visual: End of buffer
```

The guard is `lisp/international/mule-cmds.el:1548,1569-1570`:
`toggle-input-method` is not reentrant —

```elisp
(defvar toggle-input-method-active nil ...)
(interactive "P\np")
(if toggle-input-method-active
    (error "Recursive use of `toggle-input-method'"))
(let ((toggle-input-method-active t) ...) (activate-input-method ...))
```

and the global key is `C-\` (`mule-cmds.el:164`).  `activate-input-method`
is slow on the first press: for a leim method its slot is
`(quail-use-package . quail)` (`leim-list.el:144-152`), so it does
`(require 'quail)`, then loads `quail/cyrillic` — the whole package
definition — and only then runs `input-method-activate-hook`
(`mule-cmds.el:1505-1507`).  On the phone the first `C-\` found no
`default-input-method` (a fresh install), so `toggle-input-method`
first **opens the minibuffer** to read a method name
(`mule-cmds.el:1580-1585`) — with the flag already bound to t.

**Reproduced on the host** (stock Emacs 30.2, batch; the nix-store
`.elc` of `mule-cmds` refused to provide its feature, so the file is
loaded from the packaged source).  First, the guard fires and the flag
mechanics hold (`/tmp/quail-undef2.el`):

```
$ emacs -Q --batch --load /tmp/quail-undef2.el
R0: emacs 30.2
R1: gtp data=(99)                      ; the single-number shape, once more
R2: ssearch data=(99)                  ; string-search of compat, same shape
```

(the `ssearch` line ran the pre-27 compat body of `string-search`,
`payload/yeah-mobile/compat/compat-28.el:54` — it also signals with one
number; a second writer of the same echo shape, noted because the
payload carries compat and the device may have loaded it); and the
decisive pair — the global flag stuck at t produces the phone's exact
error, and with the flag unwound the next toggle succeeds (`toggle-repro`):

```
$ emacs -Q --batch --load /tmp/toggle-repro.el
R1: Recursive use of `toggle-input-method'
R2: flag after unwind: nil             ; a let-bound flag does not leak
R4a: after first toggle, method=nil    ; (this run had no leim: "Can't
                                       ;  activate input method", see note)
```

with a leim present (the same script on the host's full install):

```
toggle returned, current="cyrillic"    ; a fresh toggle after the failed
                                       ; one works — the guard state is sound
```

So the mechanism is the only one that fits the log order: the outer
toggle sat reading input (the minibuffer prompt, or inside the
activate hook while `quail/cyrillic` was loading) and a second `C-\`
arrived — the phone's hardware key auto-repeat over a slow first load
is the natural sender; the `Quit` line just before fits a `C-g` of the
impatient person.  The inner call hit the guard, its error propagated
out through the minibuffer, and the load that was already in flight
finished — `Loading quail/cyrillic...done` one line later.  After
that, the method still is not **activated** (the activation never
completed), which is why the very next Russian presses answer
`й is undefined` / `ф is undefined` — the person typed Russian keys
expecting a working Cyrillic input, and got the undefined-command
echo.  What remains unproven from this host: which inner road read the
second `C-\` (minibuffer read vs an activate-hook read of the
guidance machinery at `quail.el:2028+`).  That needs one phone probe
(`(key-binding (this-command-keys))` inside a logged wrapper), or
removing the window the fix below closes anyway.  One inner road is
worth naming because the port carries it: `lisp/bindings.el:60-70` puts
`toggle-input-method` on `[mode-line mouse-2]` and `[mode-line mouse-3]`
— a tap on the input-method indicator of the mode line, which stays
reachable while the outer toggle reads in the minibuffer, re-enters the
command through the same guard.  On a phone, taps land where eyes go.

**Minimal fix plan (no code touched here, wave 2)**:

1. In `payload/yeah-mobile/yeah/yeah-touch.el` (the activation road,
   beside `yeah-touch--install-page-scroll-guard` at `:1308`): on the
   first activation, pre-`require` `quail`, register the Cyrillic
   method from `leim-list` and set `default-input-method` to
   `"cyrillic"` — so a `C-\` press is a two-state flip with no load
   and no minibuffer in the middle.  A flip cannot recurse through a
   slow road it no longer walks.
2. Bind the port's own command, e.g. `yeah-mobile-toggle-cyrillic`, to
   `C-\` after that: `(if current-input-method (deactivate-input-method)
   (activate-input-method default-input-method))` — no reentrancy
   window at all, and the `toggle-input-method-active` flag never
   needs to be set twice.
3. Check: a new `tests/check-input-method-toggle.el` — asserts that
   with the package preloaded, two queued `C-\` events end in the
   method off, neither event answered by an error, and that the
   command names it in the echo; the control that bites: remove the
   preload and watch the first press read the slow road (the old
   shape is the failure).
4. The general trap for the trap log (parent `ELISP_BEST_PRACTICES.md`
   §11): on the phone every first autoload is slow and every hardware
   key auto-repeats; any command that loads a library or reads input
   while holding a reentrancy flag is a guaranteed "Recursive use"
   with the finger.

## Editing the payload on the phone

The log shows a working clone on the device:

- `Saving file .../files/.emacs.d/yeah-mobile/lib/yeah/yeah-compose.el`
  — `Wrote` 13 times (lines 25-27, 35-38) and a re-`Loading ...
  (source)...done` (line 51): the person edited the **installed**
  runtime library and reloaded it, live on the phone;
- `Saving file .../files/src/yeah-mobile/payload/yeah-mobile/MANIFEST.sha256`
  — `Wrote` (lines 47-48): there is a checkout of this repository at
  `files/src/yeah-mobile` on the device, and it was touched too.

The risks, in order:

1. **The next OTA overwrites the edits.**  The installed `lib/yeah/` is
   a projection of the payload; an update lays its own files down.
   `MANIFEST.sha256` lists exactly these files as `.el` (149 entries,
   zero `.elc` — `wc -l`/`grep -c` on the file), so the drift is
   hash-visible — but nothing on the phone checks it at startup, and
   `scripts/sync-kernel.sh --check` compares the payload against the
   **parent kernel in this host's checkout**, never against the
   device's copy.  The phone's edit is invisible to every gate here.
2. **The device clone commits drift nobody reviews.**  The
   `forks/*.el.patch` files (`scripts/sync-kernel.sh:131-133`) record
   drift against the host's parent checkout; a phone-side commit in
   `files/src/yeah-mobile` is outside that pipeline.
3. **A half-edited runtime is the worst state**: the 13 saves plus the
   live `Loading (source)` mean the running session was carrying a
   `yeah-compose.el` that exists nowhere else — until its next OTA,
   when it disappears without trace.

**Return procedure to propose (no adb on this host —
`grep -rn adb scripts/` is empty — so the road goes through the
session the phone already has):**

1. On the phone, in its clone: `git -C ~/src/yeah-mobile diff` (or,
   for the installed lib, `diff` against the payload copy — the
   MANIFEST tells whether the installed file drifted from the package).
2. Hand the diff back through the session: paste it into the journal
   or attach it from `M-x yeah-debrief` context — a model that can
   read the phone's buffer can print the patch.  (`yeah-debrief.el`
   already knows the file map of the device — `yeah-debrief--data-home`
   and `yeah-debrief--source-of`, `:78-120`.)
3. On this host the diff lands as a wave: apply to the payload,
   `sync-kernel.sh`, `forks/`, the usual merge gate.
4. **Guard for wave 2 (proposal)**: at startup, check the installed
   `lib/yeah/*.el` against `MANIFEST.sha256` and echo
   `yeah: the installed kernel differs from the package` naming the
   files — so a phone-side edit is loud while the phone still has the
   edit, not silent after the OTA eats it.

## The approval road lines

**`Yeah: The question expired: nobody answered within 600 seconds.`
(2 echoes)** — by design: `yeah-approval-answer-deadline` 600
(`payload/yeah-mobile/yeah/yeah-approval-ui.el:118`), the `run-at-time`
that denies with "no answer within %s seconds" and withdraws with this
note (`:723-749`).  The kernel wave i252 (parent `waves/wave-i252.json`)
is the claim that owns this behaviour — the view that outlives its
question closes and takes its note to the echo area.  Working.

**`byte-code: Buffer is read-only: #<buffer *Yeah Approval*>` (1
echo)** — the approval view buffer is deliberately read-only
(`yeah-approval-ui.el:10,51` — the commentary names the read-only
preview), and its updates wrap with `inhibit-read-only`
(`:351,623`).  Something else wrote it from a byte-code lambda — the
prefix is the top-level form that failed, not a named command — and
the person felt it as an error beep on a tap or a timer.  The
candidate is a late write on the expiry/withdraw path after the view
redrew.  **Wave 2**: find the writer (a phone repro is one tap: open a
question, let it expire, watch whether the read-only error follows),
wrap it with the view's own inhibit or route its note to the echo area
like `yeah-approval-ui--withdraw` does.  Read-only is right; the
error echo is the rough edge.

## Lines this analysis cannot fully explain

Recorded so nobody later mistakes them for closed:

1. **`<1102>`** — kept as the owner's volume-up reading; the sender is
   unresolved between that, a stylus button (`KEYCODE_STYLUS_*` live in
   1100-1119) and `0x44E` = `Ю` arriving as a raw code.  One probe
   settles it: press volume-up (and separately the stylus button) and
   echo `last-input-event`.
2. **The inner road that hit the recursion guard** — the guard, the
   slowness of the first activate and the non-leaking flag are proven;
   which read consumed the second `C-\` is a strong inference, not a
   local reproduction.
3. **The buffer behind `й`/`ф`/`Q` "is undefined"** — the mechanism is
   `undefined-command` (`subr.el:1306-1307`); the stock global map
   self-inserts all three (probed), so the presses happened under a
   local/overriding map with no fallback.  Which map needs a phone
   repro.
4. **The exact line inside `touch-screen-handle-scroll`** that signalled
   `integer-or-marker-p, nil` — narrowed to `:249/:251` (precision arm)
   or `:307` (the horizontal arm, outside the `condition-case`); the
   stock 30.2 file on this host is shaped differently, and only the
   phone's own event carries which field was nil.
5. **The writer behind the read-only `*Yeah Approval*` error** —
   byte-code context only; candidate named above, unproven.
6. **Closed here on re-reading:** the leading `INFO` on the `Scraping`
   lines is `byte-compile-info` (`lisp/emacs-lisp/byte-run.el:756-765`),
   whose `"  %-9s%s"` format defaults its type column to `INFO` — see
   the normal-lines section.

## Summary: every error line, its status, its wave

| Log line (count) | What | Where it echoes | Status | Wave |
|---|---|---|---|---|
| `eq: Args out of range: N` (12) | stale drag position in guarded press | yeah-touch.el (v0.69 :282) | **fixed on main** `b4f72464`/`cf4b0a4a`, kernel i275 | undelivered until v0.70 |
| `pixel-scroll...wholenump, -342` (1) | fling longer than the window | pixel-scroll.el:560-572 | **fixed on main** `b4f72464` | v0.70 |
| `yeah-scroll: child frames...set-frame-buffer` (2) | void function read as port refusal | yeah-scroll.el:213 (v0.69) | **fixed on main** `df6481fd`+`f4cb08eb` | v0.70 |
| `command-execute: yeah-sidebar-open-at-event...` (2) | eventless tap on `"e"` command | callint.c:608 | **fixed on main** `bfcd750b` | v0.70 |
| `touch-screen-handle-scroll: integer-or-marker-p, nil` (2) | nil delta field in a live tool, stock road | touch-screen.el:249/251/307 | **open** | wave 2 |
| `touch-screen-handle-point-up: number-or-marker-p, nil` (1) | same class, release arm, nil position | touch-screen.el:1338,1817 | **open** | wave 2 |
| `toggle-input-method: Recursive use` (1) | reentrant toggle during slow first activate | mule-cmds.el:1548-1583 | **open**, fix plan above | wave 2 |
| `й/ф/Й/Q/C-<tab>/C-c C-v/<break>/<volume-down>/<1102>` (10) | event with no binding | subr.el:1306-1307 | **open** — hardware keys have no slot in the payload at all | wave 2, owner picks bindings |
| `byte-code: Buffer is read-only: *Yeah Approval*` (1) | late write to a read-only view | yeah-approval-ui.el | **open** — read-only is by design, the error echo is not | wave 2 |
| `Yeah: The question expired...600 seconds` (2) | answer deadline | yeah-approval-ui.el:118,749 | by design (kernel wave i252) | — |
| `Beginning/End of buffer`, `Mark set`, `Quit`, `Winner undo`, `line-move-visual:`, `delete-backward-char:`, `scroll-up-command:`, `funcall-interactively:` | boundary and editing echoes | data.c:4158, simple.el:7504, winner.el:401 | normal — the phone walking its edges | — |
| `Scraping/loaddefs-gen/Loading version.el/C-h C-a greeting` | startup and self-update | yeah-update.el:404, loaddefs-gen.el:216,586, startup.el:2666 | normal | — |
| `Мастер: провайдер записан и загружен`, `Resume the last session...` | wizard and startup question | yeah-splash.el:734, yeah.el:33 | normal | — |
| `Saving/Wrote yeah-compose.el (13) + MANIFEST.sha256 + Loading (source)` | live payload editing on the device | installed lib + device clone | **drift risk**, return procedure above | wave 2 (startup MANIFEST check) |

## Commands of the reproductions (host, 2026-12-28)

```sh
# the single-number args-out-of-range shape:
emacs -Q --batch --eval '(with-temp-buffer (insert "ab") (eq (get-char-property 99 (quote keymap)) t))'
# → Args out of range: 99 ; data (99)

# the recursion guard fires, and the let-bound flag does not leak:
emacs -Q --batch --eval '... (let ((toggle-input-method-active t)) (toggle-input-method))'
# → REPRO: Recursive use of `toggle-input-method'
# a fresh toggle after the failed one succeeds (R2/P3 above)

# the stock global map self-inserts Cyrillic and Q; C-<tab> is nil:
emacs -Q --batch --eval '(global-key-binding ?й) ...'
# → й=self-insert-command Q=self-insert-command C-tab=nil

# key-description of the numeric events:
emacs -Q --batch --eval '... (key-description [1070]) ...'   # → [ю]
```

(The batch `require` of `mule-cmds` needed the source load — the
nix-store `.elc` refused to provide the feature — recorded here because
the next person will hit it too.)
