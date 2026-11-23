#!/bin/sh
# build.sh <sketch dir> <out dir> - builds the Nano Motor Carrier co-processor (SAMD11) firmware with the
# arduino/ArduinoCore-samd "mkrmotorcarrier" core cloned into Documents/Arduino/hardware/arduino-mc/samd.
# The core expects MattairTech's CMSIS-Atmel; the installed CMSIS-Atmel 1.2.0 works with SAMD / SAMD11 / SAMD11D defined.
# LTO needs gcc-ar archives, -flto + thumb flags at link time, and libgcc inside the link group (gcc 7.2).
T=C:/Users/drago/AppData/Local/Arduino15/packages/arduino/tools
arduino-cli compile --fqbn "arduino-mc:samd:mkrmotorshield:bootloader=4kb,pinmap=complete,lto=enabled" \
  --build-property "runtime.tools.CMSIS-Atmel-1.0.0-mattairtech-1.path=$T/CMSIS-Atmel/1.2.0" \
  --build-property "build.extra_flags=-D__SAMD11D14AS__ -DSAMD=1 -DSAMD11=1 -DSAMD11D=1 {build.usb_flags} {build.pinmap} {build.lto}" \
  --build-property "compiler.ar.cmd=arm-none-eabi-gcc-ar" \
  --build-property "compiler.c.elf.extra_flags=-flto -mcpu=cortex-m0plus -mthumb -Os" \
  --build-property "compiler.arm.cmsis.ldflags=\"-L$T/CMSIS/4.5.0/CMSIS/Lib/GCC/\" -larm_cortexM0l_math -lgcc -lc" \
  --output-dir "$2" "$1"
