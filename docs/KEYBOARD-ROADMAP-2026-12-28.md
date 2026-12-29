# The keyboard roadmap of the phone

The v0.69 journal (2026-12-28) echoed a row of keys as `undefined':
the hardware keys of the phone arrive at Emacs with no owner, and the
person's thumb reads the echo as a broken device.  This document names
what the port really sends for each key, what the payload binds today,
and the options with their price and risk.  It assigns nothing: every
binding below is a decision the owner makes, wave by wave.

Sources of the claims, all in `build/emacs` of the port (Emacs 31.1,
the tree the APK builds):

- `src/keyboard.c:5113-5182` — `lispy_function_keys[]` under
  `#ifdef HAVE_ANDROID` (`FUNCTION_KEY_OFFSET 0`): the Android keycodes
  the port names as events.
- `src/keyboard.c:5403-5458` — `lispy_multimedia_keys[]`:
  `volume-mute`, `volume-down`, `volume-up`, and the mic row.
- `src/androidterm.c` — the keysym road of the on-screen keyboard:
  text commits arrive as character events (`nchars == 1`, the
  `MULTIBYTE_CHAR_KEYSTROKE_EVENT` branch), and a key with no char
  lookup falls to `NON_ASCII_KEYSTROKE_EVENT` carrying the keysym —
  which is how `<1102>` (ю, U+044E) appeared in the journal when no
  name mapped: the display of an unnamed keysym event is its number.
- `src/androidterm.c:6998-7012` — `android-quit-keycode`, default 25
  (`KEYCODE_VOLUME_DOWN`): the port's own use of one hardware key.
- `src/androidfns.c:3677-3686` —
  `android-pass-multimedia-buttons-to-system`, default nil: the volume
  keys reach Emacs unless the person flips it; `EmacsView.java:547-580`
  shows the Java side consulting it before `super.onKeyDown`.

## What the payload binds today

`grep` over `payload/yeah-mobile/yeah/` for `volume`, `<break>`,
`C-<tab>`, `C-c C-v`: no binding anywhere.  The keys are free; the
`undefined` echo is Emacs' `Fundefined` (`lisp/simple.el`) naming that
free space — an honest echo, not a crash.  The journal lines the echo
explains: `<1102> is undefined`, `<volume-down> is undefined`,
`<break> is undefined`, `C-<tab> is undefined`, `C-c C-v is undefined`,
`Q is undefined`.

## The keys, their events, and the options

### volume-down (keycode 25, event `<volume-down>`)

The port already spends this key: a double press runs `keyboard-quit`
via `android-quit-keycode` (default 25).  The journal shows a single
press answering `undefined`.

1. **Bind to `keyboard-quit` outright.** Price: two lines in
   `yeah-touch.el`.  Risk: overlaps the double-press road and the
   system volume nobody can reach on a phone with no other volume UI
   in Emacs — wrong trade.
2. **Bind to the scroll road** (`scroll-up-command` /
   `pixel-scroll-precision-scroll-up-page` of `yeah-scroll.el`).
   Price: two bindings.  Risk: steals the system volume the thumb
   expects from the hardware; the person loses the OS mixer inside
   the app.
3. **Hand the keys to the system**: `(setq android-pass-multimedia-buttons-to-system t)`
   in `settings.el` (one active line; `yeah-settings.el` could carry a
   row).  Price: no new key owned by Emacs.  Risk: the quit-by-volume
   road of the port dies with it (its docstring says so) — the person
   must know the other road home.
4. **Owner decides.** Nothing in the journal asks for a specific use;
   this is the honest default until the owner names one.

### volume-up (keycode 24, event `<volume-up>`)

Same table, same pass-to-system flag, no port-side use.  Same four
options; whichever owner choice wins for volume-down should win here
for symmetry (a half-owned pair reads as a broken key).

### break (keycode 121, event `<break>`)

Android `KEYCODE_BREAK` is the assist/F-key row on phones; the event
name rides `lispy_function_keys[]`.  Emacs history binds `<break>` to
`keyboard-quit`.

1. **Bind to `keyboard-quit`.** Price: one line.  Risk: on a Samsung
   the key is the Bixby/assist row — a long press there calls the
   assistant before Emacs sees anything, so the binding is half
   reachable; harmless half though.
2. **Leave it.** The echo is the truth of an unowned key.
3. **Owner decides** after one probe on the device: what the key is
   physically on the owner's phone names the only sensible owner.

### C-<tab> (the journal's `C-<tab> is undefined`)

Tab with Ctrl; the port sends `TAB` plus the control modifier.  The
emacsen tradition spends C-<tab> on frame cycling (`other-frame`),
`completion-at-point` variants, or tab-bar switching.  On the phone
the tab bar of `yeah-layout.el` is the living surface.

1. **Cycle the tab bar** (`tab-next`/`tab-previous`).  Price: two
   bindings.  Risk: tab-bar mode is not the shape the phone layout
   uses today — check `yeah-layout.el` before promising anything.
2. **Cycle the windows** (`other-window`).  Price: one binding.
   Risk: low; overlaps `winner` roads the touch layer already walks.
3. **Leave it free for a chord the owner names later.**
4. **Owner decides** — the journal does not say what the person meant
   when they pressed it.

### C-c C-v

A prefix chord (C-c) with a letter — the journal shows nobody owns it
in the payload.  The natural candidates on this phone are
`yeah-version`-adjacent verbs (the `v` of version) or the view verbs;
`C-c C-v` is also a reserved-looking shape per the Emacs convention
that `C-c C-<letter>` belongs to modes.  **Owner decides**; binding a
chord nobody pressed it for is guessing with a keymap.

### The letters Q, Й (and the `<1102>` of ю)

Not defects.  A read-only surface answers an unbound ordinary key with
the `undefined` echo — the journal printed `Q is undefined` and `Й is
undefined` in surfaces the person walked with the keyboard raised;
special-mode suppresses insertion, the echo is the designed answer.
The insert-error road of the approval buffer is fixed separately (see
`fix(approval)`: letters answer with words there now).  For the SYSTEM
Cyrillic layout the phone also sends already-Cyrillic keysyms/chars;
`yeah-touch--qwerty-cyrillic` translates the modifier chords
(C-c, M-c, the i206 road), and plain letters that name nothing stay
the echo they were.  If the owner wants plain Cyrillic to insert in a
special buffer, that is a policy decision, not a bug — and quail's
`russian-computer` now flips warm (see `fix(input)`), which covers the
typing road the person actually walks.

## What is NOT here

No binding was added by this document.  Each option above carries its
price and its risk and stops at "owner decides" — the keymap of the
phone is the owner's instrument, and an agent that binds a hardware
key in silence steals a key the owner may want for the OS.
