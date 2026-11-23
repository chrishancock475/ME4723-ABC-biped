#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\src\\Encoder\\Encoder.cpp"

#include "Encoder.h"

// Yes, all the code is in the header file, to provide the user
// configure options with #define (before they include it), and
// to facilitate some crafty optimizations!

Encoder_internal_state_t * Encoder::interruptArgs[];


