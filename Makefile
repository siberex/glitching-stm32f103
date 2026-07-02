SHELL := /usr/bin/env bash
GCC = /usr/bin/env arm-none-eabi-gcc
OCPY = /usr/bin/env arm-none-eabi-objcopy
ODMP = /usr/bin/env arm-none-eabi-objdump
STFLASH = /usr/bin/env st-flash
STINFO = /usr/bin/env st-info
OCD = /usr/bin/env openocd
HEXL = /usr/bin/env hexyl
SCR = /usr/bin/env screen
TR = /usr/bin/env tr
XXD = /usr/bin/env xxd
PYTHON = /usr/bin/env python3

.PHONY: build build_10k build_20k _check_stlink_tools _check_stlink_device payload flash flash_catch patch dump upload_payload lock unlock diff decode clean

_check_stlink_tools:
	@which $(STINFO) > /dev/null || { echo "Error: st-info not found. Install stlink-tools: https://github.com/stlink-org/stlink"; exit 1; }
	@which $(STFLASH) > /dev/null || { echo "Error: st-flash not found. Install stlink-tools: https://github.com/stlink-org/stlink"; exit 1; }

_check_stlink_device:
	@CHIPID=$$($(STINFO) --chipid 2>&1); \
	if [ $$? -ne 0 ]; then \
		echo "Error: ST-LINK not connected."; \
		exit 1; \
	fi; \
	if echo "$$CHIPID" | grep -q "Failed to enter SWD mode"; then \
		echo "Error: MCU not detected. Check wiring."; \
		exit 1; \
	fi; \
	echo "MCU detected: $$CHIPID"

build: _check_stlink_tools _check_stlink_device
	@if $(STINFO) --sram | grep -q '0x2800'; then \
		$(MAKE) build_10k; \
	else \
		$(MAKE) build_20k; \
	fi

build_10k:
	$(GCC) -mcpu=cortex-m3 -mthumb -Os -ffreestanding -nostdlib -nostartfiles -fno-builtin -DSTACK_PTR=0x20002800 -Wl,-T,blinky/link.10K.ld -Wl,--gc-sections blinky/blinky.f1.c -o blinky/blinky.elf
	$(OCPY) -O binary blinky/blinky.elf blinky/blinky.bin

build_20k:
	$(GCC) -mcpu=cortex-m3 -mthumb -Os -ffreestanding -nostdlib -nostartfiles -fno-builtin -DSTACK_PTR=0x20005000 -Wl,-T,blinky/link.20K.ld -Wl,--gc-sections blinky/blinky.f1.c -o blinky/blinky.elf
	$(OCPY) -O binary blinky/blinky.elf blinky/blinky.bin

payload:
	$(GCC) -mcpu=cortex-m3 -mthumb -Os -nostartfiles -Wl,-T,payload/ram.ld payload/entry.S payload/payload.c -o payload/payload.elf
	$(OCPY) -O binary payload/payload.elf payload/payload.bin

flash: _check_stlink_tools _check_stlink_device
	$(STFLASH) write ./blinky/blinky.bin 0x08000000
	$(STFLASH) reset

flash_catch: _check_stlink_tools _check_stlink_device
	$(STFLASH) write catch.bin 0x08000000
	$(STFLASH) reset

patch:
	$(PYTHON) patch.py

dump: _check_stlink_tools _check_stlink_device
	$(STFLASH) read dump.bin 0x08000000 256

upload_payload:
	$(OCD) -f stlink.cfg -f target.cfg -c "init" -c "load_image \"./payload/payload.bin\" 0x20000000" -c "exit"

lock:
	$(OCD) -f stlink.cfg -f target.cfg -c "init" -c "halt" -c "stm32f1x lock 0" -c "shutdown"

unlock:
	$(OCD) -f stlink.cfg -f target.cfg -c "init" -c "halt" -c "stm32f1x unlock 0" -c "shutdown"

diff:
	$(HEXL) blinky/blinky.bin
	$(HEXL) dump.bin

decode:
	$(TR) -d '\r' < catch.txt | $(XXD) -r -p > catch.bin

clean:
	rm -f catch.* blinky/*.bin blinky/*.o blinky/*.elf payload/*.bin payload/*.o payload/*.elf
