# Godot double-precision editor + export template (local-4.7 build entry)
#
# Usage (from this directory):
#   make                # editor + template → ../godot-bin/double/<platform>/<arch>/
#   make editor
#   make template       # template_release
#   make template-debug # template_debug
#   make deps           # platform build deps (accesskit/d3d12/angle or Vulkan SDK)
#   make install        # copy godot/bin → godot-bin only (no rebuild)
#   make clean
#
# Optional: make JOBS=8 ARCH=x86_64 …  (default: scripts auto-detect host)
#
# Windows: tools/build_double.ps1
# macOS/Linux: tools/build_double.sh

JOBS ?=
ARCH ?=

ifeq ($(OS),Windows_NT)
  SCRIPT := tools/build_double.ps1
  RUN := powershell -NoProfile -ExecutionPolicy Bypass -File
  JOBS_ARG := $(if $(JOBS),-Jobs $(JOBS),)
  ARCH_ARG := $(if $(ARCH),-Arch $(ARCH),)
else
  SCRIPT := tools/build_double.sh
  RUN :=
  JOBS_ARG := $(if $(JOBS),--jobs $(JOBS),)
  ARCH_ARG := $(if $(ARCH),--arch $(ARCH),)
endif

.DEFAULT_GOAL := all

.PHONY: help all build deps editor template template-debug install clean

help:
	@echo Targets:
	@echo   make / make all     Build editor + template, install to ../godot-bin/double/...
	@echo   make editor         Build editor + install
	@echo   make template       Build template_release + install
	@echo   make template-debug Build template_debug + install
	@echo   make deps           Install platform build dependencies
	@echo   make install        Install existing godot/bin artifacts only
	@echo   make clean          scons --clean for current double config
	@echo Vars (optional; scripts auto-detect if omitted):
	@echo   JOBS=N   parallel scons jobs
	@echo   ARCH=... x86_64 or arm64

all build:
ifeq ($(OS),Windows_NT)
	$(RUN) "$(SCRIPT)" all $(JOBS_ARG) $(ARCH_ARG)
else
	@chmod +x "$(SCRIPT)"
	@"$(SCRIPT)" all $(JOBS_ARG) $(ARCH_ARG)
endif

deps:
ifeq ($(OS),Windows_NT)
	$(RUN) "$(SCRIPT)" deps $(JOBS_ARG) $(ARCH_ARG)
else
	@chmod +x "$(SCRIPT)"
	@"$(SCRIPT)" deps $(JOBS_ARG) $(ARCH_ARG)
endif

editor:
ifeq ($(OS),Windows_NT)
	$(RUN) "$(SCRIPT)" editor $(JOBS_ARG) $(ARCH_ARG)
else
	@chmod +x "$(SCRIPT)"
	@"$(SCRIPT)" editor $(JOBS_ARG) $(ARCH_ARG)
endif

template:
ifeq ($(OS),Windows_NT)
	$(RUN) "$(SCRIPT)" template $(JOBS_ARG) $(ARCH_ARG)
else
	@chmod +x "$(SCRIPT)"
	@"$(SCRIPT)" template $(JOBS_ARG) $(ARCH_ARG)
endif

template-debug:
ifeq ($(OS),Windows_NT)
	$(RUN) "$(SCRIPT)" template-debug $(JOBS_ARG) $(ARCH_ARG)
else
	@chmod +x "$(SCRIPT)"
	@"$(SCRIPT)" template-debug $(JOBS_ARG) $(ARCH_ARG)
endif

install:
ifeq ($(OS),Windows_NT)
	$(RUN) "$(SCRIPT)" install $(JOBS_ARG) $(ARCH_ARG)
else
	@chmod +x "$(SCRIPT)"
	@"$(SCRIPT)" install $(JOBS_ARG) $(ARCH_ARG)
endif

clean:
ifeq ($(OS),Windows_NT)
	$(RUN) "$(SCRIPT)" clean $(JOBS_ARG) $(ARCH_ARG)
else
	@chmod +x "$(SCRIPT)"
	@"$(SCRIPT)" clean $(JOBS_ARG) $(ARCH_ARG)
endif
