// GPIO input API -- delivery of one observed level change (target archetype).
//
// The target side is a one-way consumer of an INPUT bundle: it samples the WIDTH
// lines, detects each transition, and delivers the change to a host sink.
//
// CONSUMER wiring (push primary): a host SINK implements gpio_input_if; the
// gpio_target_xtor_bridge HOLDS that sink handle and start()-forks a run() loop that
// pops each change event off the transactor interface and DELIVERS it by calling
// changed() -- so here value/rose/fell are INPUTS to the sink. changed() is a TASK
// so the sink may apply backpressure to the delivery path. For simple pull-style
// tests, the transactor interface also offers its own blocking wait_change(output ...).
//
//   value : the new observed level on the WIDTH lines.
//   rose  : bits that went 0->1 since the previous observed value (edge/interrupt).
//   fell  : bits that went 1->0. rose & fell == 0; rose | fell != 0.
interface class gpio_input_if #(int WIDTH = 32);

    // Receive one observed level change (called by the bridge).
    pure virtual task changed(
            input [WIDTH-1:0] value,
            input [WIDTH-1:0] rose,
            input [WIDTH-1:0] fell);

endclass
