// Initiator transactor bridge -- the PROVIDER side. Holds a handle to the signal-
// level transactor interface (gpio_initiator_xtor_if) and IMPLEMENTS the drive API
// (gpio_drive_if). set()/set_bits()/clr_bits() forward to the interface's held-shadow
// task API. A driver holds this bridge as a gpio_drive_if handle. Parameterized by
// WIDTH (threaded end to end).
class gpio_initiator_xtor_bridge #(int WIDTH = 32)
        implements gpio_drive_if #(WIDTH);

    virtual gpio_initiator_xtor_if #(WIDTH) vif;

    function new(virtual gpio_initiator_xtor_if #(WIDTH) vif);
        this.vif = vif;
    endfunction

    // The initiator is call-driven (set() writes the shadow inline), so nothing to
    // start.
    task start();
    endtask

    virtual task set(input [WIDTH-1:0] value);
        vif.set(value);
    endtask

    virtual task set_bits(input [WIDTH-1:0] mask);
        vif.set_bits(mask);
    endtask

    virtual task clr_bits(input [WIDTH-1:0] mask);
        vif.clr_bits(mask);
    endtask
endclass
