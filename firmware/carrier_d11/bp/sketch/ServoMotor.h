#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\ServoMotor.h"
#include "Arduino.h"

class ServoMotor {
  public:
    ServoMotor(int pinA) : pin(pinA) {
      pinMode(pinA, OUTPUT);
    };
    void setDuty(int duty);
    void setFrequency(int frequency);
  private:
    int pin;
    int duty = 0;
    int frequency = 50;
};
