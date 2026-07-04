# Verification

The kit ships two complementary proofs of correctness: a **back-to-back simulation** test
that exercises the full stack, and a **back-to-back formal** harness that proves the
synthesizable cores. A passive protocol checker runs in both. GPIO has no wire handshake, so
the checker is nearly empty by design — the properties with real teeth live in the formal
harness, one layer up from the checker.

## Back-to-back simulation (`gpio-proto`)

`tests/gpio_proto_tb.sv` wires a full **initiator** transactor's output bundle directly to a
full **target** transactor's input bundle, taps a **monitor** on the same bundle, and
instantiates the checker on the driven output (with `GPIO_PROTO_SVA` defined so the
concurrent-SVA X-check also runs). It proves, through the real FIFO + bridge + class-API
stack:

- a known sequence of level changes driven through `set` / `set_bits` / `clr_bits` is
  observed by both the target sink and the monitor subscriber as **exactly** that sequence,
  each event with the correct `value` / `rose` / `fell`;
- **watch-mask filtering** — after `configure('h0f)`, a change confined to the masked-out
  high nibble produces **no** event, while a change in the watched low nibble does.

```bash
dfm run fw.proto.gpio.gpio-proto      # expect: [gpio_proto] PASS
```

This is the layer the formal proof cannot reach: the FIFO depth/ordering, the bridge
`run()` loops, the blocking `wait_change` / `changed` delivery semantics, and the held-config
path.

## Back-to-back formal (`gpio_proto_fv.sv`)

`tests/formal/gpio_proto_fv.sv` wires the two synthesizable **cores** —
`gpio_initiator_xtor_core` (drives the bundle) and `gpio_target_xtor_core` (observes it and
detects changes) — directly together over one shared bundle, and instantiates the checker on
the driven output. The boundary signals (`drive_val`, `watch_mask`, `ch_ready`) are module
inputs, hence **free formal inputs**, so the solver explores every drive pattern and every
backpressure pattern on the change FIFO. `watch_mask` is held quasi-static (assumed constant)
so a captured event is compared against the mask in force when it was emitted.

GPIO has no wire handshake, so the harness proves the properties that *do* have teeth for
this kit:

- **Driver faithfulness** — the driven output is the registered last driven value
  (`gpio == $past(drive_val)` out of reset).
- **Detector soundness** — every event present in the buffer is well-formed:
  - `rose & fell == 0` — a bit cannot rise and fall at once;
  - `rose | fell != 0` — a genuine change (this is what rules out a **spurious** event);
  - `(rose | fell) & ~watch_mask == 0` — only watched bits appear;
  - `rose & ~value == 0` and `fell & value == 0` — a risen bit reads 1, a fallen bit reads 0
    in the reported `value`.
- **Non-vacuity covers** — a delivered rise, a delivered fall, and a delivery under a
  non-trivial watch mask are all reachable, so the BMC pass is not vacuous.

The proof runs at `WIDTH = 4`, BMC/Cover depth **20** — enough for a driven value to
propagate through the initiator register onto the bundle, be sampled and change-detected, and
the event be delivered (~4–5 cycles), with margin for the covers. The state is shallow, so no
rate-shrink tricks are needed. The proof is also **mutation-checked**: corrupting a delivered
event field in the target core makes the BMC fail, confirming the detector-soundness asserts
have teeth.

```{admonition} Running the proof in this environment
:class: warning
The dfm formal wrapper task (`fw.proto.gpio.fv`) is currently **broken in this
environment** due to a `dfm-out` / `$DFM_OUTPUT` tooling mismatch (the same issue also
affects the UART kit). Run the formal proof by invoking **`sby` directly** on a generated
`.sby` after the `sv2v` conversion documented in `tests/formal/flow.yaml`; do not rely on the
`fv` / `fv-cover` dfm targets. The bundled yosys cannot read SV structs/packages, so the
cores + harness are first flattened by `sv2v --exclude=Assert -DFORMAL` — `--exclude=Assert`
is **mandatory**, since without it sv2v silently strips every assertion and the proof passes
vacuously.
```

## The protocol checker

`gpio_proto_checker.sv` is a passive module (bare `line` + `clock` + `reset` inputs, no
package/class-layer dependency) that can be instantiated or bound on any GPIO tap. It is
**intentionally thin** — GPIO has no handshake, so almost nothing on the wire is illegal — and
enforces its few invariants in two layers:

1. **Synthesizable immediate asserts** (always on) — read directly by yosys/SymbiYosys after
   `sv2v` and also run in simulation. The one assert: while `reset` was asserted, a **driven
   output** holds `RESET_VALUE` (`CHECK_RESET`, enabled only when tapping a driven output).
2. **Concurrent SVA** (`` `ifdef GPIO_PROTO_SVA ``, sim-only) — a value-domain X-check: a
   driven line is never `X`/`Z` out of reset.

It also ships **non-vacuity covers** — at least one rising and one falling transition observed
— so a green proof or sim run is demonstrably not vacuous. There are no handshake/ordering
assertions, because there is no handshake. See {doc}`protocol-property-checking` for the
rule-by-rule discussion and why this near-empty checker is the honest characterization result,
not an omission.
