#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\FreeRAM.h"
extern "C" char *sbrk(int i);
int FreeRam (void)
{
    char stack_dummy = 0;
    return &stack_dummy - sbrk(0);
}
