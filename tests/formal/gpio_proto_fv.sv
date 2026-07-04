// ======================================================================
// Back-to-back FORMAL verification component for the GPIO kit.
//
// Wires the kit's two PROTOCOL CORES -- gpio_initiator_xtor_core (drives the bundle)
// and gpio_target_xtor_core (observes it + detects changes) -- directly together and
// lets SymbiYosys prove the connection. The cores are the kit's real, synthesizable
// RTL. The boundary signals (drive_val, watch_mask, ch_ready) are module inputs =>
// free formal inputs, so the solver explores every drive pattern and backpressure.
//
// GPIO has no wire handshake, so the properties here are the ones with real teeth for
// this kit:
//   * DRIVER FAITHFULNESS  -- the driven output equals the last driven value.
//   * DETECTOR SOUNDNESS   -- every emitted change event is well-formed: rose/fell
//     disjoint, non-empty (a genuine change), within the watch mask, and consistent
//     with the reported value. Because a "no real change" beat would have rose=fell=0,
//     this also rules out spurious events.
//   * non-vacuity COVERS   -- events with a rise, with a fall, and under a
//     non-trivial watch mask are reachable (so the proof is not vacuous).
//
// (yosys 0.9 cannot read SV structs/packages, so the flow runs this file + the cores
// through sv2v -DFORMAL into plain Verilog first; see tests/formal/flow.yaml.)
//
// Run:  dfm run fw.proto.gpio.fv
// ======================================================================
module gpio_proto_fv #(
    parameter int WIDTH = 4
) (
    input  wire                 clock,
    input  wire                 reset,
    input  wire [WIDTH-1:0]     drive_val,     // free: value the initiator drives
    input  wire [WIDTH-1:0]     watch_mask,    // free (held constant): change-detect mask
    input  wire                 ch_ready       // free sink draining the change FIFO
);
    localparam int CH_WIDTH = 3*WIDTH;
    // The shared bundle: the initiator core drives it, the target core observes it.
    wire [WIDTH-1:0] gpio;

    gpio_initiator_xtor_core #(.WIDTH(WIDTH)) u_init (
        .clock(clock), .reset(reset),
        .val(drive_val), .gpio_o(gpio)
    );

    wire [CH_WIDTH-1:0] ch_dat;
    wire                ch_valid;

    gpio_target_xtor_core #(.WIDTH(WIDTH)) u_targ (
        .clock(clock), .reset(reset),
        .gpio_i(gpio), .cfg_watch_mask(watch_mask),
        .ch_dat(ch_dat), .ch_valid(ch_valid), .ch_ready(ch_ready)
    );

    // The kit's reusable checker on the DRIVEN output -- its reset-value assert
    // becomes a proof obligation here (always on).
    gpio_proto_checker #(.WIDTH(WIDTH), .RESET_VALUE('0), .CHECK_RESET(1'b1)) u_chk (
        .clock(clock), .reset(reset), .line(gpio)
    );

`ifdef FORMAL
    // ---- preamble: mask first cycle, start in reset, then run ----
    reg f_past_valid = 1'b0;
    always @(posedge clock) f_past_valid <= 1'b1;
    always @(*)             if (!f_past_valid) assume (reset);
    always @(posedge clock) if (f_past_valid)  assume (!reset);

    // The watch mask is a held (quasi-static) configuration: hold it constant so the
    // masked-subset assertions on a captured event compare against the mask that was
    // in force when the event was emitted.
    always @(posedge clock) if (f_past_valid) assume (watch_mask == $past(watch_mask));

    // Unpack the change event { value, rose, fell } (value is the MS field).
    wire [WIDTH-1:0] b_value = ch_dat[3*WIDTH-1 -: WIDTH];
    wire [WIDTH-1:0] b_rose  = ch_dat[2*WIDTH-1 -: WIDTH];
    wire [WIDTH-1:0] b_fell  = ch_dat[1*WIDTH-1 -: WIDTH];

    // DRIVER FAITHFULNESS: the driven output is the registered last driven value.
    always @(posedge clock)
        if (f_past_valid && !reset && !$past(reset))
            assert (gpio == $past(drive_val));

    // DETECTOR SOUNDNESS: every event present in the buffer is well-formed.
    always @(posedge clock)
        if (!reset && f_past_valid) begin
            if (ch_valid) begin
                assert ((b_rose & b_fell) == '0);        // a bit can't rise and fall at once
                assert ((b_rose | b_fell) != '0);        // a genuine change (no spurious event)
                assert ((b_rose & ~watch_mask) == '0);   // only watched bits
                assert ((b_fell & ~watch_mask) == '0);
                assert ((b_rose & ~b_value) == '0);       // a risen bit reads 1 in value
                assert ((b_fell &  b_value) == '0);       // a fallen bit reads 0 in value
            end
        end

    // ---- non-vacuity covers ----
    always @(posedge clock)
        if (!reset && f_past_valid) begin
            cover (ch_valid && ch_ready && (b_rose != '0));                 // a rise delivered
            cover (ch_valid && ch_ready && (b_fell != '0));                 // a fall delivered
            cover (ch_valid && ch_ready && (watch_mask != {WIDTH{1'b1}}));  // delivered under a real mask
        end
`endif
endmodule
