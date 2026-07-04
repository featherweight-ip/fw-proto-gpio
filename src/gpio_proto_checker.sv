// ----------------------------------------------------------------------------
// gpio_proto_checker -- protocol-invariant checker for a GPIO bundle. Passive: every
// port is an input, so it can be instantiated (or bound) on any GPIO tap -- in a
// formal harness, a sim testbench, or alongside real RTL.
//
// GPIO has NO handshake -- a line holds a level that may change at any time, and
// every level at every time is protocol-legal. There are therefore almost no wire
// invariants to assert; the interesting properties (a change detector never misses
// an edge; a driver's output equals the last driven value; and any COMPOSED protocol
// such as a req->ack handshake or an interrupt service) live in the back-to-back
// formal harness or one layer up, NOT here. This "nearly empty" checker is a
// deliberate characterization result, not an omission.
//
// What it DOES check:
//   * RESET VALUE (synthesizable, always-on): while reset is asserted, a DRIVEN
//     output line holds RESET_VALUE. Enable only when tapping a driven output
//     (CHECK_RESET=1); a checker on an observed input cannot guarantee this, so set
//     CHECK_RESET=0 there.
//   * NO-X (SVA-only): a driven line is never X/Z out of reset.
//   * non-vacuity covers: a rising and a falling transition are observed.
// ----------------------------------------------------------------------------
module gpio_proto_checker #(
        parameter int               WIDTH       = 32,
        parameter logic [WIDTH-1:0] RESET_VALUE = '0,
        parameter bit               CHECK_RESET = 1'b1
    ) (
        input  wire              clock,
        input  wire              reset,
        input  wire [WIDTH-1:0]  line          // the tapped GPIO bundle
    );

    // ------------------------------------------------------------------------
    // Registered history (no $past), so the immediate-assert checkers are
    // self-contained and synthesizable.
    // ------------------------------------------------------------------------
    reg              past_valid;
    reg              reset_q;
    reg [WIDTH-1:0]  line_q;

    initial past_valid = 1'b0;

    always @(posedge clock) begin
        past_valid <= 1'b1;
        reset_q    <= reset;
        line_q     <= line;
    end

    // Per-bit edges between the last two samples (for the non-vacuity covers).
    wire [WIDTH-1:0] rose_any = line   & ~line_q;
    wire [WIDTH-1:0] fell_any = ~line  &  line_q;

    // ------------------------------------------------------------------------
    // Synthesizable immediate-assert checkers (yosys/SymbiYosys + simulator).
    // ------------------------------------------------------------------------
    always @(posedge clock) begin
        // reset value: while reset was asserted last cycle, a driven output holds
        // RESET_VALUE. Only meaningful on a driven output (CHECK_RESET).
        if (CHECK_RESET && past_valid && reset_q)
            assert (line == RESET_VALUE);
    end

    // ------------------------------------------------------------------------
    // Non-vacuity covers -- prove change activity is reachable, so a green proof
    // (or sim run) is not vacuously green.
    // ------------------------------------------------------------------------
    always @(posedge clock) begin
        if (!reset && past_valid && !reset_q) begin
            cover (|rose_any);   // some bit rose
            cover (|fell_any);   // some bit fell
        end
    end

`ifdef GPIO_PROTO_SVA
    // ------------------------------------------------------------------------
    // Concurrent SVA (simulation) -- value-domain (X) check. Sim-only.
    // ------------------------------------------------------------------------
    default clocking cb @(posedge clock); endclocking
    default disable iff (reset);

    // A driven line is never unknown out of reset. (Disable via CHECK_RESET=0 when
    // tapping a free/observed input that may legitimately be X in sim.)
    a_no_x: assert property (CHECK_RESET |-> !$isunknown(line));
`endif

endmodule
