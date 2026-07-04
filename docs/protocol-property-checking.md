# Protocol property checking

`gpio_proto_checker.sv` is the kit's passive, reusable protocol-invariant checker. It takes
only inputs — the tapped `line` bundle plus `clock` and `reset` — so it can be instantiated or
bound on any GPIO tap: in the formal harness, the simulation testbench, or alongside real RTL.

## The honest result: an almost-empty checker

GPIO has **no handshake**. A line holds a level that may change at any time, and *every level
at every time is protocol-legal*. There is no valid/ready to mark "accepted", no
request/response pairing, no framing, no ordering between lines. So the whole family of
wire-invariant categories a bus or serial-line checker lives on — stability / hold-until-
accepted, qualification / framing, mutual exclusion, dependency direction, ordering,
outstanding/overflow, bounded forward progress — **simply does not apply**. This near-empty
checker is a deliberate, documented characterization result, not an omission.

What genuinely remains as a *wire* property is tiny:

1. **Reset value.** While `reset` is asserted, a **driven output** line holds `RESET_VALUE`.
   This is meaningful only on a driven output — a checker on an observed input cannot
   guarantee it, so it is gated by the `CHECK_RESET` parameter (set `CHECK_RESET = 0` when
   tapping a free/observed input).
2. **No unknown driven.** A driven line is never `X`/`Z` out of reset (a value-domain check,
   sim-only — `$isunknown` is meaningless in the yosys/formal flow).

That is all the checker asserts. There is no dependency rule (no handshake) and no ordering
rule (lines are independent), so those checks are consciously waived rather than written.

## Two-layer encoding

The one always-on rule is emitted so both toolchains can read it:

- **Synthesizable immediate-assert layer (always on).** A single-edge
  `always @(posedge clock)` with manually-registered history (`reset_q`, `line_q`, a
  `past_valid` arm flag — no `$past`, no dual-edge `always @(posedge clk or posedge rst)`).
  yosys/SymbiYosys read this directly after `sv2v --exclude=Assert`, and it also runs in
  simulation. This is the authoritative form of the reset-value rule. (A dual-trigger check
  cell would break yosys's `async2sync` prep, which is why the history is registered by hand.)
- **Concurrent-SVA layer (sim).** Gated by `` `ifdef GPIO_PROTO_SVA ``: the value-domain
  (`$isunknown`) X-check on the driven line, with `default disable iff (reset)`. Excluded from
  the yosys flow.

## Non-vacuity covers

The checker ships two `cover`s — some bit **rose** (0→1) and some bit **fell** (1→0) between
the last two samples, evaluated out of reset — so a green proof or sim run is demonstrably not
vacuous: change activity is reachable, not merely absent.

## Where the interesting properties live

Because the checker is nearly empty, the properties that actually pin down the kit's behaviour
are proved in the **back-to-back formal harness** (`tests/formal/gpio_proto_fv.sv`), not in the
checker:

- **Driver faithfulness** — the driven output equals the last driven value.
- **Detector soundness** — every emitted change event is well-formed (`rose`/`fell` disjoint,
  non-empty, within the watch mask, consistent with the reported `value`); a "no real change"
  beat would carry `rose = fell = 0`, so this also rules out spurious events.

Those are the properties with real teeth for a protocol whose only activity is a level change.
See {doc}`verification` for the harness, the covers that keep the proof non-vacuous, and the
mutation check that confirms the asserts have teeth.

## Composed properties are one layer up

Everything *interesting* about a GPIO consumer — "`ack` follows `req`", "the interrupt is
serviced" — is a **composed** property built above the raw drive/observe substrate (a
handshake or interrupt-service sequence in the consuming testbench), not a GPIO wire invariant.
The kit intentionally does not bake these into the checker; it provides the primitives (drive a
vector, observe a change with rise/fall masks) from which such sequences are assembled.
