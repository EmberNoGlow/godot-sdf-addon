NIM := nim
SRC := main.nim
OUT := ../bin/iso2m

FLAGS := --mm:arc \
         -d:release \
         --opt:speed \
         --passL:"-Wl,-rpath,'\$$ORIGIN'"

.PHONY: all clean run

all: $(OUT)

$(OUT): $(SRC) $(wildcard src/*.nim)
	$(NIM) c $(FLAGS) --out:$(OUT) $(SRC)

run: $(OUT)
	$(OUT)

clean:
	rm -f $(OUT)
