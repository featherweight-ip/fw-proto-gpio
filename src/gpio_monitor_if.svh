// GPIO monitor API -- observe one level change on a passively tapped bundle.
//
// A monitor taps a GPIO bundle (driven or observed by someone else) and publishes
// each transition. observe() is a FUNCTION (non-blocking) -- monitor APIs may not
// block. Implemented by a subscriber; the gpio_monitor_xtor_bridge HOLDS it and
// calls it for each observed change.
//
//   value : the new observed level on the WIDTH lines.
//   rose  : bits that went 0->1 (edge/interrupt); fell : bits that went 1->0.
interface class gpio_monitor_if #(int WIDTH = 32);

    // Publish one observed level change to the subscriber (non-blocking).
    pure virtual function void observe(
            input [WIDTH-1:0] value,
            input [WIDTH-1:0] rose,
            input [WIDTH-1:0] fell);

endclass
