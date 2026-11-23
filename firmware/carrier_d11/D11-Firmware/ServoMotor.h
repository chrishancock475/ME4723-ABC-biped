#include "Arduino.h"

class ServoMotor {
  public:
    ServoMotor(int pinA) : pin(pinA) {
      pinMode(pinA, OUTPUT);
    };
    void setDuty(int duty);
    void setFrequency(int frequency);
    void setUs(int us);            // ABC biped 0.3s: pulse width now (us > 0), off (us < 0), unchanged (0)
    static void restartFrame();    // restart the servo timer: every servo pulses now with its new width
  private:
    int pin;
    int duty = 0;
    int frequency = 50;
    bool on = false;
};
