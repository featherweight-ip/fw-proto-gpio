`include "gpio_xtor_macros.svh"

// ----------------------------------------------------------------------------
// GPIO Target core transactor (pure module, signal-level ports)
//
// Observes an INPUT bundle (gpio_i) and CONVERTS each level change into a change
// event on a ready/valid egress channel (FIFO side). Each cycle it samples gpio_i,
// masks with the held cfg_watch_mask, and compares to the previous masked value; on
// a difference it emits one beat { value, rose, fell } where rose = bits 0->1 and
// fell = bits 1->0 (both masked). No handshake exists on the wire, so this is a pure
// sample-and-compare -- there is no protocol FSM.
//
// Single-entry buffer: if a change occurs while the buffer is full (downstream not
// draining), the event is DROPPED silently -- overrun is not modeled (design). The
// first post-reset cycle only arms the detector (samples the initial level) and
// never emits, so an input already at a level at reset-release is not a spurious edge.
// ----------------------------------------------------------------------------
module gpio_target_xtor_core #(
        parameter int WIDTH = 32
    ) (
        input  wire                 clock,
        input  wire                 reset,

        // GPIO input (protocol) lines -- passively sampled.
        input  wire [WIDTH-1:0]     gpio_i,

        // Held runtime configuration: per-bit change-detect enable.
        input  wire [WIDTH-1:0]     cfg_watch_mask,

        // RV egress channel of change events (core drives, FIFO accepts).
        output wire [3*WIDTH-1:0]   ch_dat,
        output wire                 ch_valid,
        input  wire                 ch_ready
    );

    typedef `GPIO_CHANGE_S(WIDTH) ch_s;

    reg [WIDTH-1:0] prev;        // previous sampled level (unmasked)
    reg             armed;       // set after the first post-reset sample
    reg             ch_valid_r;
    ch_s            ch_q;

    assign ch_dat   = ch_q;
    assign ch_valid = ch_valid_r;

    wire [WIDTH-1:0] cur_m  = gpio_i & cfg_watch_mask;
    wire [WIDTH-1:0] prev_m = prev   & cfg_watch_mask;
    wire             changed = (cur_m != prev_m);
    wire             ch_fire = ch_valid && ch_ready;

    always @(posedge clock or posedge reset) begin
        if (reset) begin
            prev       <= '0;
            armed      <= 1'b0;
            ch_valid_r <= 1'b0;
            ch_q       <= '0;
        end else begin
            // Consume when downstream ready.
            if (ch_fire) ch_valid_r <= 1'b0;

            // Produce on a masked change if the buffer is free (empty or consumed
            // this cycle). Only once armed (skip the first post-reset compare).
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
