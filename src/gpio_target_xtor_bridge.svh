// Target transactor bridge -- the CONSUMER side. Holds a handle to the signal-level
// transactor interface (gpio_target_xtor_if) AND a handle to the host SINK that
// implements gpio_input_if. start() forks the run() service loop: block for each
// observed change event, then deliver it to the sink (push primary). Also IMPLEMENTS
// gpio_config_if so the watch mask can be set through the same API surface.
// Parameterized by WIDTH (threaded end to end).
class gpio_target_xtor_bridge #(int WIDTH = 32)
        implements gpio_config_if #(WIDTH);

    virtual gpio_target_xtor_if #(WIDTH) vif;
    gpio_input_if #(WIDTH)               sink;    // host consumer of change events

    function new(virtual gpio_target_xtor_if #(WIDTH) vif,
                 gpio_input_if #(WIDTH) sink);
        this.vif  = vif;
        this.sink = sink;
    endfunction

    // Launch the delivery loop as a background thread.
    task start();
        fork
            run();
        join_none
    endtask

    // Deliver each observed change to the sink.
    task run();
        forever begin
            automatic logic [WIDTH-1:0] value;
            automatic logic [WIDTH-1:0] rose;
            automatic logic [WIDTH-1:0] fell;
            vif.wait_change(value, rose, fell);   // blocking: next change event
            sink.changed(value, rose, fell);      // hand it to the host sink
        end
    endtask

    // gpio_config_if: set the held watch mask.
    virtual task configure(input [WIDTH-1:0] watch_mask);
        vif.configure(watch_mask);
    endtask
endclass
