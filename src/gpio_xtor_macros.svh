`ifndef INCLUDED_GPIO_XTOR_MACROS_SVH
`define INCLUDED_GPIO_XTOR_MACROS_SVH

// ----------------------------------------------------------------------
// Packed struct template for the signal-level GPIO transactor cores and
// interfaces.
//
// GPIO carries no request/response payload -- a bundle is just WIDTH digital
// lines, and the only "activity" is a LEVEL CHANGE. The driving side (initiator)
// therefore has no streamed struct at all: its output is a held level (a shadow
// register in the transactor interface), not a stream of beats.
//
// The observing sides (target, monitor) DO produce a stream: one CHANGE EVENT per
// observed transition. Each event carries the new value plus the per-bit rise/fall
// masks, so a subscriber gets edge information (interrupt = a bit in `rose`) without
// diffing successive values itself. `changed = rose | fell`; `rose & fell == 0`.
// ----------------------------------------------------------------------

// GPIO change event: the observed value and the bits that rose (0->1) / fell (1->0).
`define GPIO_CHANGE_S(WIDTH) \
    struct packed { \
        bit [WIDTH-1:0] value; \
        bit [WIDTH-1:0] rose; \
        bit [WIDTH-1:0] fell; \
    }

`endif /* INCLUDED_GPIO_XTOR_MACROS_SVH */
