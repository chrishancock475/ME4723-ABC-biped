#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\Battery.h"
#include "Arduino.h"

class Battery {
  public:
    Battery(int pinA);
    void getRaw();
    void getConverted();
    void getFiltered();
    void readBattery();
  private:
    int pin;
    int readBuf[10];
    uint8_t index;
};
