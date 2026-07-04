# Overview

`fw-proto-gpio` packages a **GPIO bundle** as a reusable transactor kit. The goal is
to let model and test code work in terms of *levels and changes* — "drive this vector
onto the pins", "give me the next observed change and which bits rose or fell" — while
the kit handles the clocked sampling, change detection, and delivery plumbing.

GPIO is deliberately the *degenerate* protocol on every axis a bus or serial line has:
no handshake, no framing, no request/response, no backpressure on the wire, and no
shared payload beyond "the current vector". A line simply holds a level that may change
at any time, and every level at every time is legal. The kit's value is therefore the
**transactor** (drive a vector / detect changes on a vector), not the checker — which is
nearly empty by design.

## Layered architecture

```
   method API (interface class)         <- what your code calls
        |  set() / set_bits() / clr_bits()  (drive)
        |  changed() / observe()            (receive a change)
        |  configure()                      (watch mask)
   bridge (plain class)                  <- adapts API <-> transactor task API
        |  blocking tasks
   transactor interface (SV interface)  <- synthesizable held shadow / change FIFO
        |  driving: held value port
        |  observing: ready/valid change-event stream + cfg_watch_mask level
   transactor core (SV module)          <- the clocked register / change detector
        |  the GPIO pins (gpio_o / gpio_i)
   the GPIO bundle (WIDTH lines)
```

Every role is built from the same four files:

- **core** (`gpio_<role>_xtor_core.sv`) — the clocked RTL. The **initiator** core is a
  register: `gpio_o` is a registered copy of a held value port, `RESET_VALUE` at reset.
  The **target/monitor** cores are identical: each cycle they sample `gpio_i`, mask it
  with the held `cfg_watch_mask`, compare to the previous masked value, and on a
  difference emit one change-event beat `{value, rose, fell}` on a ready/valid egress
  channel. No SV queues or classes, so the cores are synthesizable and drive through
  SymbiYosys.
- **interface** (`gpio_<role>_xtor_if.sv`) — a hand-coded synthesizable SystemVerilog
  interface with a blocking individual-argument **task API**. The driving side holds a
  shadow register (`set`/`set_bits`/`clr_bits` write it); the observing side holds a
  change-event FIFO and `wait_change`, plus the held `cfg_watch_mask` register set by
  `configure`.
- **wrapper** (`gpio_<role>_xtor.sv`) — instances the interface (`u_if`) and the core
  (`u_core`) and wires them together; exposes `clock`, `reset`, and the bare GPIO pin
  bundle (`gpio_o` for the initiator, `gpio_i` for the observers).
- **bridge** (`gpio_<role>_xtor_bridge.svh`) — a plain class connecting the task API to
  the method API. The initiator bridge **implements** `gpio_drive_if` (a provider). The
  target and monitor bridges **hold** a sink/subscriber handle and fork a `run()` loop
  in `start()` (consumers). Both observing bridges also implement `gpio_config_if`.

## Three one-way APIs, not one transfer

Because GPIO has no wire-level response, the kit does **not** offer a single
request/response transfer method the way a memory-mapped bus does. Instead each role
gets its own one-way API, matching the direction of the physical bundle:

- **`gpio_drive_if`** — the driving side. `set(value)` drives the whole vector;
  `set_bits(mask)` / `clr_bits(mask)` are read-modify-writes on the held level. Driving
  is **latest-value-wins** — there is no requirement to observe every intermediate value,
  so the output is modelled as a held level, structurally identical to a config register,
  not a stream of beats.
- **`gpio_input_if`** — the target's host **sink**, delivered a change through the
  blocking `changed(value, rose, fell)` **task**. Because it is a task, the sink may apply
  backpressure to the *delivery* path.
- **`gpio_monitor_if`** — a **subscriber** to a passive tap, published through the
  non-blocking `observe(value, rose, fell)` **function** (a monitor may never block what
  it observes).

`target` and `monitor` run the *same* change-detector core; they differ only at the
class-layer bridge — a blocking task delivery versus a non-blocking function publish.
This is the exact split between an owning consumer that may backpressure delivery and a
purely passive observer.

## The change event: value + rose + fell

Every observed change carries three `WIDTH`-bit fields:

- **`value`** — the new observed level on the bundle.
- **`rose`** — bits that went 0→1 since the previous observed value. A set bit here is
  an edge — an interrupt assert is simply `rose[0]`.
- **`fell`** — bits that went 1→0.

By construction `rose & fell == 0` and, for any delivered event, `rose | fell != 0`
(a genuine change). Carrying the masks means a subscriber gets edge information without
diffing successive values itself.

## Width is threaded everywhere

`WIDTH` is a parameter on every layer — the transactor modules (`#(WIDTH)`), the
interface-classes (`gpio_drive_if #(WIDTH)`, `gpio_input_if #(WIDTH)`,
`gpio_monitor_if #(WIDTH)`, `gpio_config_if #(WIDTH)`), and the change-event struct — so
there is no fixed carrier and no significant-bit selection. A 1-bit interrupt line is a
genuine 1-bit port; an `N`-channel DMA handshake is an `N`-bit port; payloads and structs
are exactly `WIDTH` wide. The internal change-event carrier width (`3*WIDTH`) is always a
**localparam** derived from `WIDTH`, never a second module parameter, so a
`virtual gpio_target_xtor_if #(WIDTH)` handle and the instance mangle to the same
Verilator type.

## Runtime configuration as a held level

The one runtime-configurable attribute of an observing role is the **watch mask**:
`configure(watch_mask)` sets which of the `WIDTH` input bits generate change events, so a
wide port can suppress spam from bits nobody cares about (default: all-ones, every bit
watched). Configuration is a **held level**, not a per-event stream — `configure()`
latches `cfg_watch_mask_r` in the transactor interface, which is driven continuously to
the core through a clocked copy. (A continuous `assign` from a virtual-interface-written
variable does not reliably re-trigger in Verilator; sampling it each clock edge propagates
it robustly.) The initiator has no runtime configuration; its `RESET_VALUE` is a
build-time parameter.

## What is deliberately out of scope

- **Overrun is not modelled.** The observing interface keeps a small change FIFO to bridge
  the ready/valid beat to the blocking task API; if the delivery path stalls and the FIFO
  fills, further edges are dropped silently. There is no overrun status. (A change narrower
  than one clock is likewise not observable — acceptable and documented; the interrupt and
  DMA-handshake lines are all ≥1 cycle.)
- **Bidirectional / output-enable is permanently out of scope.** GPIO models
  unidirectional bundles only; a bidirectional pin is expressed as two single-direction
  bundles (one `initiator` output plus one `target`/`monitor` input on the same net). There
  is no `inout` and no `io` role.
- **Composed handshakes live one layer up.** Everything *interesting* about a GPIO consumer
  — "`ack` follows `req`", "the interrupt is serviced" — is a sequence composed above the
  raw drive/observe substrate, not a GPIO wire invariant. The kit stays primitive; the FSM
  is built from these primitives in the consuming testbench.

## Why this layering

- **Synthesizable.** Cores, interfaces, and wrappers are all synthesizable RTL with
  hand-written FIFOs. Nothing on the signal path depends on classes or the scheduler, so
  the same RTL feeds both simulation and formal.
- **Provable.** Because the cores present a clean held-value port (driving) and a
  ready/valid change stream (observing), a back-to-back core pair drives through SymbiYosys
  without any class infrastructure, and the passive checker sits on any tap. See
  {doc}`verification`.
- **Reusable.** The method API is decoupled from the sampling timing, and `WIDTH` is
  threaded, so the same kit serves a 1-bit interrupt observer and an `N`-bit handshake
  driver unchanged.
