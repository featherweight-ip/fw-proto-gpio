// ----------------------------------------------------------------------------
// GPIO Target transactor interface (SV, signal-level RV egress + held config)
//
// A hand-coded in-built egress FIFO bridges the core's ready/valid change-event
// stream to the blocking task API (HVL side):
//   - egress FIFO : wait_change()/get_ch() pop <- captures (ch_dat, ch_valid)
//
// The runtime watch-mask configuration is a held LEVEL: configure() latches
// cfg_watch_mask_r, driven continuously to the core through a CLOCKED COPY (a
// continuous `assign` from a virtual-interface-written variable does not reliably
// re-trigger in Verilator).
// ----------------------------------------------------------------------------
interface gpio_target_xtor_if #(
        parameter int WIDTH = 32,
        parameter int DEPTH = 4
    ) (
        input  wire                 clock,
        input  wire                 reset,

        // RV egress channel: core sources change events, interface accepts.
        input  wire [3*WIDTH-1:0]   ch_dat,
        input  wire                 ch_valid,
        output wire                 ch_ready,

        // Held runtime configuration driven to the core.
        output logic [WIDTH-1:0]    cfg_watch_mask
    );

    // CH_WIDTH is fully determined by WIDTH -- a LOCALPARAM, never a module
    // parameter: a `virtual gpio_target_xtor_if #(WIDTH)` handle and this instance
    // must mangle to the same Verilator type, which they only do when WIDTH is the
    // sole parameter.
    localparam int CH_WIDTH = 3*WIDTH;

    typedef struct packed {
        bit [WIDTH-1:0] value;
        bit [WIDTH-1:0] rose;
        bit [WIDTH-1:0] fell;
    } ch_s;

    // --------------------------------------------------------------------
    // Held configuration (reset default: watch every bit).
    // --------------------------------------------------------------------
    logic [WIDTH-1:0] cfg_watch_mask_r;

    initial begin
        cfg_watch_mask_r = '1;
        cfg_watch_mask   = '1;
    end

    always @(posedge clock) begin
        cfg_watch_mask <= cfg_watch_mask_r;
    end

    // --------------------------------------------------------------------
    // Egress FIFO : change-event stream captured from the core.
    // --------------------------------------------------------------------
    localparam int CH_PTR_W = (DEPTH <= 1) ? 1 : $clog2(DEPTH);
    logic [CH_WIDTH-1:0] ch_mem [0:DEPTH-1];
    logic [CH_PTR_W-1:0] ch_wr, ch_rd;
    int unsigned         ch_cnt;
    logic                ch_get_req, ch_get_gnt;
    logic [CH_WIDTH-1:0] ch_get_dat;

    assign ch_ready = (ch_cnt < DEPTH);

    always @(posedge clock or posedge reset) begin
        if (reset) begin
            ch_wr      <= '0;
            ch_rd      <= '0;
            ch_cnt     <= 0;
            ch_get_gnt <= 1'b0;
            ch_get_dat <= '0;
        end else begin
            automatic logic do_push = (ch_valid && ch_ready);
            automatic logic do_pop  = (ch_get_req && !ch_get_gnt && (ch_cnt != 0));
            ch_get_gnt <= 1'b0;
            if (do_push) begin
                ch_mem[ch_wr] <= ch_dat;
                ch_wr <= (ch_wr == CH_PTR_W'(DEPTH-1)) ? '0 : ch_wr + 1'b1;
            end
            if (do_pop) begin
                ch_get_dat <= ch_mem[ch_rd];
                ch_rd      <= (ch_rd == CH_PTR_W'(DEPTH-1)) ? '0 : ch_rd + 1'b1;
                ch_get_gnt <= 1'b1;
            end
            case ({do_push, do_pop})
                2'b10:   ch_cnt <= ch_cnt + 1;
                2'b01:   ch_cnt <= ch_cnt - 1;
                default: ch_cnt <= ch_cnt;
            endcase
        end
    end

    initial begin
        ch_get_req = 1'b0;
    end

    // --------------------------------------------------------------------
    // Task API
    // --------------------------------------------------------------------
    task wait_reset();
        if (reset) @(negedge reset);
        @(posedge clock);
    endtask

    // Set the held watch mask (takes effect within a cycle).
    task automatic configure(input [WIDTH-1:0] watch_mask);
        cfg_watch_mask_r = watch_mask;
    endtask

    // Blocking pop of a raw change-event vector.
    task automatic get_ch(output [CH_WIDTH-1:0] val);
        ch_get_req = 1'b1;
        do @(posedge clock); while (!ch_get_gnt);
        val = ch_get_dat;
        ch_get_req = 1'b0;
    endtask

    // Wait for the next observed level change.
    task automatic wait_change(
            output [WIDTH-1:0] value,
            output [WIDTH-1:0] rose,
            output [WIDTH-1:0] fell);
        ch_s r;
        get_ch(r);
        value = r.value;
        rose  = r.rose;
        fell  = r.fell;
    endtask

endinterface
