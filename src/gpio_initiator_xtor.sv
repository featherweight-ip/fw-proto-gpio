// ----------------------------------------------------------------------------
// GPIO Initiator transactor (integration)
//
// Integrates the SV interface (held shadow + task API) with the register core. The
// HVL side reaches the task API via the inner interface instance: u_if. The public
// GPIO pin uses a bare name (gpio_o).
// ----------------------------------------------------------------------------
module gpio_initiator_xtor #(
        parameter int              WIDTH       = 32,
        parameter logic [WIDTH-1:0] RESET_VALUE = '0
    ) (
        input  wire              clock,
        input  wire              reset,
        output wire [WIDTH-1:0]  gpio_o
    );

    // Held value between interface and core.
    wire [WIDTH-1:0] val;

    gpio_initiator_xtor_if #(
        .WIDTH(WIDTH),
        .RESET_VALUE(RESET_VALUE)
    ) u_if (
        .clock(clock),
        .reset(reset),
        .val(val)
    );

    gpio_initiator_xtor_core #(
        .WIDTH(WIDTH),
        .RESET_VALUE(RESET_VALUE)
    ) u_core (
        .clock(clock),
        .reset(reset),
        .val(val),
        .gpio_o(gpio_o)
    );

endmodule
