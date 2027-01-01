# The surfaces of the OS: the reading of the tree and the plan

Date: 2027-01-01. Trees read: yeah-mobile `main` at `4de78c7c` (the
tree moved three times during the reading: `9d699b2c`, `cd496ecd`,
`4de78c7c`), its build tree `build/emacs` of Emacs 31.1 and the APK
`artifacts/yeah-mobile-v0.87-arm64.apk`; yeah `main` at `3e1086b`. The
payload projects the parent at `b8dfcc3` (`KERNEL.sha`), and
`lib/yeah.el`, `lib/yeah-service-ui.el`, `lib/yeah-product.el`,
`lib/yeah-bridge.el` and `scripts/agent-task.el` are identical between
`b8dfcc3` and `3e1086b` (`git diff --stat` is empty), so the lines of
the kernel named here are the lines of the phone.

Status: a reading and a plan. Nothing below is implemented, and nothing
was measured on a phone. A line marked [read] was read in the trees
above on the date of the title, with its command in appendix A. A line
marked [external] comes from the public documentation of Android,
linked in appendix B; none of it was run. A line marked [hypothesis]
closes in the walk of section 8. The sources of Emacs are cited at the
paths of its `emacs-31.1` branch; the files the patch changes are read
after the patch.

## 0. In short

The owner asked for three surfaces: a widget on the home screen, a
widget on the lock screen, and a window over every application that
takes a quick line wherever the person is, and for whatever else embeds
the agent in the operating system (section 1).

All three can be built, and none of them carries the agent. The APK is
the Emacs port built with `javac`, `aapt` and `d8`, without Gradle; a
new class compiles by being added to the patch (section 2). The port
already owns the road a surface needs: an `Intent` reaches
`EmacsOpenActivity`, which runs the bundled `emacsclient` against the
server the bootstrap starts, and the kernel already owns the door:
`yeah-ask`. What does not exist is every surface itself, the answer
that arrives while no frame is on the screen, and any measurement of a
turn that runs with the screen off (sections 2.4 and 6).

The lock screen is not a second widget. Android 16 QPR2 shows the
ordinary widget there, about four cells by three, and asks the person
to authenticate when the widget starts an activity. A widget holds no
text field on any Android (section 3).

The largest risk is the background, not a surface. The port takes no
wake lock, and a prompt from a widget arrives precisely when the frame
is not on the screen (section 6).

## 1. What the owner asked

The words of 2027-01-01, in the thread: the phone application should
have not only the window of Emacs — a widget on the home screen, a
widget on the lock screen, a window hanging over every application that
takes a quick line from wherever the person is, and the other functions
that embed the agent in the elements of the operating system and give
it access to what those elements hold.

## 2. What stands in the tree

### 2.1 The APK

[read] Package `org.yeah.mobile`, `minSdkVersion` 22,
`targetSdkVersion` 36 (`build/emacs/java/AndroidManifest.xml:209–210`,
the manifest after the patch). The build is `javac`, `aapt` and `d8`
from build-tools 35.0.0 (`java/Makefile:36–38`); `JAVA_FILES` is a
wildcard over `org/gnu/emacs/*.java` (`:90`), so a class added to the
directory compiles without a change of the build. The Java surface of
Yeah Mobile rides one patch, `patches/EmacsApplication-bootstrap.patch`
(seven files, 491 insertions, 39 deletions as `git apply --stat`
counts them), applied by `scripts/build-yeah-mobile.sh:56–69`. XML
resources are written by heredoc (`:105–131`). The gates of the build
are its steps 4.x and 5.x (`:340–376`).

[read] The manifest already declares the permissions a surface would
ask for: `SYSTEM_ALERT_WINDOW` (`:69`), `POST_NOTIFICATIONS` (`:203`),
`FOREGROUND_SERVICE_SPECIAL_USE` (`:207`), `WAKE_LOCK` (`:65`).
`EmacsService` is a foreground service of the type `specialUse`
(`:335–339`) and calls `startForeground`
(`java/org/gnu/emacs/EmacsService.java:206`). The stock filters of the
port route `VIEW`, `EDIT` and `PICK` of `file` and `content` URIs, the
scheme `org-protocol` (`:262`) and `SEND` and `SENDTO` of `mailto` into
`EmacsOpenActivity`. No filter takes `text/plain`, and none takes
`PROCESS_TEXT`.

[read] The port shows overlay windows already: `EmacsDialog` picks
`TYPE_APPLICATION_OVERLAY` when `Settings.canDrawOverlays` is true
(`EmacsDialog.java:311`, `:338`).

### 2.2 The roads between Java and Lisp

[read] The table names every road that exists today between Java, the
two Emacsen and the system. A surface adds none of them: it walks the
first, or the last.

| Road | Direction | Where it is read | Warm or cold |
|---|---|---|---|
| `EmacsOpenActivity` runs `libemacsclient.so` against the server | Java → the UI Emacs | `java/org/gnu/emacs/EmacsOpenActivity.java:354` (the binary), `:605–606` (`--eval` for `mailto`), `:676–677` (an `org-protocol` URI goes to `emacsclient` as it stands) | warm: `--timeout=10 --no-wait`; cold: the name becomes a startup argument of `EmacsActivity` (`:690`) |
| the server of the UI Emacs | — | `patches/EmacsApplication-bootstrap.patch:211–216`: `server-socket-dir` is `run/` under the home of Yeah Mobile, then `(server-start nil t)` | started by the bootstrap |
| the emacsclient bridge of the agent | the child → the UI Emacs | `lib/yeah-bridge.el`: `bridge__eval`, `bridge__buffer_read`, `bridge__buffer_edit` | the agent's tools in the service placement |
| the socket of the service | the UI Emacs → the child | `lib/yeah-service-ui.el:447–495` (`session/prompt`); `scripts/agent-task.el` (line-delimited JSON) | ask, steer, cancel |
| the action of a notification | Java → the UI Emacs, in the process | `EmacsActivity.java:749–767` (`onNewIntent`) → `EmacsNative.sendNotificationAction` → `src/android.c:2782` (`ANDROID_NOTIFICATION_ACTION`) | warm only |
| a notification | the UI Emacs → the system | `src/androidselect.c:931` (`android-notifications-notify`), `:actions` (`:945`), `:on-action` (`:961`) | — |
| `org-protocol://` | any application → the UI Emacs | the filter (`AndroidManifest.xml:262`); the advice on `server-visit-files` (`lisp/org/org-protocol.el:685`) | warm only, by reading: the advice runs in the visit of the server, not in a startup file |

[read] `scripts/check-mobile-bridge.sh` is a static check. It greps the
strings of the build script, the patch and the payload and reads the
ELF header of the bundled binary (`e_machine` 183); it executes no
round trip. The APK v0.87 carries both clients,
`lib/arm64-v8a/libemacsclient.so` and
`lib/arm64-v8a/libtool-emacsclient.so`.

### 2.3 The door of the kernel

[read] `yeah-ask` (`lib/yeah.el:64`) is autoloaded and chooses the
placement itself: the buffer of the service (`yeah-service-ui--ask`)
or the attached one (`yeah-product-ask`, `lib/yeah-product.el:687`). A
prompt that arrives while the service is answering is refused with
`user-error` (`lib/yeah-service-ui.el:452`). Both placements can steer
a running turn: `yeah-service-ui-steer` (`:572`) and `yeah-product-steer`
(`lib/yeah-product.el:698`).

[read] The phone opens the service placement by default: the UI Emacs
renders, and a child Emacs runs the agent
(`docs/AGENT-IN-CHILD-DESIGN.md`: stage 3 in progress, stage 4 not
started). A surface of the OS is a prompt that arrives while the UI is
not on the screen.

### 2.4 What is not there

[read] The dex and the manifest of the APK v0.87 hold no
`AppWidgetProvider`, no `TileService`, no `RemoteInput`, no
`showWhenLocked` (appendix A). No source of the port takes a wake lock:
`grep` over `src/android*.c`, `src/android*.h` and
`java/org/gnu/emacs/*.java` finds neither `wake_lock` nor
`PowerManager`. The port never asks for `POST_NOTIFICATIONS` at run
time, and the docstring of `android-notifications-notify` says what
that costs: «When the system is running Android 13 or later,
notifications sent will be silently disregarded unless permission to
display notifications is expressly granted from the "App Info"
settings panel» (`src/androidselect.c:992–996`).

## 3. What the platform allows

[external] Each with its source in appendix B.

- **The lock screen.** Widgets on the lock screen reach AOSP «starting
  with the release after Android 16 (QPR1)». They have «the same
  requirements as any other widgets», every widget is compatible, and
  they are «sized to approximately 4 cells wide by 3 cells tall». «If a
  widget launches an activity from the lock screen, users must
  authenticate to launch the activity, or the activity should declare
  `android:showWhenLocked`». The opt-out is the category `not_keyguard`
  in an `xml-36` folder. The release is Android 16 QPR2. What an OEM
  makes of the feature is the OEM's: the same post says the trigger
  and the interface are the OEM's to decide.
- **The widget.** `RemoteViews` supports a closed list of layouts and
  views, and `EditText` is not among them: a widget takes no typed
  text. Updates asked by `updatePeriodMillis` arrive no more often than
  once every 30 minutes.
- **The window over every application.** `TYPE_APPLICATION_OVERLAY`
  needs `SYSTEM_ALERT_WINDOW`, granted by the person. Since Android 12
  a touch that passes through an overlay to the window beneath is
  blocked unless the overlay is trusted; the controls of the overlay
  itself keep working.
- **The reply from a notification.** An action runs on a locked device
  by default; `setAuthenticationRequired(true)` makes the OS show the
  keyguard before the intent runs.
- **The tile.** `TileService.startActivityAndCollapse` starts an
  activity while the panel collapses; `showDialog` collapses the panel
  and shows a dialog.
- **The selected text.** `ACTION_PROCESS_TEXT` puts an entry into the
  toolbar of the text selection of any application.
- **The assistant.** `ROLE_ASSISTANT` is held through a
  `VoiceInteractionService`.
- **The clipboard.** Android 10 and later give the clipboard to the
  default IME or to the application that has the focus, to nobody else.
- **The store.** Not a rule of the platform but a fact of this
  repository: a build goes out only as a GitHub Release
  (`AGENTS.md`, «The release of a build»), so the policies of Google
  Play bind nothing here today.

## 4. A first reading, corrected

Before the tree was opened, a reading was given in the thread. It was
right in direction and wrong in nine places. They are recorded here so
that nobody imports them.

| The first reading said | The tree or the documentation says |
|---|---|
| The lock-screen widget returned in Android 15 QPR2 | Android 16 QPR2 (section 3); the link it gave does not exist |
| The bridge is there already — `check-mobile-bridge.sh` | The check is static and covers the client of the child, not a road from Java (section 2.2) |
| The agent lives in the Emacs of the APK | The agent is a child Emacs behind the UI Emacs (section 2.3) |
| A `specialUse` declaration is to be added | Declared already (`:207`, `:335–339`); so is the overlay permission (`:69`) |
| Google Play requires a disclosure | No store is involved (section 3) |
| A plan of the keyboard exists (`KEYBOARD-ROADMAP`) | That document is about the hardware keys of the port; there is no plan of an IME |
| Share targets are new | The stock filters cover files, `org-protocol` and `mailto`; `text/plain` and `PROCESS_TEXT` are the new part |
| The widget takes a quick line | `RemoteViews` has no text field (section 3) |
| The sources were cited | They were recalled, not opened |

Six of its statements stood: the thin layer of Java, one widget for
both screens, the build without Gradle, the blocked pass-through
touch, the rule of the clipboard, and the absence of every surface. It
did not see the two things that shape the plan: the turn in the
background (section 6) and the entry that any application can start
(section 5).

## 5. The rules the plan is built on

1. **One door.** Every surface hands a text to `yeah-ask` in the UI
   Emacs, the owner of the session, and to nothing else. The desktop
   receives the same door: an `emacsclient` to a running Emacs.
2. **A draft from a stranger.** `ACTION_SEND` and `ACTION_PROCESS_TEXT`
   with an intent filter can be started by any application. The text of
   such an entry opens as a draft in the composer and leaves only on
   the tap of the person.
3. **The locked phone authenticates.** A reply or a prompt that starts
   from the lock screen waits for the person (`setAuthenticationRequired`
   on the action; the tap of a widget authenticates by the rule of the
   system).
4. **Busy means steer.** When the agent is answering, a text from a
   surface steers the running turn by the steer of its placement
   (`yeah-service-ui-steer`, `yeah-product-steer`). Nothing is queued
   and nothing is refused.
5. **The door lives in the kernel.** The intake is a library of the
   parent (`lib/yeah-intake.el`) and reaches the phone through
   `./scripts/sync-kernel.sh`; it is not a fork.
6. **No second implementation.** One road from Java to Emacs (the
   `emacsclient` of the port), one spawn of the child (the kernel's),
   one owner of the session (the UI Emacs).

Rules 3, 4 and 5 are the decisions of the owner of 2027-01-01 (section
10).

## 6. What this reading does not know

- [hypothesis] **The turn in the background.** The port holds no wake
  lock, so when the device sleeps the thread of Emacs sleeps with it.
  Whether a model request in flight survives the sleep, and how long a
  turn takes from the prompt to the answer with the screen off, are not
  measured.
- [hypothesis] **The cold start.** When the process is gone, a surface
  must start Emacs and hand it the text. The port's road is a startup
  argument (`EmacsOpenActivity.java:690`). The seconds from the tap to
  a listening server are not measured.
- [hypothesis] **The lock screen of the owner's phone.** The documents
  of this repository put the phone on Android 17
  (`docs/REFLECTION-AUDIT-ANDROID17.md`); the model and the launcher
  are not recorded, and whether that lock screen takes a widget at all
  is not known.
- [hypothesis] **The grant of the notifications.** `POST_NOTIFICATIONS`
  is declared and never requested; whether the build of today shows a
  notification on the phone is not known.
- [hypothesis] **The tile above the current application.** That
  `startActivityAndCollapse` opens the quick composer above the
  application that was in front is the intent of the API, not a walk.
- [hypothesis] **`org-protocol` from an `Intent`.** The handler of
  section 8 was written from the source and not executed.
- **The form of a wave in this repository.** `AGENTS.md:10` and
  `PLAN.md:7` say there is no `waves/` directory; `waves/wave-M2.json`
  to `waves/wave-M5.json` are in the tree, the last touched in
  `3aaaca86` (2026-12-29). Not resolved here.

## 7. Where the work lives

The routing is `AGENTS-MOBILE.md` of the parent. The door, the answer
without a frame and their checks belong to the parent (`yeah`): a wave
under `./scripts/dev wave-next`, then `./scripts/sync-kernel.sh`. The
surfaces, the manifest, the resources of the widget, the checks that
read the APK and the controls that break them belong to yeah-mobile, as
claims of `spec.json`. The patch stays the one carrier of the Java
surface.

A check of the APK is read, not lived: a script parses the manifest and
the dex of the built file, as `scripts/check-boot-preloader.py` and
`scripts/check-install-readiness.py` do, and a `break-*` script proves
that it can fail. The end-to-end proof is the walk of the owner on the
device: without a phone `scripts/smoke-install.sh` prints «NO DEVICE
ATTACHED -- refusing to claim a pass» and exits 2
(`scripts/smoke-install.sh:49–57`).

## 8. The walk of stage 0

What the owner does on the phone, with the build of the day. Each step
writes its numbers into section 6 with the command and the date; the
numbers of a turn come from the tool `journal-query` of the session.
Nothing of this section was run.

1. **The road without Java.** Put listing 1 into the `settings.el` of
   the phone, bring Emacs to the front, run listing 2 from the
   computer. Expected: the line lands in the journal as a prompt and
   the turn answers. If it does not, the warm road of every surface is
   not the `emacsclient` of the port, and stage 2 changes before it
   starts.
2. **The pocket.** Ask something that takes a minute, turn the screen
   off, wait two minutes, wake the phone. Record whether the answer is
   there when the screen returns, the time between the prompt and the
   finish, and whether the journal carries a stall or an unfinished run.
   A turn that stands still is a wave of its own: a wake lock held for
   the life of the turn (the permission is declared,
   `AndroidManifest.xml:65`), taken by the kernel under
   `featurep 'android`.
3. **The lock screen.** Press and hold the lock screen and look for a
   picker of widgets. Record the device, the version of Android and
   what the picker offers.
4. **The grants.** Settings → Apps → Yeah Mobile: is «Display over
   other apps» offered, is «Notifications» allowed? Listing 3 reads
   both from the computer.

Listing 1, in the `settings.el` of the phone (written from
`lisp/org/org-protocol.el:382` and `:625–685`; the handler returns
`nil`, which removes the name from the files the server visits):

```elisp
;; The spike of stage 0: a link hands its text to the door of the kernel.
(require 'org-protocol)
(add-to-list 'org-protocol-protocol-alist
             '("yeah-ask" :protocol "yeah-ask"
               :function (lambda (params)
                           (yeah-ask (plist-get params :text))
                           nil)))
```

Listing 2, the link from the computer:

```sh
adb shell "am start -a android.intent.action.VIEW -d 'org-protocol://yeah-ask?text=Probe%20one'"
```

Listing 3, the device and its grants:

```sh
adb shell getprop ro.product.model
adb shell getprop ro.build.version.release
adb shell dumpsys package org.yeah.mobile | grep -E 'versionName|POST_NOTIFICATIONS'
adb shell appops get org.yeah.mobile SYSTEM_ALERT_WINDOW
```

## 9. The plan

Each stage lands green under its own check, and each check has a
control that breaks the subject. No stage starts before the fact it
needs has arrived (section 6). The names of the claims are proposals.

| Stage | Repository | What lands | The check that can fail | The control |
|---|---|---|---|---|
| 0. The walk | the phone | The four records of section 8, in section 6 | no claim: a reading has no subject to break; a stage that needs a number waits for it | — |
| 1. The door | yeah | `lib/yeah-intake.el`: `yeah-intake-submit` takes a text and its source to `yeah-ask`, or to the steer of the placement when a turn is running; the pending file of the cold start, drained once; the source of every entry in the journal. `lib/yeah-notify.el`: a turn that ends while no frame is on the screen posts a notification with «Открыть» (`android-notifications-notify` when `fboundp`, the way `lisp/org/org-clock.el:942` does it) | `the-busy-agent-is-steered`: a prompt that arrives during a turn reaches the run as steering, in both placements. `the-pending-entry-is-drained-once`. `the-answer-without-a-frame-is-announced`: posted when the activity has stopped (`EmacsActivity.java:493–502` reports the frame iconified), not when it is in front | a `sed` that makes the intake refuse when busy; a `sed` that drops the drain; a `sed` that posts always |
| 2. The quick composer and the entries without a special permission | yeah-mobile, after 1 | `YeahIntakeActivity`: a field and «Отправить»; warm, the bundled `emacsclient` calls the drain; cold, the pending file and the start of Emacs by the road of the port; busy, the status line says that the text steers. The filters `ACTION_SEND` of `text/plain` and `ACTION_PROCESS_TEXT` open the text as a draft. The static shortcuts of the long-press | `the-apk-carries-the-door`: the manifest of the built APK declares the composer with those filters and the draft flag of a shared text, and no exported receiver without one | `scripts/break-apk-door-control.py`, after the pattern of `break-install-readiness-control.py` |
| 3. The reply from a notification | yeah-mobile, after 1 | `RemoteInput` on the notification of stage 1 and a receiver that hands the text to the door, with `setAuthenticationRequired(true)`; a cold receiver opens the composer | `the-reply-waits-for-the-owner`: the action of the APK carries the requirement and no reply travels without it | a `sed` that clears the flag in the patch |
| 4. The widget | yeah-mobile | The provider, the `appwidget-provider` XML (about 4 cells by 3), a line of status and the buttons «Спросить» and «Открыть»; the tap opens the composer, on the lock screen after the authentication of the system. The status is a file read at the update or a new native: the wave decides by the numbers of stage 0 | `the-apk-carries-the-widget`: the provider, the XML and the category of the launcher are in the APK | a `sed` that removes the receiver from the manifest |
| 5. The tile | yeah-mobile | `TileService` → `startActivityAndCollapse` → the composer | the manifest declares the tile with `BIND_QUICK_SETTINGS_TILE` | a `sed` that removes the service |
| 6. The window over every application | yeah-mobile, by the owner's word | The grant flow (`ACTION_MANAGE_OVERLAY_PERMISSION`), the window `TYPE_APPLICATION_OVERLAY` from the foreground service that exists, a bubble, a field, «Отправить» | `the-overlay-needs-its-grant`: the window is added only when `Settings.canDrawOverlays` is true | a `sed` that drops the check |
| 7. The wider access | each its own wave | The assistant and the context of the screen, an IME of Yeah's own, the reading of the screen, the listener of notifications | decided per wave with the owner | — |

Stage 1 does not wait for the walk. Stage 2 takes the first record: if
the road without Java does not answer, the composer reaches Emacs by
another way, decided before a line of it is written. A red pocket puts
the wake lock before stage 2. The third record says whether the widget
of stage 4 has a lock screen to live on; the fourth says what the
notification of stage 1 needs before it is shown. Stages 6 and 7 do not
start before the owner asks.

## 10. The decisions that are the owner's

Taken on 2027-01-01 (the owner's form):

1. **Busy means steer.** A text that arrives during a turn steers the
   run. The alternatives were a queue that starts the text when the
   turn ends, and a refusal that offers «Стоп».
2. **The locked phone authenticates.** A reply or a prompt from the
   lock screen waits for the unlock.
3. **The door lives in the parent.** `lib/yeah-intake.el` is a library
   of the kernel, and the desktop receives the same door.

Still the owner's, each at its stage: the window over every
application and its grant (stage 6); every item of stage 7; and the
question whether a widget may open above the lock screen without the
unlock (`showWhenLocked`), to which decision 2 says no.

## Appendix A. The commands of the reading

Every command ran on 2027-01-01 from `/home/az/Projects/yeah-mobile`,
with `build/emacs` the build tree of Emacs 31.1, unless the row names
another directory. `…` abbreviates `build/emacs/java/org/gnu/emacs`.

| The command | What it showed |
|---|---|
| `grep -n 'uses-sdk\|targetSdkVersion\|minSdkVersion\|EmacsService"\|foregroundServiceType\|org-protocol' build/emacs/java/AndroidManifest.xml` | `minSdkVersion` 22 (`:209`), `targetSdkVersion` 36 (`:210`), `EmacsService` (`:335`) with `specialUse` (`:339`), the scheme `org-protocol` (`:262`) |
| `grep -n 'sdk\|Sdk\|<activity\|<service' build/emacs/java/AndroidManifest.xml`; `grep -n 'POST_NOTIFICATIONS\|FOREGROUND_SERVICE_SPECIAL_USE\|WAKE_LOCK' build/emacs/java/AndroidManifest.xml` | `SYSTEM_ALERT_WINDOW` (`:69`); `POST_NOTIFICATIONS` (`:203`), `FOREGROUND_SERVICE_SPECIAL_USE` (`:207`), `WAKE_LOCK` (`:65`) |
| `grep -n 'SRC\|\.java\|d8\|javac\|aapt' build/emacs/java/Makefile` | `JAVAC` (`:36`), `AAPT` of build-tools 35.0.0 (`:37`), `D8` (`:38`), the wildcard `JAVA_FILES` (`:90`) |
| `grep -n 'libemacsclient.so\|"--eval"\|directly\|If the Emacs service is not running\|startEmacsClient' …/EmacsOpenActivity.java` | `libemacsclient.so` (`:354`), `--eval` (`:605–606`), the relay of `org-protocol` (`:677`), the cold start (`:690`), `--reuse-frame` (`:708`) |
| `sed -n '745,780p' …/EmacsActivity.java`; `sed -n '2775,2830p' build/emacs/src/android.c` | `onNewIntent` reads the tag and the action and calls `sendNotificationAction` (`:767`); the native writes `ANDROID_NOTIFICATION_ACTION` |
| `sed -n '488,504p' …/EmacsActivity.java` | `onStop` sets `isStopped` and calls `noticeIconified` (`:493–502`) |
| `grep -n 'canDrawOverlays\|TYPE_APPLICATION_OVERLAY\|newWakeLock\|createChooser\|ACTION_SEND' …/*.java` | `EmacsDialog.java:311`, `:338`; the chooser of a link in `EmacsService.java:765–771`; no `newWakeLock` |
| `grep -n 'startForeground\|startService\|startForegroundService' …/EmacsService.java` | `:206`, `:703`, `:708` |
| `grep -c newWakeLock …/*.java \| grep -v :0`; `grep -rln 'wake_lock\|PowerManager' build/emacs/src/android*.c build/emacs/src/android*.h …/*.java` | no output |
| `grep -rln 'AppWidgetProvider\|TileService\|ShortcutManager\|InputMethodService\|VoiceInteraction\|AccessibilityService\|RemoteInput' build/emacs/java/org/gnu/emacs build/emacs/java/AndroidManifest.xml.in` | no output |
| `python3` over `zipfile.ZipFile('artifacts/yeah-mobile-v0.87-arm64.apk')` | both clients in `lib/arm64-v8a/`; in the dex and the manifest no `AppWidgetProvider`, `TileService`, `RemoteInput` or `showWhenLocked`; `EmacsOpenActivity`, `libemacsclient.so` and `org-protocol` present |
| `grep -n 'DEFUN ("android-' build/emacs/src/android*.c`; `sed -n '925,944p;984,996p' build/emacs/src/androidselect.c` | `android-notifications-notify` (`:931`), `:actions` (`:945`), `:on-action` (`:961`), the sentence about Android 13 (`:992–996`) |
| `cat scripts/check-mobile-bridge.sh` | the greps and the ELF header check; exit 0 or 1 |
| `grep -n 'POST_NOTIFICATIONS\|requestPermissions' …/*.java` | one `requestPermissions` call, in `EmacsService.java:2104`; no `POST_NOTIFICATIONS` in Java |
| in `/home/az/Projects/yeah` at `3e1086b`: `grep -n '^(defun yeah-ask' lib/yeah.el` and the same for the others | `yeah-ask` (`lib/yeah.el:64`); `session/prompt` (`lib/yeah-service-ui.el:447–495`) and the refusal (`:452`); `yeah-service-ui-steer` (`:572`); `yeah-product-ask` (`lib/yeah-product.el:687`); `yeah-product-steer` (`:698`) |
| `git diff --stat b8dfcc3 3e1086b -- lib/yeah.el lib/yeah-service-ui.el lib/yeah-product.el lib/yeah-bridge.el scripts/agent-task.el` | empty |
| `git apply --stat patches/EmacsApplication-bootstrap.patch` | seven files, 491 insertions, 39 deletions |
| `ls waves`; `git log -1 --format='%h %ad' --date=short -- waves/` | `wave-M2.json` to `wave-M5.json`; `3aaaca86`, 2026-12-29 |

## Appendix B. The sources of section 3

- Android Developers Blog, «Widgets on lock screen: FAQ», 2025-03-06:
  <https://android-developers.googleblog.com/2025/03/widgets-on-lock-screen-faq.html>
- «Android 16 QPR2 is Released», 2025-12-02:
  <https://developer.android.com/blog/posts/android-16-qpr-2-is-released>
- `RemoteViews`, API reference:
  <https://developer.android.com/reference/kotlin/android/widget/RemoteViews>
- `AppWidgetProviderInfo`, API reference (`updatePeriodMillis`):
  <https://developer.android.com/reference/android/appwidget/AppWidgetProviderInfo>
- «Behavior changes: all apps», Android 12 (untrusted touches):
  <https://developer.android.com/about/versions/12/behavior-changes-all>
- `Notification.Action.Builder.setAuthenticationRequired`, cited by
  «Add notifications»:
  <https://developer.android.com/develop/ui/compose/notifications>
- `TileService`, API reference:
  <https://developer.android.com/reference/android/service/quicksettings/TileService>
- «Creating custom Text Selection actions with ACTION_PROCESS_TEXT»,
  Android Developers, 2019-01-15:
  <https://medium.com/androiddevelopers/custom-text-selection-actions-with-action-process-text-191f792d2999>
- `VoiceInteractionService`, API reference:
  <https://developer.android.com/reference/android/service/voice/VoiceInteractionService>
- «Secure Clipboard Handling»:
  <https://developer.android.com/privacy-and-security/risks/secure-clipboard-handling>
