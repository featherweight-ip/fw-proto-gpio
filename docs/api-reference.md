# API reference

All method APIs are SystemVerilog `interface class`es in `fw_proto_gpio_pkg`,
parameterized by `#(int WIDTH = 32)` — the bundle width, threaded end to end. Every method
argument is an individual signal (there are no transaction objects on the method boundary).
The change-carrying methods deliver three `WIDTH`-bit masks: `value` (the new level), `rose`
(bits 0→1), and `fell` (bits 1→0), with `rose & fell == 0` and, for any delivered change,
`rose | fell != 0`.

## `gpio_drive_if` — drive an output bundle (provider)

```systemverilog
interface class gpio_drive_if #(int WIDTH = 32);
    pure virtual task set(input [WIDTH-1:0] value);      // drive the whole vector
    pure virtual task set_bits(input [WIDTH-1:0] mask);  // held value |= mask
    pure virtual task clr_bits(input [WIDTH-1:0] mask);  // held value &= ~mask
endclass
```

Drive a GPIO output bundle. Driving is a **held level, latest-value-wins** — there is no
handshake and no response. `set()` replaces the whole vector; `set_bits()` / `clr_bits()`
are read-modify-writes on the held level, leaving the other bits held. Each call writes the
transactor interface's held shadow and blocks one clock so the value has entered the pipe
(the core registers it onto `gpio_o` the following cycle). **Implemented by**
`gpio_initiator_xtor_bridge` (the provider); a driver holds a `gpio_drive_if` handle and
calls these.

## `gpio_input_if` — receive one observed change (host sink)

```systemverilog
interface class gpio_input_if #(int WIDTH = 32);
    pure virtual task changed(
            input [WIDTH-1:0] value,
            input [WIDTH-1:0] rose,
            input [WIDTH-1:0] fell);
endclass
```

Receive one observed level change on an input bundle. A **host sink implements** this; the
`gpio_target_xtor_bridge` holds the sink and calls `changed()` from a `run()` loop forked in
`start()` — so `value`/`rose`/`fell` are *inputs to the sink*. `changed()` is a **task** so
the sink may backpressure the *delivery* path (it cannot backpressure the wire — a sustained
stall silently drops edges, since overrun is not modelled). For pull-style use, the
transactor interface also offers its own blocking
`wait_change(output value, output rose, output fell)`.

## `gpio_monitor_if` — observe one change (subscriber)

```systemverilog
interface class gpio_monitor_if #(int WIDTH = 32);
    pure virtual function void observe(
            input [WIDTH-1:0] value,
            input [WIDTH-1:0] rose,
            input [WIDTH-1:0] fell);
endclass
```

Publish one observed change on a passively tapped bundle. `observe()` is a **function**
(non-blocking — monitor APIs may not block). A subscriber implements it; the
`gpio_monitor_xtor_bridge` holds the subscriber and calls it for each observed change. The
monitor runs the same change-detector core as the target; it differs only in this
non-blocking delivery contract.

## `gpio_config_if` — runtime watch-mask configuration

```systemverilog
interface class gpio_config_if #(int WIDTH = 32);
    pure virtual task configure(input [WIDTH-1:0] watch_mask);
endclass
```

Set the per-bit change-detect enable for an observing role: only bits set in `watch_mask`
generate change events (default all-ones — every bit watched), so a wide port can suppress
spam. Configuration is a **held level** (latest-value-wins), latched into the transactor
interface and driven continuously to the core; a change on a bit not in the mask is ignored
by the detector. **Implemented by both observing bridges** (`gpio_target_xtor_bridge` and
`gpio_monitor_xtor_bridge`); each forwards to its transactor interface's `configure()`. The
initiator has no runtime configuration.

## Transactor wrapper modules

Each role's wrapper instances the interface (`u_if`) and the core (`u_core`) and exposes
`clock`, `reset`, and the bare pin bundle. The class layer reaches the task API through the
inner interface instance `u_if`.

### `gpio_initiator_xtor` — drives the bundle

```systemverilog
module gpio_initiator_xtor #(
        parameter int               WIDTH       = 32,
        parameter logic [WIDTH-1:0] RESET_VALUE = '0
    ) (
        input  wire              clock,
        input  wire              reset,
        output wire [WIDTH-1:0]  gpio_o     // driven output bundle
    );
```

`gpio_o` is a registered copy of the held shadow; it takes `RESET_VALUE` while `reset` is
asserted. The task API lives on `u_if`: `set` / `set_bits` / `clr_bits`.

### `gpio_target_xtor` — observes the bundle (owning consumer)

```systemverilog
module gpio_target_xtor #(
        parameter int WIDTH = 32
    ) (
        input  wire              clock,
        input  wire              reset,
        input  wire [WIDTH-1:0]  gpio_i     // observed input bundle
    );
```

`u_if` (a `gpio_target_xtor_if #(WIDTH)`, with a change FIFO of `DEPTH = 4`) offers the task
API `configure(watch_mask)` and the blocking `wait_change(value, rose, fell)` (and the raw
`get_ch`). The first post-reset cycle only arms the detector, so an input already at a level
at reset-release is not reported as a spurious edge.

### `gpio_monitor_xtor` — taps the bundle (passive observer)

```systemverilog
module gpio_monitor_xtor #(
        parameter int WIDTH = 32
    ) (
        input  wire              clock,
        input  wire              reset,
        input  wire [WIDTH-1:0]  gpio_i     // tapped bundle
    );
```

Structurally identical to the target wrapper (same `gpio_target`/`monitor` change-detector
core and interface shape); the roles diverge only at the class-layer bridge.

## Bridges (plain classes)

Bridges are handle-wired plain classes — no component / port / export framework. All are
parameterized by `WIDTH`.

| Bridge | Constructor | Implements / holds |
| --- | --- | --- |
| `gpio_initiator_xtor_bridge #(WIDTH)` | `new(vif)` | implements `gpio_drive_if #(WIDTH)`; `start()` is empty (call-driven) |
| `gpio_target_xtor_bridge #(WIDTH)` | `new(vif, sink)` | holds a `gpio_input_if #(WIDTH)` sink; implements `gpio_config_if #(WIDTH)`; `start()` forks `run()` → `wait_change` → `sink.changed` |
| `gpio_monitor_xtor_bridge #(WIDTH)` | `new(vif, subscriber)` | holds a `gpio_monitor_if #(WIDTH)` subscriber; implements `gpio_config_if #(WIDTH)`; `start()` forks `run()` → `wait_change` → `subscriber.observe` |

- The **initiator bridge** is a *provider*: it `implements gpio_drive_if` and maps
  `set` / `set_bits` / `clr_bits` onto the interface's held-shadow task API. Its `start()`
  is empty — there is no background loop; it simply services calls as they arrive.
- The **target bridge** is a *consumer*: it holds the interface handle plus a host sink and,
  in `start()`, forks a `run()` loop that blocks on `vif.wait_change(...)` and hands each
  change to `sink.changed(...)` (a blocking task — the sink may backpressure delivery).
- The **monitor bridge** is a *consumer*: same shape, but publishes each change via the
  non-blocking `subscriber.observe(...)`.

## Driving the initiator

```systemverilog
gpio_initiator_xtor_bridge #(W) ibr = new(u_init.u_if);
gpio_drive_if #(W)              drv = ibr;   // hold as the drive API

drv.set('h01);       // drive 0x01   -> rose[0]
drv.set_bits('h80);  // held |= 0x80 -> rose[7]
drv.clr_bits('h01);  // held &= ~0x01 -> fell[0]
```

## Providing a target or monitor

A target/monitor is supplied by a *model* implementing `gpio_input_if` / `gpio_monitor_if`.
Wire the model into the bridge by handle, then call `start()` once:

```systemverilog
my_sink                     snk = new();
gpio_target_xtor_bridge #(W) tbr = new(u_targ.u_if, snk);
tbr.configure('h0f);   // optional: watch only the low nibble
tbr.start();           // forks the delivery loop; snk.changed() now fires per change
```
