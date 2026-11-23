#include <Arduino.h>
#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
#include <Wire.h>
#include "EncoderWrapper.h"
#include "Battery.h"
#include "DCMotor.h"
#include "ServoMotor.h"
#include "Common.h"
#include "Events.h"
#include "PID.h"
#include "FreeRAM.h"

#define Fix16 mn::MFixedPoint::FpF32<8>

// grab core from https://github.com/arduino/ArduinoCore-samd/tree/mkrmotorcarrier
// compile me with target arduino:samd:mkrmotorshield:bootloader=0kb,pinmap=complete,lto=disabled during development
// compile me with target arduino:samd:mkrmotorshield:bootloader=4kb,pinmap=complete,lto=enabled for release

const char* FW_VERSION = "0.20";

DCMotor* dcmotors[2];
ServoMotor* servos[4];
EncoderWrapper* encoders[2];
PIDWrapper* pid_control[2];
Battery* battery;

#line 25 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void led_on();
#line 40 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void setup();
#line 78 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void loop();
#line 88 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void receiveEvent(int howMany);
#line 181 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void requestEvent();
#line 239 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void requestAttention(int cause);
#line 246 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void getFWVersion();
#line 250 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void getInternalTemperature();
#line 254 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void reboot();
#line 25 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\D11-Firmware.ino"
void led_on() {
  digitalWrite(LED_BUILTIN, HIGH);
}

typedef struct {
  Fix16 P;
  Fix16 I;
  Fix16 D;
} PIDGains;

union PIDData {
  Fix16 txFloat;
  uint8_t txArray[4];
} PIDGain;

void setup() {

  WDT->CTRL.reg &= ~WDT_CTRL_ENABLE;
  while (WDT->STATUS.reg & WDT_STATUS_SYNCBUSY);

  //temp_init();
  battery = new Battery(ADC_BATTERY);

  dcmotors[0] = new DCMotor(MOTOR_1_COUNTER, MOTOR_1_PIN_A, MOTOR_1_PIN_B);
  dcmotors[1] = new DCMotor(MOTOR_2_COUNTER, MOTOR_2_PIN_A, MOTOR_2_PIN_B),

  servos[0] = new ServoMotor(PWM_PIN_SERVO_1);
  servos[1] = new ServoMotor(PWM_PIN_SERVO_2);
  servos[2] = new ServoMotor(PWM_PIN_SERVO_3);
  servos[3] = new ServoMotor(PWM_PIN_SERVO_4);

  encoders[0] = new EncoderWrapper(ENCODER_2_PIN_A, ENCODER_2_PIN_B, 1);
  encoders[1] = new EncoderWrapper(ENCODER_1_PIN_A, ENCODER_1_PIN_B, 0);

  pid_control[0] = new PIDWrapper(encoders[0]->position, encoders[0]->velocity, dcmotors[0], 0, 10, 100); //10 ms period velo, 100 ms period pos
  pid_control[1] = new PIDWrapper(encoders[1]->position, encoders[1]->velocity, dcmotors[1], 1, 10, 100);

  Wire.begin(I2C_ADDRESS);
  Wire.onRequest(requestEvent);
  Wire.onReceive(receiveEvent);
  pinMode(LED_BUILTIN, OUTPUT);
  pinMode(IRQ_PIN, OUTPUT);
  analogWriteResolution(8);
}

volatile uint8_t command = 0;
volatile uint8_t target = 0;
volatile uint8_t irq_status = 0;
volatile unsigned long nextTimedEvent = 0;
volatile unsigned long lastMessageReceived = 0;

bool irq_enabled = true;

void loop() {
  if (command == RESET || ((lastMessageReceived != 0) && (millis() - lastMessageReceived > 10000))) {
    reboot();
  }
  if (command == PING) {
    lastMessageReceived = millis();
  }
  executeTimedEvents();
}

void receiveEvent(int howMany) {
  noInterrupts();
  command = Wire.read();

  if (command < GET_VERSION) {
    // empty buffer
    while (Wire.available()) {
      Wire.read();
    }
    interrupts();
    return;
  }

  if (Wire.available()) {
    target = Wire.read();
  } else {
    interrupts();
    return;
  }
  int value = 0;


  if (!Wire.available()) {
    interrupts();
    return;
  }

  uint8_t buf[12];
  int i = 0;
  while (Wire.available() && i < sizeof(buf)) {
    buf[i++] = (uint8_t)Wire.read();
  }

  // copies the bytes to int
  memcpy(&value, buf, sizeof(value));

  switch (command) {
    case SET_PWM_DUTY_CYCLE_SERVO:
      servos[target]->setDuty(value);
      break;
    case SET_PWM_FREQUENCY_SERVO:
      servos[target]->setFrequency(value);
      break;
    case SET_PWM_DUTY_CYCLE_DC_MOTOR:
      ((PIDWrapper*)dcmotors[target]->pid)->stop();
      dcmotors[target]->setDuty(value);
      break;
    case SET_PWM_FREQUENCY_DC_MOTOR:
      dcmotors[target]->setFrequency(value);
      break;
    case RESET_COUNT_ENCODER:
      encoders[target]->resetCounter(value);
      break;
    case SET_INTERRUPT_ON_COUNT_ENCODER:
      encoders[target]->setIrqOnCount(value);
      break;
    case SET_INTERRUPT_ON_VELOCITY_ENCODER:
      encoders[target]->setIrqOnVelocity(value);
      break;
    case SET_PID_GAIN_CL_MOTOR:
      {
        Fix16 P = *((Fix16*)&buf[0]);
        Fix16 I = *((Fix16*)&buf[4]);
        Fix16 D = *((Fix16*)&buf[8]);
        pid_control[target]->setGains(P, I, D);
        break;
      }
    case RESET_PID_GAIN_CL_MOTOR:
      pid_control[target]->resetGains();
      break;
    case SET_CONTROL_MODE_CL_MOTOR:
      pid_control[target]->setControlMode((cl_control)value);
      break;
    case SET_POSITION_SETPOINT_CL_MOTOR:
      pid_control[target]->setSetpoint(TARGET_POSITION, Fix16(value * 1.0)); //Change to integer. "value" is a 32 bit data type in this case (int).
      break;
    case SET_VELOCITY_SETPOINT_CL_MOTOR:
      pid_control[target]->setSetpoint(TARGET_VELOCITY, Fix16(value * 1.0)); //Change to integer
      break;
    case SET_MAX_ACCELERATION_CL_MOTOR: {
        pid_control[target]->setMaxAcceleration(Fix16(value * 1.0));
        break;
      }
    case SET_MAX_VELOCITY_CL_MOTOR:
      pid_control[target]->setMaxVelocity(Fix16(value * 1.0));
      break;
    case SET_MIN_MAX_DUTY_CYCLE_CL_MOTOR:
      pid_control[target]->setLimits(*((int16_t*)&buf[0]), *((int16_t*)&buf[2]));
      break;
  }
  interrupts();
}

void requestEvent() {
  noInterrupts();
  //deassert IRQ
  if (irq_enabled) {
    digitalWrite(IRQ_PIN, HIGH);
  }

  // Always reply with irq status
  Wire.write(irq_status);

  switch (command) {
    case GET_VERSION:
      getFWVersion();
      break;
    case GET_RAW_COUNT_ENCODER:
      encoders[target]->getRawCount();
      break;
    case GET_OVERFLOW_UNDERFLOW_STATUS_ENCODER:
      encoders[target]->getOverflowUnderflow();
      break;
    case GET_COUNT_PER_SECOND_ENCODER:
      encoders[target]->getCountPerSecond();
      break;
    case GET_RAW_ADC_BATTERY:
      battery->getRaw();
      break;
    case GET_CONVERTED_ADC_BATTERY:
      battery->getConverted();
      break;
    case GET_FILTERED_ADC_BATTERY:
      battery->getFiltered();
      break;
    case GET_INTERNAL_TEMP:
      getInternalTemperature();
      break;
    case CLEAR_IRQ:
      Wire.write((int)irq_status);
      irq_status = 0;
      break;
    case GET_FREE_RAM:
      Wire.write((int)FreeRam());
      break;
    case GET_PID_VAL:
      Fix16 gains[3];
      pid_control[target]->getGains((Fix16*)gains);

      PIDGains pidGains;
      pidGains.P = gains[0];
      pidGains.I = gains[1];
      pidGains.D = gains[2];

      Wire.write((uint8_t*)&pidGains, sizeof(pidGains));

      break;
  }
  interrupts();
}

void requestAttention(int cause) {
  irq_status |= (1 << cause);
  if (irq_enabled) {
    digitalWrite(IRQ_PIN, LOW);
  }
}

void getFWVersion() {
  Wire.write(FW_VERSION);
}

void getInternalTemperature() {
  //Wire.write(temp_raw_to_mdeg(temp_read_raw()));
}

void reboot() {
  NVIC_SystemReset();
}

#line 1 "C:\\Users\\drago\\Documents\\ME4723 Biped Analysis\\firmware\\carrier_d11\\D11-Firmware\\adc.ino"
#if 0

#define WAIT_ADC_SYNC while (ADC->STATUS.bit.SYNCBUSY) {}
#define WAIT_ADC_RESET while (ADC->CTRLA.bit.SWRST) {}

void adc_reset() {
  WAIT_ADC_SYNC
  ADC->CTRLA.bit.ENABLE = 0;  //disable DAC
  WAIT_ADC_SYNC
  ADC->CTRLA.bit.SWRST = 1;   //reset ADC
  WAIT_ADC_SYNC
  WAIT_ADC_RESET
}

void adc_init() {
  //make sure the digital interface clock is enabled (should be already after reset)
  PM->APBCMASK.reg |= PM_APBCMASK_ADC;

  // Enable ADC conversion clock, take from GCLK0
  GCLK->CLKCTRL.reg = GCLK_CLKCTRL_ID( GCM_ADC ) |
                      GCLK_CLKCTRL_GEN_GCLK0     |
                      GCLK_CLKCTRL_CLKEN ;

  //reset ADC to defaults
  adc_reset();

  //Control B: Prescaler (/256), resolution selection (16 bit), correction enable (no), freerun mode (no)
  ADC->CTRLB.reg = 0x610;
  WAIT_ADC_SYNC

  //sample time in half clock cycles will be set before conversion, set to max (slow but high impedance)
  ADC->SAMPCTRL.reg = 0x3f;
  WAIT_ADC_SYNC

  //enable accumulation / averaging: 1024 samples to 16 bit resolution
  ADC->AVGCTRL.reg = 0x0a;
  WAIT_ADC_SYNC

  adc_read(0x18, true);  //dummy read a generic channel, discard result
}

uint32_t adc_read(uint8_t channel, bool onevolt) {

  if (onevolt) { //one volt full scale: use internal 1.0V reference, gain 1
    ADC->INPUTCTRL.bit.GAIN = ADC_INPUTCTRL_GAIN_1X_Val;
    ADC->REFCTRL.bit.REFSEL = ADC_REFCTRL_REFSEL_INT1V_Val;
    WAIT_ADC_SYNC
    ADC->INPUTCTRL.reg = channel | 0x1800; //select channel as MUXPOS, MUXNEG = internal GND
    WAIT_ADC_SYNC
  } else {  //3.3V full: use half supply as reference, set gain to 0.5
    ADC->INPUTCTRL.bit.GAIN = ADC_INPUTCTRL_GAIN_DIV2_Val;
    ADC->REFCTRL.bit.REFSEL = ADC_REFCTRL_REFSEL_INTVCC1_Val;
    WAIT_ADC_SYNC
    ADC->INPUTCTRL.reg = channel | 0x1900; //select channel as MUXPOS, MUXNEG = IO GND
    WAIT_ADC_SYNC
  }  
  
  ADC->SAMPCTRL.reg = 0x3f;            //make sure we're sampling slowly
  WAIT_ADC_SYNC

  ADC->CTRLA.bit.ENABLE = 1;              //enable ADC
  WAIT_ADC_SYNC

  ADC->SWTRIG.bit.START = 1;                // Start ADC conversion
  while (!(ADC->INTFLAG.bit.RESRDY)) {}     //wait until ADC conversion is done
  WAIT_ADC_SYNC
  uint32_t val = ADC->RESULT.reg;

  ADC->INTFLAG.reg = ADC_INTFLAG_RESRDY;  // clear result ready flag
  WAIT_ADC_SYNC
  
  ADC->CTRLA.bit.ENABLE = 0; //disable ADC
  WAIT_ADC_SYNC

  return val;
}


#define ADC_TEMP_CHANNEL 0x18

void temp_init() {
  SYSCTRL->VREF.reg |= SYSCTRL_VREF_TSEN;   //enable temperature sensor, route to ADC
  adc_init();
}

uint32_t temp_read_raw() {  //returns 16 bit.
  return adc_read(ADC_TEMP_CHANNEL, true);
}

int32_t temp_raw_to_mdeg(uint32_t raw) {
  int32_t adc = raw;
  //use device factory calibration values for temperature conversion (simplified)
  uint32_t* tmpLogBase = (uint32_t*)0x00806030;
  uint32_t tmpLog0 = tmpLogBase[0];
  uint32_t tmpLog1 = tmpLogBase[1];
  uint8_t roomInt = tmpLog0 & 0xff;
  uint8_t roomFrac = (tmpLog0 >> 8) & 0x0f;
  uint8_t hotInt = (tmpLog0 >> 12) & 0xff;
  uint8_t hotFrac = (tmpLog0 >> 20) & 0x0f;
  int32_t roomADC = ((tmpLog1 >> 8) & 0xfff) << 4;
  int32_t hotADC = ((tmpLog1 >> 20) & 0xfff) << 4;
  int32_t roomMdeg = 1000 * roomInt + 100 * roomFrac;
  int32_t hotMdeg = 1000 * hotInt + 100 * hotFrac;
  int32_t mdeg = roomMdeg + ((hotMdeg-roomMdeg) * (adc-roomADC)) / (hotADC-roomADC);
  return mdeg;
}

#endif

