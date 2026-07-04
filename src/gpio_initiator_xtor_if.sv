// ----------------------------------------------------------------------------
// GPIO Initiator transactor interface (SV, signal-level held-level port + task API)
//
// A GPIO output has no data stream and no backpressure, so -- unlike a bus/UART
// transactor -- there is no FIFO here. The driven level is a HELD SHADOW register
// (val_r), written by the task API (set/set_bits/clr_bits) and driven continuously
// to the core through a CLOCKED COPY.
//
// Note (simulator): a continuous `assign val = val_r;` where val_r is written through
// a VIRTUAL interface handle does not reliably re-trigger -- the core sees the stale
// init value. Sampling val_r into val every clock edge propagates it robustly (one
// extra cycle of latency, harmless for GPIO). Same pattern the kit uses for held
// runtime configuration.
// ----------------------------------------------------------------------------
interface gpio_initiator_xtor_if #(
        parameter int              WIDTH       = 32,
        parameter logic [WIDTH-1:0] RESET_VALUE = '0
    ) (
        input  wire              clock,
        input  wire              reset,

        // Held value driven to the core (registered copy of the shadow below).
        output logic [WIDTH-1:0] val
    );

    // Held shadow register (the single source of truth for the driven level, so the
    // set_bits/clr_bits read-modify-writes are race-free).
    logic [WIDTH-1:0] val_r;

    initial begin
        val_r = RESET_VALUE;
        val   = RESET_VALUE;
    end

    // Clocked copy of the shadow onto the core's value port (Verilator-safe).
    always @(posedge clock) begin
        val <= val_r;
    end

    // --------------------------------------------------------------------
    // Task API
    // --------------------------------------------------------------------

    // Drive the whole vector; block one clock so the value has entered the pipe.
    task automatic set(input [WIDTH-1:0] value);
        val_r = value;
        @(posedge clock);
    endtask

    // Read-modify-write the held level: set the masked bits.
    task automatic set_bits(input [WIDTH-1:0] mask);
        val_r = val_r | mask;
        @(posedge clock);
    endtask

    // Read-modify-write the held level: clear the masked bits.
    task automatic clr_bits(input [WIDTH-1:0] mask);
        val_r = val_r & ~mask;
        @(posedge clock);
    endtask

endinterface
