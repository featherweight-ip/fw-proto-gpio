// ======================================================================
// REQUIRED back-to-back SIMULATION test for the GPIO kit.
//
// Wires a full INITIATOR transactor's output bundle directly to a full TARGET
// transactor's input bundle, with a MONITOR passively tapping the same bundle --
// exercising the COMPLETE stack (class API -> bridge -> xtor_if -> core -> pins and
// back). The driver drives a known sequence of level changes through the drive API;
// the target sink and the monitor subscriber must each observe EXACTLY that sequence
// of change events with the correct rose/fell masks. A watch-mask phase then
// confirms masked-out bits produce no events.
//
// Run:  dfm run fw.proto.gpio.gpio-proto      (expect: [gpio_proto] PASS)
// ======================================================================
module gpio_proto_tb;
    import fw_proto_gpio_pkg::*;

    localparam int W = 8;

    // Recorded change event (for self-checking).
    typedef struct {
        bit [W-1:0] value;
        bit [W-1:0] rose;
        bit [W-1:0] fell;
    } evt_t;

    // --------------------------------------------------------------
    // Sink: implements gpio_input_if (the target's host consumer). Records each
    // delivered change event.
    // --------------------------------------------------------------
    class sink implements gpio_input_if #(W);
        evt_t q[$];
        virtual task changed(input [W-1:0] value, input [W-1:0] rose, input [W-1:0] fell);
            evt_t e;
            e.value = value; e.rose = rose; e.fell = fell;
            q.push_back(e);
        endtask
    endclass

    // --------------------------------------------------------------
    // Observer: implements gpio_monitor_if (the monitor subscriber). Non-blocking.
    // --------------------------------------------------------------
    class observer implements gpio_monitor_if #(W);
        evt_t q[$];
        virtual function void observe(input [W-1:0] value, input [W-1:0] rose, input [W-1:0] fell);
            evt_t e;
            e.value = value; e.rose = rose; e.fell = fell;
            q.push_back(e);
        endfunction
    endclass

    // --------------------------------------------------------------
    // Signal-level setup: initiator drives the bundle; target + monitor observe it.
    // --------------------------------------------------------------
    logic clock = 1'b0;
    logic reset = 1'b1;
    wire [W-1:0] gpio;

    always #5ns clock = ~clock;

    gpio_initiator_xtor #(.WIDTH(W)) init_xtor (
        .clock(clock), .reset(reset), .gpio_o(gpio)
    );
    gpio_target_xtor #(.WIDTH(W)) targ_xtor (
        .clock(clock), .reset(reset), .gpio_i(gpio)
    );
    gpio_monitor_xtor #(.WIDTH(W)) mon_xtor (
        .clock(clock), .reset(reset), .gpio_i(gpio)
    );

    // The kit's reusable checker on the DRIVEN output (CHECK_RESET=1). Its
    // synthesizable reset-value assert + covers run here; the concurrent SVA X-check
    // runs when compiled with -DGPIO_PROTO_SVA.
    gpio_proto_checker #(.WIDTH(W), .RESET_VALUE('0), .CHECK_RESET(1'b1)) u_chk (
        .clock(clock), .reset(reset), .line(gpio)
    );

    // Expected event stream (built alongside the stimulus).
    evt_t exp_q[$];

    task automatic push_exp(input [W-1:0] value, input [W-1:0] rose, input [W-1:0] fell);
        evt_t e;
        e.value = value; e.rose = rose; e.fell = fell;
        exp_q.push_back(e);
    endtask

    function automatic int cmp_stream(string who, ref evt_t got[$], ref evt_t exp[$]);
        int errors = 0;
        if (got.size() != exp.size()) begin
            $display("FAIL: %s saw %0d events, expected %0d", who, got.size(), exp.size());
            errors++;
        end
        for (int i = 0; i < exp.size() && i < got.size(); i++) begin
            if (got[i].value !== exp[i].value || got[i].rose !== exp[i].rose ||
                got[i].fell !== exp[i].fell) begin
                $display("FAIL: %s event %0d got {v=0x%02h r=0x%02h f=0x%02h} exp {v=0x%02h r=0x%02h f=0x%02h}",
                    who, i, got[i].value, got[i].rose, got[i].fell,
                    exp[i].value, exp[i].rose, exp[i].fell);
                errors++;
            end
        end
        if (errors == 0)
            $display("[%s] observed %0d change events OK", who, got.size());
        return errors;
    endfunction

    initial begin
        automatic sink                        snk;
        automatic observer                    obs;
        automatic gpio_initiator_xtor_bridge #(W) ibr;
        automatic gpio_target_xtor_bridge    #(W) tbr;
        automatic gpio_monitor_xtor_bridge   #(W) mbr;
        automatic gpio_drive_if #(W)          drv;
        automatic int errors = 0;

        reset = 1'b1;
        repeat (4) @(posedge clock);
        reset = 1'b0;
        @(posedge clock);

        // Build bridges + models, wire by handle.
        ibr = new(init_xtor.u_if);
        snk = new();
        obs = new();
        tbr = new(targ_xtor.u_if, snk);
        mbr = new(mon_xtor.u_if,  obs);
        drv = ibr;                       // driver holds the initiator bridge (drive API)

        tbr.start();
        mbr.start();
        // (initiator bridge has nothing to start)

        // ---- Phase 1: a known sequence of level changes (watch_mask = all-ones) ----
        drv.set('h01);      push_exp('h01, 'h01, 'h00);  repeat (4) @(posedge clock);
        drv.set('h03);      push_exp('h03, 'h02, 'h00);  repeat (4) @(posedge clock);
        drv.set_bits('h80); push_exp('h83, 'h80, 'h00);  repeat (4) @(posedge clock);
        drv.clr_bits('h01); push_exp('h82, 'h00, 'h01);  repeat (4) @(posedge clock);
        drv.set('h00);      push_exp('h00, 'h00, 'h82);  repeat (4) @(posedge clock);

        // ---- Phase 2: watch-mask filtering. Watch only the low nibble. ----
        tbr.configure('h0f);
        mbr.configure('h0f);
        repeat (3) @(posedge clock);     // let the held mask propagate

        drv.set('hf0);      /* masked change = none -> no event */  repeat (4) @(posedge clock);
        drv.set('h0f);      push_exp('h0f, 'h0f, 'h00);             repeat (4) @(posedge clock);

        // Drain: let the last observed change propagate through the FIFOs.
        repeat (20) @(posedge clock);

        errors += cmp_stream("target", snk.q, exp_q);
        errors += cmp_stream("monitor", obs.q, exp_q);

        if (errors == 0) $display("[gpio_proto] PASS");
        else             $display("[gpio_proto] FAIL (%0d errors)", errors);
        $finish;
    end

    // Watchdog so a broken handshake fails fast instead of hanging.
    initial begin
        #200us;
        $fatal(1, "[gpio_proto] TIMEOUT");
    end
endmodule
