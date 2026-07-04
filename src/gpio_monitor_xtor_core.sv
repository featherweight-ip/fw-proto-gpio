`include "gpio_xtor_macros.svh"

// ----------------------------------------------------------------------------
// GPIO Monitor core transactor (pure module, signal-level ports)
//
// Passively taps a GPIO bundle (gpio_i -- which may be an output driven by another
// role or an input) and emits one change event per observed transition on a
// ready/valid egress channel. The detector is identical to the target core's
// (sample, mask with cfg_watch_mask, compare, emit { value, rose, fell }); the only
// difference between the roles is the class-layer bridge (the monitor publishes via
// the non-blocking observe() function, the target via the blocking changed() task).
//
// Single-entry buffer; a change while full is dropped silently (overrun not modeled).
// The first post-reset cycle only arms the detector.
// ----------------------------------------------------------------------------
module gpio_monitor_xtor_core #(
        parameter int WIDTH = 32
    ) (
        input  wire                 clock,
        input  wire                 reset,

        // GPIO (protocol) lines -- passively observed.
        input  wire [WIDTH-1:0]     gpio_i,

        // Held runtime configuration: per-bit change-detect enable.
        input  wire [WIDTH-1:0]     cfg_watch_mask,

        // RV egress channel of change events (core drives, FIFO accepts).
        output wire [3*WIDTH-1:0]   ch_dat,
        output wire                 ch_valid,
        input  wire                 ch_ready
    );

    typedef `GPIO_CHANGE_S(WIDTH) ch_s;

    reg [WIDTH-1:0] prev;
    reg             armed;
    reg             ch_valid_r;
    ch_s            ch_q;

    assign ch_dat   = ch_q;
    assign ch_valid = ch_valid_r;

    wire [WIDTH-1:0] cur_m   = gpio_i & cfg_watch_mask;
    wire [WIDTH-1:0] prev_m  = prev   & cfg_watch_mask;
    wire             changed = (cur_m != prev_m);
    wire             ch_fire = ch_valid && ch_ready;

    always @(posedge clock or posedge reset) begin
        if (reset) begin
            prev       <= '0;
            armed      <= 1'b0;
            ch_valid_r <= 1'b0;
            ch_q       <= '0;
        end else begin
            if (ch_fire) ch_valid_r <= 1'b0;

            if (armed && changed && (!ch_valid_r || ch_fire)) begin
                ch_q.value <= gpio_i;
                ch_q.rose  <= cur_m & ~prev_m;
                ch_q.fell  <= ~cur_m & prev_m;
                ch_valid_r <= 1'b1;
            end

            prev  <= gpio_i;
            armed <= 1'b1;
        end
    end

endmodule
