# Changelog

What changed for the person who holds the phone.  Newest first; ISO
dates; one section per release; one bullet per user-visible change,

written as what changed and why in one breath.  The release notes and
the `*mobile*` page of the parent site quote this file verbatim: a
fact is said once at the source and copied elsewhere.

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## v0.90 — 2027-01-02

- The unfolded details of a tool call scroll with the finger again:
  their arguments and result are reading text, not one screen-sized
  button.  The compact row still opens them, and a small Close control
  folds them back.
- The journal carries a scroll thumb on its right edge; the far edges
  of the frame rise at rest, and the unfolded block names the tool
  and the command first.
- The sessions sidebar opens fast — it reads the header and the tail
  of each journal on the light index — and opens a session where its
  journal lives; a session whose journal is gone, or whose project
  cannot be named, says so instead of opening into nothing.
- The kernel follow fix rides the mobile fork, and the payload kernel
  rides the parent main at 422cec6 (v0.25.0, waves i327–i355).
- Installs as a regular update over v0.70+ — the key and the sessions
  stay.

## v0.89 — 2027-01-01

- The sessions sidebar reads the header and the tail of each journal
  instead of every record, so the list opens fast; a session file
  with a torn last record no longer breaks the list or errors on
  open (waves i336, i339).
- The phone turns the compact layout on: the model picker, the app
  menu, the journal menu and the record page open as the one sheet of
  the frame — as wide as the screen, above the input field, never a
  column beside it; when there is no room, the sheet temporarily takes
  the screen and the close brings it back (stage 2 of the windows
  plan — the «выбрать модель» column is gone).
- The sessions list becomes a full-screen page on a narrow frame: the
  journal keeps its 53 columns, the list takes the whole screen, and
  the close brings the conversation back (stage 3).  The list opens
  fast — it reads the header and the tail of each journal instead of
  every record — and marks the session the journal is reading right
  at open.
- A session file with a torn last record no longer breaks the list
  and no longer errors on open: the reader skips a line that does not
  parse and keeps the readable records.
- The kernel rides the parent main at 2cdba17 (waves i329, i330, i332,
  i336, i337, i339): the compact layout, the tolerant session reader,
  the cheap sessions index, the copy-key walker and the default output
  budget ladder.

## v0.87 — 2027-01-01

- The phone turns the compact layout on: the model picker, the app
  menu, the journal menu and the record page open as the one sheet of
  the frame — as wide as the screen, above the input field, never a
  column beside it; when there is no room, the sheet temporarily takes
  the screen and the close brings it back (stage 2 of the windows
  plan — the «выбрать модель» column is gone).
- The kernel rides the parent main at b8dfcc36 (waves i328, i330,
  i331): a stale-edit refusal gets one safe retry instead of dying
  mid-answer, the launch of a live task names its child, and the
  journal gate stays green on the pinned 31.1 (the copy-key walker
  reads both transient shapes).

## v0.86 — 2027-01-01

- The UI report names the frame's geometry: the columns and the lines
  of the root window, the frame's pixels, and one row per live window
  (buffer, side, slot, columns, lines).  Run it twice — with the
  keyboard closed and with it open — and the two reports name both
  states; the thresholds of the compact layout are set from these
  numbers (stage 0 of the windows plan).
- The kernel rides the parent main at ac2be1c (waves i329–i330): the
  compact layout ships dormant until the phone turns it on, the
  approval list retargets a sheet window by the sheet's own road, and
  the journal gate is green on the pinned 31.1 again.

## v0.85 — 2026-12-31

- The kernel rides v0.24.0 (waves i313–i326): the unattended driver
  holds the whole chain instead of dying after the first turn; the
  output-budget checkpoint writes the handoff file at 65 percent, so a
  run hands over a state file instead of dying mid-sentence;
  journal-query answers with a compact timeline and an anchor cursor;
  grep names the files it skipped; write returns the version it wrote;
  and the Paseo provider stopped timing out on the phone — the service
  no longer builds its data home under a read-only store and the wire
  names its failures instead of a masked parse error.
- A tap on a journal row unfolds the record in place; the record page
  has its own window, the typing pulse rides the last row, and the
  follow reads the window it has — the follow is remembered on the
  window.
- The payload carries no compiled elc and the manifest paths match the
  sync road, so a rebuild cannot ship stale compiled artifacts.

## v0.84 — 2026-12-30

- A session replay no longer duplicates the answer that was streaming
  when the session was saved: the streamed text commits as the history
  the screen already showed, and the replayed record lands as its one
  canonical row, reconciled by the journal id instead of becoming a
  second assistant message.

## v0.83 — 2026-12-30

- The kernel rides v0.23.0 (waves i311–i312): the agent's reads ignore
  foreign file name handlers — a local package's handler (openwith) can
  no longer launch an external viewer out of the model's own read path —
  and prompts strip text properties at the composer, the queue boundary
  and the serializer, so an Org-formatted prompt no longer inflates a
  432-byte message past the queue limit.
- A body button wraps as a whole instead of breaking mid-label: every
  space inside a label is a no-break space that carries its own face and
  help-echo (rebuilt character by character — `string-replace` drops the
  properties at the replaced spaces), so the filled pill stays one
  painted stage and `word-wrap` moves the button to the next line whole.
- Installs as a regular update over v0.70+ — the key and the sessions
  stay.

## v0.82 — 2026-12-30

- A fling that reaches the beginning or end of the journal no longer
  rings the boundary signal for every remaining animation frame.  On
  this port the bell is the vibrator, so the repeated «End of buffer»
  road felt like a buzz that would not stop; the scroll now treats the
  edge as an edge and still lets real errors signal.

## v0.81 — 2026-12-30

- Install the scroll collector guard when scroll hints are enabled, not
  when they are disabled.  v0.80 carried the helper but missed the mode
  activation branch, so the advice never reached pixel scrolling.

## v0.80 — 2026-12-30

- Pixel scrolling now runs with a command-local garbage-collector
  budget and restores the normal collector when the command returns.
  The live profile showed collector pauses dominating scroll latency;
  this keeps the pause out of the finger's gesture without changing the
  app's standing memory policy.

## v0.79 — 2026-12-30

- Switching a service buffer to another session now clears its rendered
  transcript as well as its projection and cache.  The phone had shown
  the previous conversation while the active journal held only the new
  session's model record, so the visible history could belong to a
  session that was no longer open.

## v0.78 — 2026-12-30

- The journal starts in a compact minimal preset: auto-grants, routine
  bookkeeping and reasoning stay out of the live transcript, repeated
  tool calls are coalesced, and each tool row carries one semantic icon,
  a short command, its state and duration.  A tap opens a read-only
  details buffer with the full arguments and result read lazily from the
  JSONL journal and masked for secrets.  The Settings screen cycles
  Minimal, Conversation and Audit, and `v` still switches the current
  journal to the full audit view.
- Streaming answers no longer rebuild the whole journal on every chunk:
  the assistant text is accumulated outside the canonical records, the
  record list grows at a stable tail, and the incremental projection
  cache stays intact.  The main buffer no longer carries hidden tool
  bodies, so long journals have fewer overlays and GC pauses while
  scrolling.
- Android projects opened from the app-data parent now share the durable
  `HOME/files` root used by the service, and the startup `default-directory`
  is `HOME`; new and resumed sessions no longer split across two project
  hashes.

## v0.77 — 2026-12-30

- Icons now come from one semantic action registry and are checked
  against the bundled Symbols Nerd Font Mono.  The journal headings and
  quiet lines use the shipped semantic glyphs, header verbs collapse to
  their icon with the readable word in the tooltip, and the session list
  shows a status icon without a duplicate word when the font is ready.
  Action icons inherit the button's own foreground and background,
  including hover, instead of painting a separate white tile.
- The toolbar gained a New session button; the Agent button opens all
  durable sessions with New session and Restart agent, and the sidebar
  keeps New session as its first road.
- The model segment of the mode line opens a model picker.  Service
  placement changes the model through `session/set_config_option`;
  attached placement changes `gptel-model` and journals the choice.
- The agent can be restarted without losing the session history: the
  service or attached controller is rebuilt with the same session id,
  replay is reconciled by journal ids, duplicate prompts are suppressed,
  and stale disconnect errors are cleared.
- Provider keys are kept per provider, survive a cold UI start, and are
  protected from file reads, greps, discovery and tool-result leaks.
  The key field is a larger boxed target rather than two literal
  brackets.
- C-SPC belongs to the Android system layout switch; C-; remains the
  Emacs mark chord.  Auto-allowed permission notes stay beside their
  tool calls instead of collecting at the end of an Activity.

## v0.76 — 2026-12-29

- The agent in a separate process reaches its turn from the phone
  (wave F, stages 2–3): the service placement is the Android default,
  the child starts through the port's launcher (kernel wave i307) and
  loads its model init, and its sockets now live under the app's files
  directory (`HOME/.local/share/yeah/run`, kernel wave i309) instead of
  the cache Android may clear. The composer sends `session/prompt`,
  steering sends `session/steer`, Stop sends `session/cancel`; the
  child's permission question opens the UI's approval view and the
  person's answer returns; a running service turn shows Stop in the
  toolbar and the header strip, and the composer opens for a service-ui
  journal.
- The kernel rides v0.22.0 (waves i305–i309): xwidgets in the default
  Emacs, the public extension contract v1, the service child program,
  keyless local accounts with structured provider failure classes, and
  the Android sockets under `files/`.
- The forward button follows a back step: the toolbar buttons and the
  edge swipe bind `last-command` around winner, so forward answers
  after back instead of «Previous command was not a winner-undo».
- Installs as a regular update over v0.70+ — the key and the sessions
  stay.

## v0.75 — 2026-12-29

- The agent opens again: the service placement starts its child through
  the launcher the port ships (kernel wave i307 — no more
  `/proc/self/exe`), and the clean child now loads its model init — the
  payload's `gptel` load-path, `gptel`, `gptel-openai` and `yeah-gptel`,
  then `settings.el` — so it binds its socket instead of dying on
  `(require 'gptel-openai)` and leaving the phone with «no service on
  …sock». If the service still cannot start, the Agent falls back to the
  attached placement instead of returning to the splash with the error.
- Header buttons answer the finger and the stylus: the button keymap
  binds the raw `touchscreen-begin`/`touchscreen-end` events directly
  (the press records, the release runs the command only for the same
  touch on the same button within the click fuzz), so the doctor's
  Refresh/Tests/Font, Back and the cross respond again; the mouse road
  stays for a mouse.
- One button is one highlight: every header button carries its own
  `mouse-face` specification, so a stylus hover lights the one button
  under the nib instead of the whole concatenated strip.
- The kernel rides the main through wave i307 (the service child
  program, the extension contract v1, Emacs 31.1 with xwidgets).
- Installs as a regular update over v0.70+ — the key and the sessions
  stay.

## v0.74 — 2026-12-29

- The agent runs in a separate process by default: the app opens the
  agent in a clean child Emacs (the service placement, wave F stage 1)
  and the UI only renders the journal and reads the finger, so a long
  turn no longer shares the main thread with input and cursor. Sessions
  resume through `session/load`; the wiring rides the new kernel
  `yeah-service-open`.
- The journal keeps up with the run: the fork carries the kernel's
  incremental projection, the render-only-moved-blocks cache and the
  tail follow again (the drift that reverted them is gone), so a long
  session no longer pays a full O(N) fold every half second; a record
  appended to a session pushes a refresh, so a sent message appears at
  once instead of waiting for the poll; and a stall record with the
  phone's gc/awake/sleep breakdown is accepted by the schema, so the
  refresh timer no longer dies silently after the first stall.
- Icons: `yeah-look` locates the bundled `NFM.ttf` the APK ships (the
  kernel also names `SymbolsNerdFontMono-Regular.ttf`), so the icon
  gate can open on the real display; the probe `scripts/probe-icons.el`
  names what the display actually carries.
- Header buttons: the close keymap answers a raw touchscreen tap beside
  the mouse road, so a finger tap the port does not translate still
  fires the button; the probe `scripts/probe-buttons.el` separates a
  dead tap from a dead command.
- The kernel rides v0.21.0 (waves i286–i304): the person's language,
  the responsive journal, the usage that attests the served model, and
  `yeah-service-open`. The Qwen preset speaks the Token Plan endpoint
  the key actually belongs to.

## v0.73 — 2026-12-29

- The interface and the agent speak English by default. A new
  **Language** row in Settings switches every surface to Russian —
  the splash, the buttons, the menus, the hints, the diagnostics and
  the agent's own answers — and the choice persists in settings.el
  across restarts and payload updates. Switching back is one tap.
- The first-run screen, the key form and the provider wizard speak
  the selected language too; their strings moved out of the app's
  bootstrap into the shared catalog, so a translation update reaches
  them with the payload, without a new APK.
- The settings template ships an empty API key instead of a
  placeholder word; a phone that upgrades keeps its old settings,
  and the placeholder is still recognized until the key is re-saved.

## v0.72 — 2026-12-29

- The APK installs on modern Android: the build rides build-tools 35 with 16 KB zipalign (`-P`), so the native libraries align for the 16 KB-page devices of Android 15+ — the refusal the v0.69 build met on GrapheneOS and LineageOS is gone.
- Every release passes an install-readiness gate before it publishes: a compressed `resources.arsc`, a missing `lib/arm64-v8a`, a `versionCode` that does not grow past the previous release, and a changed signing certificate are each refused. The gate's negative control is proven — every mutation refused, the intact APK passes (claim `install-gate-continuity`, ADR 0001).
- The download is verifiable: the release carries a `.sha256` asset and the signing-certificate fingerprint, so «the key changed» tells apart from «the download broke» — the two looked identical in the v0.69 Android 17 refusal.
- A device smoke script (clean install / over-previous / launch, naming the `INSTALL_FAILED_*` cause) and a reporter template (error, sha256, model/ROM, `PAGE_SIZE`, abilist, previous version) ship for the phone walk.
- Installs as a regular update over v0.70+ — the key and the sessions stay.

## v0.71 — 2026-12-29

- The endless buzz is dead: the sidebar pointer follower passed a frame where `window-list' names a window, and its repeating idle timer rang the bell — the phone's vibrator — on every tick until a force stop (2026-12-29).  The follower asks for windows now, a broken tick disarms it instead of ringing, and the session list header answers Обновить and Закрыть without the error.
- *Yeah Sessions* leads with «+ Новая» — a new session is the first verb of the list, not a hunt through the sidebar; the refresh rides its registry glyph; the close is the cross of every touch screen at the right border, and it always answers: back to the origin, out of a closable window, or aside.  The sidebar closes with the same cross, not the word.
- The tool bar carries three new buttons: «Логи» opens one list with Сообщения, Ошибки and Предупреждения — the whole journal and its error and warning lines, read the way Emacs itself marks them; «Назад» and «Вперёд» walk the window history through winner, the road the Android system gesture will not hand over at the screen edge.
- The waiting approval in the dressed mode line keeps its tap: the kernel's state icon moved the road off index zero, and the phone lost the raise on the dress (check-look reddened on both the host and the 31.1 stand).
- The scroll hints rest while you scroll and rise over the window when it stops, and the scroll event itself allocates nothing and touches no frame — the fling runs clean.
- Icons ride by default: the kernel at 8677e98 (i274–i281) decorates the journal lines, the session states and the header verbs, and the icon gate asks a character, not a string.
- Installs as a regular update over v0.70 — the key and the sessions stay.

## v0.70 — 2026-12-29

- The finger's scroll shows the edge arrows at last: the port's own `touch-screen-scroll` command is named in the hint set, and the arrow frames bind their buffer through a function that exists — the ghost `set-frame-buffer` silently killed the hints on every phone (the message log of 2026-12-28).
- The session list tells the truth: opening a new session moves the sidebar marker at once, the read session carries its own ground (not a lone glyph), the pointer highlights exactly the line under it, and *Yeah Sessions* answers Обновить and Закрыть from its header like the sidebar does.
- Icons ride by default on Android: the auto policy now asks whether the bundled Symbols Nerd Font registered, instead of refusing before the font ever shipped in the APK; session states wear the registry's icon beside the word, and the whole status word lives in the tooltip when the column is narrow (kernel waves i274–i276).
- The registry is one point of truth: the header verbs gained their kinds (close, refresh), and no UI file spells a glyph name by hand — an audit check holds every entry against the codicon table the APK carries.
- A drag that ends where the screen no longer exists reads as a gone drag: the intermittent «Args out of range» of the phone's log came from the press guards asking a stale position, in both the kernel and the touch layer (wave i275).
- A fling longer than the window scrolls the window instead of failing: the pixel-scroll page commands are clamped, so the swift swipe no longer swallows itself in a «wholenump» error.
- The keyboard settles: C-\ flips the layout warm (the recursive-use refusal and the first dead Cyrillic letters came from the cold first activation asking a prompt), and a letter typed into the approval view answers with words instead of a read-only error.
- The agent inside rides the kernel at f0c2047 (i274–i276).
- **Signing key rotated (2026-12-29).** The previous key was destroyed by a git pull in a sibling checkout; no copy survived. v0.70 is signed with a new key and **cannot update over v0.69 or earlier** — Android will refuse the install (signature mismatch). Uninstall the old app first, then install v0.70 fresh. Sessions and API keys stored in the old app are lost; re-enter them after install.
- The tracked `keystore` symlink is removed from git; the key directory is now a real ignored directory that git can never clobber again.

## v0.69 — 2026-12-28

- The composer's Send is a real button inside the input field: the empty field says «Введите сообщение для модели…», the read-only footer stays out of the prompt, and a reopened session keeps its composer attached to the journal on the screen.
- The journal tool bar says «Написать» and never Send; the composer's tool bar carries neither Send nor Input, because the button lives in the field. The Splash and the journal root carry no fake close; a close button appears only where a window can close, and settings, doctor, session list and sidebar return to the screen that opened them.
- Doctor carries an explicit refresh button, the OTA button is named «Обновить агент», and body buttons, menu rows, session lines and sidebar rows answer finger and stylus through the same guarded touch road.
- Installs as a regular update over v0.68 — the key and the sessions stay.

## v0.68 — 2026-12-27

- The mode line of the journal dresses again and names its refusal: the dress takes the kernel's whole pulse — the eight arguments of the BELOW wave — and an error inside the pulse stands as words, never as an empty line.
- `delegate` ships its first agents: the worker, researcher and reviewer presets ride the payload, and the generated init registers them — the tool no longer answers «the agents are: none».
- A provider wait survives the phone's suspension: the silence and total bounds count the seconds the main thread ran, so a turn frozen in the background resumes instead of dying as «did not answer within 360 seconds» (the kernel's wave i271).
- The stall record names what the silence was: the seconds the garbage collector spent and the seconds the system was awake and asleep.
- The scroll hints use `if-let*`: the obsolete-macro warning at every child start is gone.
- The agent inside rides the kernel at 5e564a0 (i271, i272 — the press of a pressed header button feeds the touch road).
- Installs as a regular update over v0.67 — the key and the sessions stay.

## v0.67 — 2026-12-27

- The mode line names its refusal: an error inside the pulse stood as an empty line — the silence read as a broken app (the report of 2026-12-27 with the screenshot). Now the refusal is written in the line itself and the full reason rides to the messages: the phone either shows the pulse or says what broke it.
- The agent inside rides the kernel at be8bd5b (i270).
- Installs as a regular update over v0.66 — the key and the sessions stay.

## v0.66 — 2026-12-26

- The journal of the phone carries the surfaces of its kernel: the ux polish of the session surfaces — `w` copies the body of the section at point, and the session surfaces read the way the kernel's own do (i260–i263).
- The agent inside rides the kernel at dba573e (i260–i269): the handoff survives the spent budget, the walk of the screens walks its service again, and lib passes checkdoc whole.
- Installs as a regular update over v0.65 — the key and the sessions stay. If the installer calls the package broken, download again over the direct link: a truncated download is the usual cause, and the sha256 on the site must match.

## v0.65 — 2026-12-26

- The phone starts again: the init the app writes at every start carried a stray closing paren (v0.64 answered «Invalid read syntax: ")", 18, 46» and died before Emacs read anything), the paren is gone, and the build now reads the generated init itself — an init the reader refuses refuses the build.
- Installs as a regular update over v0.64 — the key and the sessions stay.

## v0.64 — 2026-12-26

- The mode line tells the truth about a run that is gone: a question the run left behind — by Stop, by a cancel, by the death of the app — no longer keeps the journal reading `awaiting-approval` forever. The kernel now settles every unanswered question at the word that ends the run, and a session that is opened after its app died is marked so before the first screen is drawn. The spinner and its clock live while a question genuinely waits.
- The journal of the phone carries the kernel's appearance waves at last: the prose reads in the Fira pitch with its headings, quotations and code, the lines breathe, and the composer, the session list and the sidebar wear the families the kernel shipped — the six forked files were carried onto the current kernel instead of drifting beside it, and every fork's drift is now a recorded patch that the kernel sync refuses to break silently.
- The «Разрешение» button walks the road the queue names: one question takes its view, more than one opens the list of every question the person still owes. The strip's button blinks with the kernel's blink phase while a question waits — no second timer of its own.
- The mode line keeps the kernel's grants word and its blink; the dress falls back to the plain pulse whole.
- The first window answers with the brand: the boot preloader covers the cold start with the logo until Emacs draws.
- The finger gets arrows: while a scroll runs, the edge arrows show at the far edge, a tap rides to the beginning or the end, and any other gesture hides them again.
- The stylus slide answers the pressed header button instead of the one the finger rested on.
- A pick in the sidebar opens the session's journal instead of nothing.
- The theme line in settings is replaced whole: the prefix edit glued new words to the old ones.
- The symbols of the journals ship in the APK: the typographic dashes and arrows draw from the bundled set, not from the device's fallback.
- The agent inside carries kernel v0.19.0: a model the session cannot run is refused with the model that really runs — the selector returns to the truth; one launcher starts every child Emacs, so the evaluation road survives the installed package; the handoff of a spent budget settles instead of fighting a missing path; the front page of the site is a short pitch, and the details live on the pages of their own.
- Installs as a regular update over v0.62 — the key and the sessions stay.

## v0.62 — 2026-12-26

- The tools of the phone speak the network: `ssh`, `scp` and `ssh-keygen` are built for the phone — until now they were x86-64 binaries the phone could not run — `curl` carries its libcurl inside with the CA bundle of the payload, and git ships its https remote, so `git clone` over https works on the phone. The release build had never rebuilt them: three of its guards skipped a tool that already existed, openssh needed seven answers about bionic before it compiled for the phone, and the static curl was neither read where the build puts it nor installed for git to read. SSHFP records are not verified on the phone: the lookup behind them rides the internals of a resolver bionic does not expose.
- The release carries its sources as a clone: `files/src/yeah-mobile` on the phone is a shallow checkout with origin on the public repository, and `git pull` there plus a restart updates the agent.
- The tool bar is one purple stage again: white glyphs on the brand stage, no pill under the icon — the verdict of the owner with the screenshot; the pills of v0.61 were a change nobody wanted.
- The agent inside carries kernel v0.18.0. The permissions of the person are a thing they can see: the approval question asks one line and unfolds the paperwork behind `d', the ledger of the standing grants shows every allow rule and takes one back by a tap, and the answer `a' for a tool covers its next call — the key of a grant is the thing the action acts on, not the text of the command, which is why the phone kept asking again. Emacs Lisp runs in the living Emacs behind one explicit grant and in a child Emacs that is always there; the prose of a message reads as prose; three screens that did not open — the composer's add file, the shell, the trash restore — open now, the composer's two repairs carried into the phone's own composer.
- Installs as a regular update over v0.61 — the key and the sessions stay.

## v0.61 — 2026-12-24

- The tool bar buttons look like buttons: every icon draws a rounded pill of the brand with transparent margins on both axes, and the bar itself wears a darker stage — the buttons no longer read as one glued strip.
- A confirmation never replaces the screen: the question appears in a window of its own — the way a scratch window appears — the journal and the input stay where the person left them, and the window disappears the moment the answer is given.
- The answers in the question take one line each, with a stage of their own: a row of answers was a row of mis-taps.
- The «Разрешение» button gets the icon v0.59 announced: a white shield with a check, drawn in the set's own style.

- Installs as a regular update over v0.60 — the key and the sessions stay.

## v0.60 — 2026-12-24

- The mode line of the journal dresses up: the left stage carries the live indicator, the elapsed time and the state; the right stage carries the model and the token usage; each stage closes with the curved NerdFont caps the APK's own font draws, and a narrow screen drops the model before it ever drops the state — the line always fits the phone.
- The dress is the phone's own: the kernel keeps its plain pulse (the owner's decision of 2026-12-24, a person's Emacs may carry its own mode line), and `yeah-look-dressed` nil returns the plain pulse whole; the waiting approval keeps its tap.
- The mark itself becomes the logo: the lilac Y with its circles stands without the disc, on the splash and on the launcher icon, and the background the Y floats on is the page behind it, not a circle the mark carries.
- The body of a tool result reads as a block: the background behind the whole output, the way a source block of Org reads, and a result that is a diff paints its lines — added green, removed red, hunks dim.  The diff is recognized by its hunk headers, never by a plus in a log, and both paints answer `yeah-presentation-blocks` and `yeah-presentation-diffs`.

- Installs as a regular update over v0.59 — the key and the sessions stay.

## v0.59 — 2026-12-24

- The «Разрешение» button ships its own icon: a white shield with a check on the brand stage, drawn in the set's own style — the button stops being the one bare word on the bar.
- The answer buttons of the approval view wear the same brand stage the tool bar and the header buttons wear: one paint on every button a finger presses, so the question never reads as a second interface.
- The journal strip's «Разрешение» names the count too — «Разрешение ·2» — the same label on every surface that asks.
- The agent inside carries the kernel's presentation waves: the journal speaks with semantic markers, the tool line says how much it holds, the transcript centers in wide graphic windows, and the plain pulse is a kernel decision.
- Installs as a regular update over v0.58 — the key and the sessions stay.

## v0.58 — 2026-12-24

- The tool bar carries «Разрешение» while a confirmation waits: the button stands first on every screen — the journal may be closed, the confirmation still calls — the count rides the label when more than one waits («Разрешение ·2»), and a tap opens the oldest question. Answering hides the button, and the rules the person grants are remembered, so the same question does not come back in this Emacs.
- Safe reads stop asking on the phone: a tool that only looks — `run-status`, `journal-query` and every tool that declares the risk `read` — runs without a question, and a grant the person already gave answers from the standing rules. The walk of 2026-12-24 met two questions that never needed asking, and the first of them was empty.
- The agent inside is v0.17.0 with the approval wave i223: the approval view holds every waiting question (a second question no longer replaces the first), the answer buttons answer finger and stylus, and «Allow always» is remembered on the interactive road.
- Installs as a regular update over v0.57 — the key and the sessions stay.

## v0.57 — 2026-12-23

- Swiping across the middle of the screen only scrolls: the screen history moved to the edges, where Android keeps it — a drag from the left edge walks back, one from the right edge walks forward, once per gesture.
- A swipe that starts on a button no longer fires that button: touch buttons answer on the release, and they draw as filled pills instead of outlines whose one-pixel boxes the port drew displaced from their text.
- Saving the provider wizard returns to the screen the person came from; an error on the form keeps the form for the fix.
- «Сообщения» opens the message log from the phone's menus — the road that does not touch the minibuffer.
- The agent inside is v0.17.0: a second pick of the same session focuses its journal instead of opening a twin, stall records stay quiet in the transcript, and icons stay text on Android unless a verified font opts in.
- Installs as a regular update over v0.55 — the key and the sessions stay.

## v0.55 — 2026-12-23

- Opening the agent works again after the key is configured: the layout hook now accepts the same two arguments as the road it follows, so setup no longer stops with «Wrong number of arguments».
- Installs as a regular update over v0.54 — the key and the sessions stay.

## v0.54 — 2026-12-23

- The tool bar now follows the screen: Home, Agent and Sessions stay everywhere, journal and composer add Input and Send, and Stop appears only while the active turn is alive.
- The toolbar menu opens the phone's tappable menu — journal actions in a session, app actions elsewhere — instead of the port's keyboard-facing context menu.
- The Agent button carries the Yeah Y mark and opens the session list when no journal is open; a chosen session opens its journal, and an empty list offers a new session.
- Home is the first toolbar button, and the journal strip no longer duplicates the Sessions button.
- Installs as a regular update over v0.53 — the key and the sessions stay.

## v0.53 — 2026-12-23

- The tool bar icons are visible: the port draws alpha as white inside the tool bar, so the transparent 48×48 glyphs of every build became solid white squares (v0.51 and v0.52); the icons now carry the brand stage (#3D3D6B) baked in — opaque purple with the white glyph on top — and the build refuses a transparent icon from now on.
- Installs as a regular update over v0.52 — the key and the sessions stay.

## v0.52 — 2026-12-22

- The tool bar buttons carry their icons: the brand stage (#3D3D6B) is painted by the activation itself — the style function existed since the 2026-12-21 walk, but only the test called it, so v0.51 drew seven blank buttons on the port's light bar and the white glyphs drowned; a theme load re-asserts the stage, and the user-paths gate now bites when the wiring is lost again.
- Installs as a regular update over v0.51 — the key and the sessions stay.

## v0.51 — 2026-12-22

- The agent inside is v0.17.0: a model request whose origin buffer died while it ran — a cancel, a temporary continuation — is settled with one structured error in the records instead of «Selecting deleted buffer» crashing a process sentinel; the request now walks a persistent buffer of its own.
- An error the provider names reaches the journal as the error it is: an `(error . "message")` of gptel passes through instead of wrapping into «unsupported gptel response shape».
- Installs as a regular update over v0.50 — the key and the sessions stay.

## v0.50 — 2026-12-22

- The pinch of the phone stops at the walls: the text scale now cannot leave -4…+8 steps, so a careless two-finger zoom no longer puts the transcript at a gigantic or a microscopic height with no way named back.
- The live turn no longer dies on a raw byte: a stream chunk that splits one multi-byte character used to ride the next request and end the whole run on «json-value-p»; the request road carries valid UTF-8 now, the same wall the journal and the wire already own.
- The debrief writes its report on Android: the report and the handoff dump go under the platform's temporary directory instead of a hard /tmp the phone does not have, so a half-alive Emacs still leaves the report on the disk.
- A prompt no longer ends in «Selecting deleted buffer»: the journal takes no paint on a closed display buffer, and a model request whose buffer died is settled with one structured error in the records instead of crashing a process filter.
- The splash names the build and the Agent again: the stamp rides at lib/yeah/version.el, where the bootstrap puts it, but the splash read it from beside lib/ since v0.41 — every release phone answered «Сборка dev · Агент неизвестно» while its APK carried both stamps; the user-paths gate stages the stamp where the phone keeps it now, so the gate walks the real load.
- The version stamp is read from the phone layout: the splash, the doctor and the settings answer the version of the build they run, not the one beside lib/ of the APK.
- The diagnostics render to the end: the tool bar probe counted its items in a scope that closed before the frame line read them, and the doctor died with «Symbol's value as variable is void: items»; both probes ride in one scope now.
- The doctor's «Tool bar» line answers the native bar again — it looked for the custom panel v0.41 removed and always asked for action on a healthy build.
- Installs as a regular update over v0.48 — the key and the sessions stay.

## v0.49 — 2026-12-21

- The splash names the build and the Agent again: the stamp rides at lib/yeah/version.el, where the bootstrap puts it, but the splash read it from beside lib/ since v0.41 — every release phone answered «Сборка dev · Агент неизвестно» while its APK carried both stamps. The user-paths gate stages the stamp where the phone keeps it now, so the gate walks the real load.
- The diagnostics render to the end: the tool bar probe counted its items in a scope that closed before the frame line read them, and the doctor died with «Symbol's value as variable is void: items»; both probes ride in one scope now.
- The doctor's «Tool bar» line answers the native bar again — it looked for the custom panel v0.41 removed and always asked for action on a healthy build.
- Installs as a regular update over v0.48 — the key and the sessions stay.

## v0.48 — 2026-12-21

- The build answers its artifact: the stage is born empty on every build, the APK carries a manifest written from the files it actually ships, and a new gate after signing checks the packaged APK itself — payload byte for byte, manifest, no nested layer, every elisp parses — before the build may say OK. v0.47 was built twice in one stage and the phone read the stale layer: «End of file during parsing» on every start.
- The phone verifies its own payload: the bootstrap hashes the copied tree against the APK's manifest and, when a file differs, writes an init that says so instead of dying nameless; logcat tag YeahMobile names every broken file.
- The init file is written atomically — to a temporary file, checked for the IO errors PrintWriter swallows, then swapped into place — so a killed write can no longer leave half an init behind.
- Installs as a regular update over v0.47 — the key and the sessions stay. Reinstalling v0.47 does not help: the broken file is inside that APK.

## v0.47 — 2026-12-21

- The wizard repairs a broken settings file: when settings.el does not read — the unbalanced file of the walk answered «Открыть агента» with a bracket error, and the wizard answered «файл не менялся» — the wizard now writes a fresh file from the template with the typed key, and keeps the broken one as settings.el.broken-TIME.
- The phone stops buzzing: the half-second refresh timer stays silent on a hidden frame and swallows an error in one beat — the error bell no longer rings every half second after the app is closed, until a force stop.
- The header strip cannot break redisplay: an error inside it renders an empty strip, never an error loop.
- Installs as a regular update over v0.46 — the key and the sessions stay.

## v0.46 — 2026-12-21

- The session list answers a tap: a session opens where it is tapped — finger or stylus alike (the list answered only a keyboard RET, which the phone does not have, so the same session hung on the screen for ever).
- The sidebar carries its own «Обновить» and «Закрыть» buttons in its header line.
- The strip stops following every window: the agent window keeps its own four buttons — Сессии, Ввод, Стоп, Меню — and a foreign window carries none; the splash, the settings, the composer and the sidebar keep their own headers.
- The stylus is answered: every header button binds both mouse buttons and the press, and the global header-line winner binding that swallowed pen taps is gone (the strip buttons only worked by finger).
- The native tool bar gets one full off-on cycle after the map is finished — the port builds its tool-bar view once, and v0.43–v0.45 stayed invisible on the phone despite the green doctor.
- The doctor speaks text first and its verdict second, and carries a tool-bar probe: mode, position, frame lines and map items in one line — lines 0 with the mode on mean the frame holds no tool-bar window at all.
- The ask follows the screen: «Ввод» takes the composer to the journal displayed in the window, not to whichever journal sits first in the buffer list — the second prompt of the walk of 2026-12-21 went to a session the screen was not showing, which is why its answer never appeared until the session was reopened.
- Tapping a session in the sidebar switches the agent window to that session.
- Installs as a regular update over v0.45 — the key and the sessions stay.

## v0.45 — 2026-12-21

- The splash names the Agent beside the build: «Сборка v0.45 · Агент 0.16.0 · Emacs 31.1 …» — the person sees which kernel the payload carries without opening the doctor; the splash gate refuses a build whose version.el lost the agent stamp or whose splash stopped rendering it.
- Updates work again: the payload manifest matches the files it lists — v0.41–v0.44 shipped a stale manifest and the updater honestly refused every update (default-safe did its job; a v0.44 phone was stuck on the last good payload until this build).
- Installs as a regular update over v0.44 — the key and the sessions stay.

## v0.44 — 2026-12-21

- Key combinations work with the Russian layout now: the letter rides the layout, the chord rides the position — Yeah Mobile translates each Cyrillic chord to the Latin key of the same physical spot (C-с becomes C-c, C-ц becomes C-w), so Ctrl/Meta chords from the modifier bar and from a physical keyboard fire in both layouts; plain Russian text carries no modifiers and stays text.
- C-SPC holds the mark again: the port delivered the key release as a second keypress, and the second consecutive set-mark-command turned the selection off the moment Space went up — the release is no longer relayed (the port bug lives upstream too; the report goes to the tracker).
- The build gate holds the chords: the translation table has its own check (step 4.6), a broken table fails the build, and the check proves it can fail.
- Installs as a regular update over v0.43 — the key and the sessions stay.

## v0.43 — 2026-12-21

- The native tool bar is back at the bottom: the regression was the v0.37 style pass that re-derived the tool bar window on every theme change (`modify-frame-parameters` of `tool-bar-position` after the bar was mapped) — the port dropped the window and never rebuilt it, while the doctor kept reporting «mode on, 7 items, icons resolve». Now the map and the position are set once before `tool-bar-mode` turns on, and a style pass paints the face and nothing else.
- The header strip stays for the agent screen and the other screens — it complements the bar, it does not replace it.
- The build gate holds the tool bar: the user-paths walk now checks the map items and that a style pass never moves the bar, so the v0.37 regression cannot return silently.
- Installs as a regular update over v0.41 — the key and the sessions stay.

## v0.42 — 2026-12-21

- The button strip lives in the header line of every screen now — Агент · Сессии · Ввод · Меню · Назад · Сплэш, always at the top: the header line is the one thing this port renders reliably («← Назад» appeared there), while the native tool bar and a side-window panel both stayed invisible.
- The bottom «← Назад» duplicate in the provider wizard is gone: the header road home is the one road.
- «?» inside the agent opens a tappable menu (Спросить, Ввод, Правка, Стоп, Просмотр, Прочее) instead of the transient that errored on the phone — every journal command is one tap now.
- Installs as a regular update over v0.41 — the key and the sessions stay.

## v0.41 — 2026-12-21

- Every screen is re-enterable now: the profile question («Выберите профиль сессии») kills its view whatever exits it — a stale read-only view used to turn every later «Открыть агента» into «Buffer is read-only».
- The splash names a different action per button: with the key configured there is one «Открыть агента», not two — the dead twin of the second one ate the taps.
- «← Назад на главную» sits in the header line of the provider wizard and of the settings screen: the way home is visible without scrolling, and the preset picker lost its dead end.
- The build now walks the main user paths of the app (splash, wizard, open, second open, send, settings, profile question) by tapping the real buttons in batch Emacs — gate step 4.5, a broken path stops the build.
- The tool bar is back and visible: a one-line panel of custom buttons (Агент, Сессии, Ввод, Отправить, Стоп, Назад, Сплэш) always sits at the top of the screen — the native tool bar never drew its buttons on the port; «Назад» is the screen history (winner-undo).
- The splash shows the real build version instead of «Сборка dev».

## v0.40 — 2026-12-21

- The journal no longer fills with hours-long «main-thread-stall» records on every return to the app: the phone's OS hides the window before it suspends the process, and the heartbeat (the 0.5-second refresh timer) now says nothing across a hidden window — a real freeze of a visible screen is still named, with its milliseconds.
- «Открыть агента» opens the agent as a whole screen now: the session list shows beside the transcript, the input field shows under it, and the cursor waits in the input — the system keyboard rises at once, resumed sessions included.

## v0.39 — 2026-12-21

- The touch activation is bulletproof: the tool bar map and its mode run first, every decoration is guarded separately, and failures are named in the doctor — one failing step used to abort the whole activation, and the bar drew with no items at all.
- Horizontal swipes are the screen history now: swipe left rolls the layout back (winner-undo), swipe right rolls it forward; the mode-line taps join the same history.
- The splash keeps a single settings entry: «Настройки» holds the provider wizard, the raw elisp file and the reset — three buttons that all opened the same page are gone.
- The wizard says «Провайдер» and its back button says «Назад».
- A settings key line holding a symbol (an auth-source name copied from the gptel manual) names the road out instead of bare lisp.
- Installs as a regular update over v0.37 — the key and the sessions stay.

## v0.37 — 2026-12-21

- The wizard is a form now: fields draw as inputs between brand brackets and accept typing — the buffer-level read-only made every tap answer «Buffer is read-only», so the key could not be entered at all; the fence markers grow with the text.
- «Настройки ключа» opens the wizard; the raw elisp file keeps its own «Файл настроек» button; splash buttons sit two per row so more of them fit on the launch board.
- A visual settings screen rides in the payload: theme, the C-SPC owner, the long-press delay and turn notifications — each row applies at once and persists; the raw file stays one tap away.
- The wizard validates its candidate before the file changes; every settings write is atomic (temp file, then rename) and stamps the lexical-binding cookie.
- The tool bar gains «Сплэш» and re-derives its window on every style pass; buttons without an image stay textual, and the map is rebuilt at activation and after every theme change.
- winner-mode is on by default: the mode-line taps undo and redo the screen history instead of cycling buffers.
- The doctor names the tool bar state: mode, map items, whether the icons resolve.
- The update fetch retries three times before naming GitHub silent.
- Installs as a regular update over v0.36 — the key and the sessions stay.

## v0.36 — 2026-12-21

- The tool bar keeps its buttons even when the images are missing: items fall back to text labels, and the map is rebuilt at activation and after every theme change — the 2026-12-21 walk drew a bar with no buttons at all.
- «Новые настройки» on the splash: a broken settings.el is backed up with a timestamp and recreated from the template, and the provider wizard opens.
- The provider wizard validates its candidate before it replaces the file and keeps the old file when the candidate does not load; every settings write is atomic (temp file, then rename).
- The doctor names the tool bar state: mode, map items, whether the icons resolve.
- The settings template carries the lexical-binding cookie.

## v0.35 — 2026-12-21

- The tool bar reads its icons on every theme: the bar is the brand-coloured stage and the white glyphs sit on it — on a light bar they drowned into six plain squares (the walk of 2026-12-21).
- The icons travel in the agent payload now: «Обновить» delivers new icon art without reinstalling the APK.
- The app starts without the lexical-binding warning: the generated init.el carries the cookie on its first line.
- «Обновить» keeps the stamped build version: the splash shows the installed release instead of dev after a payload update.
- The splash names the thing: an event-logged execution environment for an LLM agent — a Lisp machine with an oracle, a Unix environment and a setup guide, one application.

## v0.34 — 2026-12-20

- The provider wizard offers nine dialects out of the box: Z.ai (chat completions and Responses), OpenAI, Anthropic, Google Gemini, DeepSeek, Qwen — DashScope, MiniMax and local Ollama — with hosts, endpoints and starter models prefilled.
- Ollama is configured without an API key; every cloud dialect still refuses an empty key.
- Picking a dialect in the wizard opens its form again: the button actions stopped swallowing the callback's argument, so «Wrong number of arguments» is gone.
- The tool bar icons really reach the Android filesystem: the build rebuilds the APK's `assets/directory-tree` after the icons are staged and packs it uncompressed — v0.30–v0.33 carried the files, but the Android VFS could not see them.
- Installs as a regular update over v0.33 — the key and the sessions stay.

## v0.33 — 2026-12-20

- «Провайдер и модели» on the splash: a wizard picks the API dialect, the host, the endpoint, the models and the key, and writes them into settings.el as readable code — the key stays out of the wizard's block on every rerun.
- The splash buffer now survives «Открыть агента»: an error of the setup lands back on the splash with its reason, and the splash stays reachable as a normal buffer (the menu gained «Сплэшскрин» and «Провайдер и модели»).
- The splash logo is a circle of the brand colour instead of a square.
- The tool bar buttons draw their white icons again: v0.32 drew six empty slots, because the icon lookup never looked for PNG.
- «Отправить» sends the draft from any screen and opens the composer first when there is none; C-c C-c from the journal rides to the composer too.
- «Обновить» on the splash updates the agent over the air from GitHub — no reinstall for Elisp changes; settings.el and the sessions stay.
- The profile question is three tappable buttons («Билд», «План», «Авто») — nothing to type; the profile in the header carries its capital letter.
- The bundled tools really reach the PATH now: git, ssh, scp, ssh-keygen and curl land in the application's bin directory under their real names on first start, and eshell and the shell tooling see them — v0.30–v0.32 carried the binaries but never wired them, because the bootstrap patch failed to apply on rebuilds and was corrupt on a fresh clone.
- Installs as a regular update over v0.32 — the key and the sessions stay.

## v0.32 — 2026-12-20

- The tool bar is the agent itself, on every screen: six buttons — Агент, Сессии, Ввод, Send, Стоп, Меню — work from the splash and the settings, not only from the journal.
- Send on the tool bar sends the draft with the same command as C-c C-c, right under the field the person types in — a tool bar that hides when the person leaves the journal was a tool bar the splash could not answer.
- The sessions sidebar opens on the tool bar, and picking a session in it always opens the composer of that session — a resumed session included, not only a fresh one.
- The zoom, the theme, the doctor and the backup moved into the context menu (Меню), one Yeah section among the editing verbs.
- The agent inside is v0.16.0 with wave i198: RET in the sidebar opens the composer of any session.
- Installs as a regular update over v0.31 — the key and the sessions stay.

## v0.31 — 2026-12-20

- The agent inside is v0.16.0: a question that needs no tools — a greeting, a direct question — is answered on the first ask, in one round-trip.
- The thinking streams into the transcript while the model writes it, and an answer the kernel recovered from a draft is named as recovered on the wire.
- The layout of the doctor, the settings and the splash keeps one geometry on every screen.
- The splash earns its keep: the branded buttons, the key status and the version lines live on the first screen.
- Installs as a regular update over v0.30 — the key and the sessions stay.

## v0.30 — 2026-12-19

- The package now carries the Linux tools the agent needs on the phone: git (local operations), the openssh client (ssh/scp/ssh-keygen) and curl with TLS — installed in the package itself, on the PATH from the first start, no separate installer.
- The shell tooling of the agent works against these: project git operations, ssh to servers, page fetches.

## v0.29 — 2026-12-19

- A quiet startup: the obsolete-macro warnings from the vendored transient are gone (migrated to the starred names), the nerd-icons glyph tables load from their data directory, and the latest session resumes without the y-or-n question.
- Installs as a regular update over v0.28 — the key and the sessions stay.

## v0.28 — 2026-12-19

- The key is entered through a form with the input method — no lisp editing; the settings file remains for advanced edits.
- Per-buffer text zoom rides in every tool bar (A+ / A−), next to the doctor, the backup and the theme buttons with their own drawn icons.

## v0.27 — 2026-12-19

- Signed with a private key: the shared development keystore of the port is retired.
- The splash gains «Резервная копия»: the settings file copies into a folder of your choice and comes back on a fresh install — the key now survives uninstall forever.

## v0.26 — 2026-12-19

- The agent key rides on the backend: the trimmed key is written through the accessor setf — the request carries a clean Bearer header, no username prompts.

## v0.25 — 2026-12-19

- The first screen is a touch dashboard: large buttons for the agent, the key and the diagnostics; no timer jumps anywhere.
- The settings file survives the restart — the paste of the key is trimmed and wired into the backend, so the API stops answering 401 with a username prompt.
- Fira Code-16 is the default face and Fira Sans the interface one; JetBrains Mono and Inter remain bundled.

## v0.23 — 2026-12-19

- Pixel-precision scrolling: the transcript and every buffer glide under the finger instead of jumping line by line.
- The faces ship wired in the generated init: JetBrains Mono for buffers, Inter for the interface, the text shaped through HarfBuzz.

## v0.22 — 2026-12-19

- Full TLS inside Emacs: GnuTLS 3.8.5 with gmp, nettle, tasn1 and p11-kit is built into the package through ndk-build — https requests to the API now arrive.
- HarfBuzz 7.1 — proper text shaping; libpng, libjpeg-turbo, giflib and libxml2 join the build for images and html.
- Fonts: JetBrains Mono (buffers) and Inter (interface) ship in the package under the OFL, with full Cyrillic.

## v0.21 — 2026-12-19

- The splash carries the logo again: the image path missed the `lib/` of the payload layout, and the Y rendered as blank.
- The turn rule of the transcript is ASCII on Android: the system font lacks the box-drawing glyph, and a line of tofu is not a rule.
- The doctor is honest on the phone: the artifacts directory is created at start (was UNAVAILABLE), the service Emacs and the memory cgroup are N/A on Android.

## v0.20 — 2026-12-19

- The first start no longer dies with «End of file during parsing»: four lost closing parens restored in `yeah-product.el`, and the generated `init.el` is balanced again.

## v0.16 — 2026-12-18

- The splash gate: every build carries the splash screen, and the check breaks the pipeline when it is lost.

## v0.14 — 2026-12-17

- The touch UI layer in the package; v0.15–0.16 carried the splash through to the signed APK.
