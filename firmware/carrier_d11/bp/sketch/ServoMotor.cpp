#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\ServoMotor.cpp"
#include "ServoMotor.h"

void ServoMotor::setDuty(int duty) {
  this->duty = duty;
  if (duty < 0) {
    pinMode(pin, INPUT);
  } else {
    analogWrite(pin, duty);
  }
}

void ServoMotor::setFrequency(int frequency) {
  // NB: not implemented at the moment!
  //this->frequency = frequency;
}
