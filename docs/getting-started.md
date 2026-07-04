# Getting started

## Prerequisites

The kit builds and runs through [DV Flow Manager](https://github.com/dv-flow/dv-flow-mgr)
(`dfm`). The toolchain (Verilator for simulation, yosys + SymbiYosys + sv2v for formal)
is pulled in via `ivpm.yaml`. The dfm package name for this kit is **`fw.proto.gpio`**.

## Run the back-to-back simulation test

The `gpio-proto` test wires a full **initiator** transactor's output bundle directly to
a full **target** transactor's input bundle, with a **monitor** passively tapping the
same bundle — exercising the complete stack (class API → bridge → xtor interface → core →
pins and back). From the package root:

```bash
dfm run fw.proto.gpio.gpio-proto      # back-to-back simulation -> [gpio_proto] PASS
```

The driver drives a known sequence of level changes through `set` / `set_bits` /
`clr_bits`; the target sink and the monitor subscriber must each observe **exactly** that
sequence of change events with the correct `rose` / `fell` masks, and a watch-mask phase
confirms masked-out bits produce no events. Expected console result:

```
[target] observed 6 change events OK
[monitor] observed 6 change events OK
[gpio_proto] PASS
```

The checker is compiled with `-DGPIO_PROTO_SVA` for this run, so its concurrent-SVA X-check
runs alongside the synthesizable reset-value assert and the non-vacuity covers.

## Run the formal proof

The formal harness `tests/formal/gpio_proto_fv.sv` wires the two synthesizable **cores** —
`gpio_initiator_xtor_core` and `gpio_target_xtor_core` — directly together over one shared
bundle and lets SymbiYosys prove the connection (driver faithfulness + detector soundness;
see {doc}`verification`). The bundled yosys cannot read SV structs/packages, so the cores +
harness are first flattened to plain Verilog by `sv2v --exclude=Assert -DFORMAL`.

```{admonition} Running the proof in this environment
:class: warning
The dfm formal wrapper task (`fw.proto.gpio.fv`) is currently **broken in this
environment** due to a `dfm-out` / `$DFM_OUTPUT` tooling mismatch (the same issue also
affects the UART kit). Until that is fixed, run the simulation test through dfm as above,
and run the formal proof by invoking **`sby` directly** on a generated `.sby` after the
`sv2v` conversion — do not rely on the `fv` / `fv-cover` dfm targets. The flow definition in
`tests/formal/flow.yaml` documents the exact `sv2v` command line and the BMC/Cover depths
(20) the proof uses.
```

The proof has two obligations, both green (and mutation-checked — corrupting a delivered
event field makes the BMC fail):

- **BMC** — every emitted change event is well-formed (`rose`/`fell` disjoint, non-empty,
  within the watch mask, consistent with `value`) and the driven output equals the last
  driven value.
- **Cover** — a delivered rise, a delivered fall, and a delivery under a non-trivial watch
  mask are all reachable, so the BMC pass is non-vacuous.

## Using the kit in your own testbench

Instance the transactors on a shared bundle, build the bridges + your models, wire them by
handle, then `start()` the consumer bridges:

```systemverilog
import fw_proto_gpio_pkg::*;

localparam int W = 8;

// 1. signal-level transactors on a shared bundle
wire [W-1:0] gpio;
gpio_initiator_xtor #(.WIDTH(W)) u_init (.clock(clk), .reset(rst), .gpio_o(gpio));
gpio_target_xtor    #(.WIDTH(W)) u_targ (.clock(clk), .reset(rst), .gpio_i(gpio));
gpio_monitor_xtor   #(.WIDTH(W)) u_mon  (.clock(clk), .reset(rst), .gpio_i(gpio));

// 2. a host sink that consumes observed changes
class my_sink implements gpio_input_if #(W);
    virtual task changed(input [W-1:0] value, input [W-1:0] rose, input [W-1:0] fell);
        $display("change: value=0x%02h rose=0x%02h fell=0x%02h", value, rose, fell);
    endtask
endclass

initial begin
    automatic gpio_initiator_xtor_bridge #(W) ibr = new(u_init.u_if);
    automatic my_sink                         snk = new();
    automatic gpio_target_xtor_bridge    #(W) tbr = new(u_targ.u_if, snk);
    automatic gpio_drive_if #(W)              drv = ibr;   // hold as the drive API

    // 3. (optional) watch only the low nibble
    tbr.configure('h0f);

    // 4. start the consumer delivery loop, then drive some levels
    tbr.start();
    drv.set('h01);       // gpio -> 0x01   (rose[0])
    drv.set_bits('h80);  // gpio -> 0x81   (rose[7])
    drv.clr_bits('h01);  // gpio -> 0x80   (fell[0])
end
```

`set()` writes the held shadow and blocks one clock so the value has entered the pipe; the
core then registers it onto `gpio_o` (one extra cycle of latency, harmless for a held
level). The target bridge's `run()` loop pops each observed change and calls your sink's
`changed()`. To pull changes directly (without a sink), call
`u_targ.u_if.wait_change(value, rose, fell)` on the transactor interface.

## Next steps

- {doc}`api-reference` — the full method surface and the bridge constructors.
- {doc}`verification` — what the checker enforces and how the sim and formal
  methodologies fit together.
