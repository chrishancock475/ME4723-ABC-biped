#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\DCMotor.cpp"
#include "DCMotor.h"

void DCMotor::setDuty(int duty) {
  this->duty = duty;
  if (duty == 0) {
    analogWrite(in1, 0);
    analogWrite(in2, 0);
    return;
  }

  // scale duty to period
  duty = duty * 255 / 100;

  if (duty > 0) {
    analogWrite(in1, 0);
    analogWrite(in2, duty);
  } else {
    analogWrite(in2, 0);
    analogWrite(in1, -duty);
  }
}

void DCMotor::setFrequency(int frequency) {
  // NB: not implemented at the moment!
  //this->frequency = frequency;
}
