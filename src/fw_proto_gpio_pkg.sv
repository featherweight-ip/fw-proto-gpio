// GPIO protocol kit -- class layer. The transactor SV interfaces and modules
// (gpio_*_xtor*.sv) are separate compilation units (an interface/module cannot live
// in a package); they are listed alongside this file in the FileSet.
//
// GPIO is a bundle of independent, unidirectional digital lines with NO handshake:
// a line simply holds a level that may change at any time. The APIs are one-way and
// width-parameterized (#(WIDTH), threaded end to end -- no fixed carrier):
//   * gpio_drive_if   -- drive an output bundle (provider: the initiator bridge
//                        IMPLEMENTS set()/set_bits()/clr_bits()).
//   * gpio_input_if   -- receive one level change (a host sink IMPLEMENTS changed();
//                        the target bridge HOLDS it and drives it from a forked
//                        run() loop -- a blocking task, so the sink may backpressure).
//   * gpio_monitor_if -- observe one level change (a subscriber IMPLEMENTS the
//                        non-blocking observe(); the monitor bridge HOLDS it).
//   * gpio_config_if  -- runtime watch-mask config (each observing role's bridge
//                        IMPLEMENTS configure() and forwards it to the interface).
package fw_proto_gpio_pkg;

    // API interface-classes.
    `include "gpio_drive_if.svh"
    `include "gpio_input_if.svh"
    `include "gpio_monitor_if.svh"
    `include "gpio_config_if.svh"

    // Transactor bridges -- hold a virtual transactor-interface and implement (or
    // drive) the API. They reference the transactor SV interfaces by their
    // (unmangled) names, so those interfaces must be compiled in the same image.
    `include "gpio_initiator_xtor_bridge.svh"
    `include "gpio_target_xtor_bridge.svh"
    `include "gpio_monitor_xtor_bridge.svh"

endpackage
