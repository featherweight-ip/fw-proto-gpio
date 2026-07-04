// GPIO runtime-configuration API.
//
// The one runtime-configurable attribute of a GPIO observing role is the WATCH MASK:
// which of the WIDTH input bits generate change events. A change on a bit not set in
// watch_mask is ignored (suppresses event spam on wide ports). Default is all-ones
// (every bit watched).
//
// Configuration is a held LEVEL, not a per-event stream: each observing role's
// transactor bridge IMPLEMENTS gpio_config_if and forwards configure() to the
// transactor interface's configure() task, which latches the value into the held
// cfg_watch_mask driven continuously into the core (see the clocked-copy note in
// gpio_target_xtor_if.sv). The initiator has no runtime config.
//
//   watch_mask : per-bit enable for change detection (1 = watch, 0 = ignore).
interface class gpio_config_if #(int WIDTH = 32);

    pure virtual task configure(input [WIDTH-1:0] watch_mask);

endclass
