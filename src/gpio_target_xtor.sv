// ----------------------------------------------------------------------------
// GPIO Target transactor (integration)
//
// Integrates the SV interface (egress FIFO + held config + task API) with the
// change-detector core. The HVL side reaches the task API via the inner interface
// instance: u_if. The public GPIO tap uses a bare name (gpio_i, an input -- the
// target drives nothing).
// ----------------------------------------------------------------------------
module gpio_target_xtor #(
        parameter int WIDTH = 32
    ) (
        input  wire              clock,
        input  wire              reset,
        input  wire [WIDTH-1:0]  gpio_i
    );

    // RV egress channel + held config between interface and core.
    wire [3*WIDTH-1:0]  ch_dat;
    wire                ch_valid;
    wire                ch_ready;
    wire [WIDTH-1:0]    cfg_watch_mask;

    gpio_target_xtor_if #(
        .WIDTH(WIDTH)
    ) u_if (
        .clock(clock),
        .reset(reset),
        .ch_dat(ch_dat),
        .ch_valid(ch_valid),
        .ch_ready(ch_ready),
        .cfg_watch_mask(cfg_watch_mask)
    );

    gpio_target_xtor_core #(
        .WIDTH(WIDTH)
    ) u_core (
        .clock(clock),
        .reset(reset),
        .gpio_i(gpio_i),
        .cfg_watch_mask(cfg_watch_mask),
        .ch_dat(ch_dat),
        .ch_valid(ch_valid),
        .ch_ready(ch_ready)
    );

endmodule
