# Wave F — the agent in a separate process by default (design)

Status: stage 2 (mobile service spawn) landed; stage 3 (transport
wiring) in progress. The responsiveness waves A–D (stage 1) are landed;
the owner gave the go-ahead for the implementation on 2026-12-29.
Stage 2 landed: the service placement is the Android default and the
product opens the agent in the service-ui journal (v0.74); the child
starts through the port's launcher, not /proc/self/exe (kernel wave
i307); the clean child carries its model init and falls back to the
attached placement when the service cannot start (v0.75 commits, kernel
`service-init.el`); and the Android sockets live under the app's files
directory rather than the cache (kernel wave i309). Still to do for
stage 2: sync the kernel into the mobile payload with the next build and
prove the spawn, the socket path and the orphan sweep on the device.

Stage 3 in progress: the service-ui driver carries ask / steer / cancel
and the child's permission question over the ACP socket, and the phone's
touch layer now reads a service-ui run as live -- Stop appears in the
toolbar and the header strip, cancel reaches the child, and the composer
opens for a service-ui journal; tests/check-service-transport-ui.el
proves the ask / steer / cancel / permission round trip in the payload.
Still to do for stage 3: the device walk of the approval question and the
input-latency controls; then stage 4 (lifecycle).

## The problem

On the phone the product opens the **attached** placement: the agent
loop, the gptel request, the tool execution and the journal projection
all run in the same Emacs that renders the interface and reads the
person's finger. A long turn freezes the UI because the main thread is
the agent's thread. The session of 2026-12-30 measured it: the refresh
fold grew 0.43 → 3.8 s as the agent's own records grew the journal, and
the person's input stalled beside it.

The kernel already names the cure: **the service placement isolates the
thread** (docs/ARCHITECTURE.md §2). The editing Emacs never waits for a
long turn; the model configuration, the permissions and the journal
remain the person's own. The desktop has `yeah-service.el` (a dedicated
Emacs on a loopback socket) and `yeah-service-ui.el`; the mobile product
does not use them yet.

## What already exists to build on

- `yeah-service.el` spawns a dedicated Emacs (`yeah-service--emacs-program`)
  and reserves a loopback port / socket. The child is a managed process.
- `yeah-eval-child.el` proves a child Emacs runs on the phone: the APK's
  Emacs binary is startable, the exec loader (`libexec1.so`/`libloader.so`)
  answers Android 10+'s execve restriction, and a hang is bounded by a
  timeout. The child is isolation from crash and hang, not from account.
- The **append-only journal JSONL is the IPC medium**: the child writes
  records, the UI reads them with `yeah-session-records`. The push refresh
  of wave i302 (`yeah-events-write-functions`) makes the UI update on a
  record landing, not on a poll.
- `yeah-control-new` takes a transport; `yeah-bridge.el` and
  `yeah-service-ui.el` carry requests and approvals between placements.
- `yeah-life.el` binds a server's life to its owner's socket, so a child
  dies with the owner and an orphan is swept.

## Target

The mobile product opens the **service** placement by default:

```
UI Emacs (renders, reads touch)         Child Emacs (the agent)
  journal projection + cache    <—JSONL—  agent loop
  push refresh on record        —socket→  gptel request
  ask / steer / cancel          —socket→  tool execution
  approval question             <—socket— permission request
```

The UI main thread runs no model traffic and no tool. A long turn is the
child's wait, not the person's.

## Stages

1. **Cheap UI (waves A–D, landed).** Incremental projection, render-only-
   moved blocks, push refresh, stall schema. Without this the UI freezes
   on render even with the agent elsewhere.
2. **Mobile service spawn.** At session open, start the agent loop in a
   child Emacs via the `yeah-service.el` machinery, adapted for Android:
   the APK binary path, a socket directory under `files/`, no emacsclient.
   The UI attaches to the child's journal.
3. **Transport wiring.** ask / steer / cancel and the approval question
   route UI ↔ child through `yeah-bridge` / `yeah-service-ui`. The person
   answers approvals in the UI; the child waits.
4. **Lifecycle.** The child carries `YEAH_LIFE_SOCKET`; it dies with the
   owner, and the next owner sweeps an orphan. A child that outlives its
   turn is cancelled by its time limit.

## Risks and honest limits

- **Memory.** Two Emacs processes on the phone; the child costs ~100–200 MB.
  The phone has RAM, but the app's cgroup limit must be measured.
- **Parity loss.** The attached placement sees the UI's live buffers; the
  service child does not. On the phone the agent works on the project's
  files, not the UI's unsaved buffers, so the loss is small — but it is a
  real difference, not a free win.
- **Approval latency.** A permission question crosses the socket; the
  round trip must stay under the person's patience.
- **Android process limits.** The exec loader already answers execve; a
  long-lived child (not a batch eval) must be proven to survive the port's
  process management.

## Controls (the method)

- **Stall probe during a live run.** In service mode the UI journal records
  no `main-thread-stall` while the child runs a long turn; in attached mode
  the same turn reproduces the stall (the negative control proves the
  probe bites).
- **Input latency.** A keystroke / tap during a long child turn is served
  within a bounded delay; the attached mode blocks it.
- **Orphan sweep.** A child whose owner died is swept by the next owner
  (reuse the wave i40 sweep), proven by killing the owner and finding no
  live child.

## Decision for the owner

Service-by-default changes the mobile placement's contract (buffer parity,
memory, approval round trip). It is an owner decision, not an agent
default. Waves A–D remove the acute freeze now; F is the durable guarantee
and waits for the owner's go-ahead and a measured parity report.
