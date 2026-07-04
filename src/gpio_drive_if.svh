// GPIO drive API -- the one-way DRIVE operation (initiator archetype).
//
// A GPIO output bundle is a held level: the current WIDTH-bit vector on the pins.
// There is no handshake and no response -- driving is latest-value-wins.
//
// PROVIDER: the gpio_initiator_xtor_bridge IMPLEMENTS these; a driver calls them to
// change the driven level. Width is threaded end to end (design: no fixed carrier).
//
//   value : the vector to drive onto the WIDTH output lines.
//   mask  : bits to set (set_bits) or clear (clr_bits), leaving the rest held.
interface class gpio_drive_if #(int WIDTH = 32);

    // Drive the whole vector (latest-value-wins).
    pure virtual task set(input [WIDTH-1:0] value);

    // Read-modify-write helpers on the held level: value |= mask / value &= ~mask.
    pure virtual task set_bits(input [WIDTH-1:0] mask);
    pure virtual task clr_bits(input [WIDTH-1:0] mask);

endclass
