// Monitor transactor bridge -- the CONSUMER side. Holds a handle to the signal-level
// transactor interface (gpio_monitor_xtor_if) AND a handle to the subscriber that
// implements gpio_monitor_if. start() forks the run() loop: BLOCK on the transactor's
// wait_change() (one observed change), then publish it via the NON-BLOCKING monitor
// API observe(). Also IMPLEMENTS gpio_config_if so the tap's watch mask can be set.
// Parameterized by WIDTH (threaded end to end).
class gpio_monitor_xtor_bridge #(int WIDTH = 32)
        implements gpio_config_if #(WIDTH);

    virtual gpio_monitor_xtor_if #(WIDTH) vif;
    gpio_monitor_if #(WIDTH)              subscriber;

    function new(virtual gpio_monitor_xtor_if #(WIDTH) vif,
                 gpio_monitor_if #(WIDTH) subscriber);
        this.vif        = vif;
        this.subscriber = subscriber;
    endfunction

    // Launch the observe loop as a background thread.
    task start();
        fork
            run();
        join_none
    endtask

    // Publish each observed change to the subscriber (non-blocking).
    task run();
        forever begin
            automatic logic [WIDTH-1:0] value;
            automatic logic [WIDTH-1:0] rose;
            automatic logic [WIDTH-1:0] fell;
            vif.wait_change(value, rose, fell);        // blocking: next change
            subscriber.observe(value, rose, fell);     // non-blocking publish
        end
    endtask

    // gpio_config_if: set the held watch mask.
    virtual task configure(input [WIDTH-1:0] watch_mask);
        vif.configure(watch_mask);
    endtask
endclass
