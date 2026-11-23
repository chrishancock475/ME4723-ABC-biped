#include "ServoMotor.h"

// ABC biped (2026-11-20): duty > 255 is a pulse width in microseconds (500..2500). The servo timer TCC0 runs at
// 48 MHz / 16 = 3 MHz with PER 0xFFFF (21.8 ms frame), so 1 us = 3 counts: 0.33 us steps instead of the stock 8-bit
// duty (85 us, about 7.6 deg per step). duty 0..255 = stock 8-bit duty; duty < 0 = servo off (pin released).
// Runs inside receiveEvent with interrupts off, so switching the shared write resolution is safe.
void ServoMotor::setDuty(int duty) {
  this->duty = duty;
  if (duty < 0) {
    pinMode(pin, INPUT);
  } else if (duty > 255) {
    if (duty > 2600) duty = 2600;
    analogWriteResolution(16);
    analogWrite(pin, (uint32_t)duty * 3);
    analogWriteResolution(8);
  } else {
    analogWrite(pin, duty);
  }
}

void ServoMotor::setFrequency(int frequency) {
  // NB: not implemented at the moment!
  //this->frequency = frequency;
}
