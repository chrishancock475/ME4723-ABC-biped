#include "ServoMotor.h"
#include "wiring_private.h"

// ABC biped (2026-11-20): duty > 255 is a pulse width in microseconds (500..2600). The servo timer TCC0 runs at
// 48 MHz / 16 = 3 MHz with PER 0xFFFF (21.8 ms frame), so 1 us = 3 counts: 0.33 us steps instead of the stock 8-bit
// duty (85 us, about 7.6 deg per step). duty 0..255 = stock 8-bit duty; duty < 0 = servo off (pin released).
// Runs inside receiveEvent with interrupts off, so switching the shared write resolution is safe.
void ServoMotor::setDuty(int duty) {
  this->duty = duty;
  if (duty < 0) {
    pinMode(pin, INPUT);
    on = false;
  } else if (duty > 255) {
    if (duty > 2600) duty = 2600;
    analogWriteResolution(16);
    analogWrite(pin, (uint32_t)duty * 3);
    analogWriteResolution(8);
    on = true;
  } else {
    analogWrite(pin, duty);
    on = true;
  }
}

// 0.3s, synchronised frames (command SET_SERVOS_US_SYNC): the controller sends all four widths in one message and the
// frame restarts at once (restartFrame), so a new width reaches the servo within the I2C transfer instead of waiting
// up to a whole 21.8 ms frame. If the messages stop, TCC0 keeps running its 21.8 ms frames with the last widths.
void ServoMotor::setUs(int us) {
  if (us == 0) return;
  if (us < 0) { if (on) setDuty(-1); return; }
  if (us < 300) us = 300;
  if (us > 2600) us = 2600;
  if (!on && !TCC0->CTRLA.bit.ENABLE) { setDuty(us); return; }   // timer not running yet: analogWrite sets it up (writes CC)
  if (!on) { pinPeripheral(pin, PIO_TIMER_PWM); on = true; }       // timer running: pin to the timer, CC below (not analogWrite's CCB)
  // The live compare register only, and no unbounded waits: the frame restarts every 20 ms, before the 21.8 ms period
  // ends, so the timer never reaches its UPDATE and a buffered (CCB) write would stay busy for ever (0.3s hung the I2C
  // bus that way, 2026-11-20).
  uint8_t ch = GetTCChannelNumber(g_APinDescription[pin].ulTCChannel);
  TCC0->CC[ch].reg = (uint32_t)us * 3;
  for (int n = 0; n < 200 && (TCC0->SYNCBUSY.reg & (TCC_SYNCBUSY_CC0 << ch)); n++);
  duty = us;
}

void ServoMotor::restartFrame() {
  // 0.3v: in synchronised mode the timer's own period is 40 ms (120000 counts; TCC0 is 24-bit), longer than any frame
  // gap from the controller (20 ms, 25-30 ms when its loop overruns). With the stock 21.8 ms period a late frame came
  // about 3 ms after the timer's own pulse, giving two pulses 3 ms apart: every servo twitched every few seconds (0.3u).
  // If the frames stop, the servos keep their last widths at 25 Hz.
  if (TCC0->PER.reg != 120000) {
    TCC0->PER.reg = 120000;
    for (int n = 0; n < 200 && (TCC0->SYNCBUSY.reg & TCC_SYNCBUSY_PER); n++);
  }
  TCC0->CTRLBSET.reg = TCC_CTRLBSET_CMD_RETRIGGER;
  for (int n = 0; n < 200 && (TCC0->SYNCBUSY.reg & TCC_SYNCBUSY_CTRLB); n++);
}

void ServoMotor::setFrequency(int frequency) {
  // NB: not implemented at the moment!
  //this->frequency = frequency;
}
