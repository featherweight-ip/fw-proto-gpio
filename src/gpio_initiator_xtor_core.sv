// ----------------------------------------------------------------------------
// GPIO Initiator core transactor (pure module, signal-level ports)
//
// A GPIO output is a HELD LEVEL, so the core is just a register: it drives the
// WIDTH output lines (gpio_o) with a registered copy of the held value port (val),
// which the transactor interface sources. There is no ready/valid handshake and no
// stream -- latest-value-wins is the GPIO semantic. At reset the outputs take
// RESET_VALUE.
// ----------------------------------------------------------------------------
module gpio_initiator_xtor_core #(
        parameter int              WIDTH       = 32,
        parameter logic [WIDTH-1:0] RESET_VALUE = '0
    ) (
        input  wire              clock,
        input  wire              reset,

        // Held value from the transactor interface (registered copy of the shadow).
        input  wire [WIDTH-1:0]  val,

        // GPIO output (protocol) lines.
        output wire [WIDTH-1:0]  gpio_o
    );

    reg [WIDTH-1:0] gpio_o_r;
    assign gpio_o = gpio_o_r;

    always @(posedge clock or posedge reset) begin
        if (reset) gpio_o_r <= RESET_VALUE;
        else       gpio_o_r <= val;
    end

endmodule
