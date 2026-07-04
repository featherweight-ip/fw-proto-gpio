# fw-proto-gpio — GPIO Protocol Kit

A [Featherweight-HDL](https://github.com/featherweight-hdl) **protocol kit** that
bridges a clean, method-level API to a bundle of signal-level **GPIO** lines. Test,
model, and verification code calls blocking methods on a SystemVerilog
`interface class` — *drive this vector*, *give me the next level change and its
rise/fall masks* — while per-role transactors drive and sample the real pins. A
passive protocol checker enforces the (deliberately few) GPIO wire invariants, and a
back-to-back simulation test plus a SymbiYosys formal harness keep the kit honest.

```{admonition} Status
:class: tip
The kit builds green: the back-to-back simulation test (`gpio-proto`) passes
(`[gpio_proto] PASS`), and the back-to-back formal harness
(`tests/formal/gpio_proto_fv.sv`) is BMC-proved, Cover-proved (non-vacuity), and
mutation-checked. See {doc}`getting-started` for a note on how the formal proof is
launched in this environment.
```

## What GPIO is, in one paragraph

GPIO is a bundle of `WIDTH` **independent, unidirectional digital lines**. There is
no handshake, no framing, no request/response, and no shared payload — each line
simply *holds a level* that may change at any time, and every level at every time is
protocol-legal. The single "activity" is a **level change**. A bundle is strictly
one-way: either **driven** (the transactor sources the level onto the pins) or
**observed** (the transactor samples the level off the pins). A bidirectional pin is
modelled as two single-direction bundles — there is no `inout` and no output-enable.
Change events carry per-bit `rose` (0→1) and `fell` (1→0) masks, so a consumer detects
an interrupt (`rose`) without diffing successive values itself. `WIDTH` is threaded
through every layer, so a 1-bit interrupt line is a genuine 1-bit port and an
`N`-channel handshake is an `N`-bit port. See {doc}`overview` for the full design.

## The three roles

Each role is a full transactor — a clocked signal-level **core**, a hand-coded
synthesizable **interface** (a held shadow or change-event FIFO plus a blocking task
API), a **wrapper** module binding the two, and a plain-class **bridge** that connects
the transactor to the method API.

| Role | API it speaks | Drives / observes | Bridge role |
| --- | --- | --- | --- |
| **initiator** | `gpio_drive_if` — `set` / `set_bits` / `clr_bits` | drives `gpio_o[WIDTH]`, a held level | provider (implements API) |
| **target** | `gpio_input_if` — `changed(value, rose, fell)` | observes `gpio_i[WIDTH]` | consumer (holds a sink, `start()`s) |
| **monitor** | `gpio_monitor_if` — `observe(value, rose, fell)` | taps a bundle, drives nothing | consumer (holds a subscriber, `start()`s) |

GPIO's roles are **asymmetric one-way**: the initiator only drives, the target and
monitor only observe — there is no wire-level response, so unlike a request/response
bus each role has its own one-way API. The `target` and `monitor` differ only in the
delivery contract: `target` owns an input bundle and delivers changes through a
**blocking task** (`changed`, so a sink may backpressure the delivery path), while
`monitor` is a purely passive tap that publishes through a **non-blocking function**
(`observe`). Both observing roles also speak `gpio_config_if` — `configure(watch_mask)`
— to set the per-bit change-detect enable.

## Where to start

- New here? Read the {doc}`overview` for the design, then {doc}`getting-started`
  to build and run the demonstrators.
- Writing code against the kit? See the {doc}`api-reference`.
- Curious how it stays synthesizable and provable? See {doc}`verification` and
  {doc}`protocol-property-checking`.

```{toctree}
:maxdepth: 2
:caption: Guide

overview
getting-started
api-reference
verification
protocol-property-checking
```
