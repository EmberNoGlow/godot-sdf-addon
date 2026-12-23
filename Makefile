ADDON_DIR   := addons/sdf_byeng
BIN_DIR     := $(ADDON_DIR)/bin
INC_DIR     := $(ADDON_DIR)/include
RUNTIME_DIR := $(ADDON_DIR)/runtime
NATIVE_DIR  := $(ADDON_DIR)/native

RUNTIME_LINUX := $(RUNTIME_DIR)/linux
RUNTIME_WIN   := $(RUNTIME_DIR)/windows

TCC_SRC         := thirdparty/tinycc
BUILD_TMP_LINUX := /tmp/tcc_build_linux
BUILD_TMP_WIN   := /tmp/tcc_build_win

JOBS      := $(shell nproc)
CC        := gcc
MINGW_CC  := x86_64-w64-mingw32-gcc
MINGW_AR  := x86_64-w64-mingw32-ar
NIM       := nim

ISO2M_LINUX := $(BIN_DIR)/iso2m
ISO2M_WIN   := $(BIN_DIR)/iso2m.exe

NIM_COMMON := --mm:arc -d:release --opt:speed
NIM_LINUX  := $(NIM_COMMON) --passL:"-Wl,-rpath,'\$$ORIGIN'"
NIM_WIN    := $(NIM_COMMON) -d:mingw --cpu:amd64

LIBTCC1_SRC := $(TCC_SRC)/lib/libtcc1.c \
               $(TCC_SRC)/lib/alloca.S \
               $(TCC_SRC)/lib/alloca-bt.S \
               $(TCC_SRC)/lib/stdatomic.c \
               $(TCC_SRC)/lib/builtin.c

.PHONY: all linux windows tinycc-linux tinycc-win runtime-headers iso2m-linux iso2m-win clean clean-all

all: linux

linux: tinycc-linux iso2m-linux

windows: tinycc-win iso2m-win

runtime-headers:
	@echo "==> Installing headers & freestanding stubs"
	mkdir -p $(BIN_DIR) $(INC_DIR) $(RUNTIME_DIR)/include
	touch $(BIN_DIR)/.gdignore $(INC_DIR)/.gdignore $(RUNTIME_DIR)/.gdignore
	cp $(TCC_SRC)/libtcc.h $(INC_DIR)/
	cp $(TCC_SRC)/include/tccdefs.h $(RUNTIME_DIR)/include/
	printf '#ifndef _STDBOOL_H\n#define _STDBOOL_H\n#define bool _Bool\n#define true 1\n#define false 0\n#endif\n' > $(RUNTIME_DIR)/include/stdbool.h
	printf '#ifndef _STDDEF_H\n#define _STDDEF_H\ntypedef __SIZE_TYPE__ size_t;\ntypedef __PTRDIFF_TYPE__ ptrdiff_t;\n#define NULL ((void*)0)\n#endif\n' > $(RUNTIME_DIR)/include/stddef.h
	printf '#ifndef _SDF_MATH_H\n#define _SDF_MATH_H\n\
	float sqrtf(float x);\n\
	float roundf(float x);\n\
	float cosf(float x);\n\
	float sinf(float x);\n\
	float acosf(float x);\n\
	float atan2f(float y, float x);\n\
	float logf(float x);\n\
	float fminf(float a, float b);\n\
	float fmaxf(float a, float b);\n\
	float fabsf(float x);\n\
	float floorf(float x);\n\
	float ceilf(float x);\n\
	float powf(float x, float y);\n\
	#endif\n' > $(RUNTIME_DIR)/include/math.h

tinycc-linux: runtime-headers
	@echo "==> Building TinyCC for Linux"
	mkdir -p $(BUILD_TMP_LINUX) $(RUNTIME_LINUX)
	touch $(BUILD_TMP_LINUX)/config.h
	cd $(TCC_SRC) && ./configure --prefix=$(abspath $(RUNTIME_DIR)) --with-selinux
	$(MAKE) -C $(TCC_SRC) -j$(JOBS) libtcc1.a
	$(CC) -shared -fPIC -O2 \
		-DONE_SOURCE=1 \
		-I$(BUILD_TMP_LINUX) -I$(TCC_SRC) \
		$(TCC_SRC)/libtcc.c \
		-o $(BIN_DIR)/libtcc.so \
		-ldl -lpthread -lm
	cp $(TCC_SRC)/tccdefs_.h $(RUNTIME_DIR)/include/
	cp $(TCC_SRC)/libtcc1.a $(RUNTIME_LINUX)/
	rm -rf $(BUILD_TMP_LINUX)

tinycc-win: runtime-headers
	@echo "==> Building TinyCC for Windows"
	mkdir -p $(BUILD_TMP_WIN)/lib $(RUNTIME_WIN)
	printf '#define TCC_VERSION "0.9.28"\n#define CONFIG_TCCDIR "."\n' > $(BUILD_TMP_WIN)/config.h
	$(MINGW_CC) -shared -O2 \
		-DONE_SOURCE=1 -DLIBTCC_AS_DLL \
		-I$(BUILD_TMP_WIN) -I$(TCC_SRC) \
		$(TCC_SRC)/libtcc.c \
		-o $(BIN_DIR)/libtcc.dll
	for f in $(LIBTCC1_SRC); do \
		$(MINGW_CC) -c -O2 -I$(BUILD_TMP_WIN) -I$(TCC_SRC) $$f -o $(BUILD_TMP_WIN)/lib/$$(basename $$f).o; \
	done
	$(MINGW_CC) -c -O2 \
		-I$(BUILD_TMP_WIN) -I$(TCC_SRC) \
		$(TCC_SRC)/win32/lib/chkstk.S \
		-o $(BUILD_TMP_WIN)/lib/chkstk.S.o
	$(MINGW_AR) rcs $(RUNTIME_WIN)/libtcc1.a $(BUILD_TMP_WIN)/lib/*.o
	rm -rf $(BUILD_TMP_WIN)

iso2m-linux: $(ISO2M_LINUX)

$(ISO2M_LINUX): $(NATIVE_DIR)/main.nim $(wildcard $(NATIVE_DIR)/src/*.nim)
	@echo "==> Building iso2m (Linux)"
	mkdir -p $(BIN_DIR)
	$(NIM) c $(NIM_LINUX) --out:$(ISO2M_LINUX) $(NATIVE_DIR)/main.nim

iso2m-win: $(ISO2M_WIN)

$(ISO2M_WIN): $(NATIVE_DIR)/main.nim $(wildcard $(NATIVE_DIR)/src/*.nim)
	@echo "==> Building iso2m.exe (Windows)"
	mkdir -p $(BIN_DIR)
	$(NIM) c $(NIM_WIN) --out:$(ISO2M_WIN) $(NATIVE_DIR)/main.nim

clean:
	rm -f $(ISO2M_LINUX) $(ISO2M_WIN)

clean-all:
	rm -rf $(BIN_DIR) $(INC_DIR) $(RUNTIME_DIR) $(BUILD_TMP_LINUX) $(BUILD_TMP_WIN)
