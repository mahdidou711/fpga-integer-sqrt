CC ?= cc
CFLAGS ?= -O2 -Wall -Wextra
HOST_TEST_DIR := nios2/Software/software_sqrt/host_test
HOST_TEST := build/test_isqrt_exhaustive

.PHONY: test clean

test: $(HOST_TEST)
	./$(HOST_TEST)

$(HOST_TEST): $(HOST_TEST_DIR)/test_isqrt_exhaustive.c $(HOST_TEST_DIR)/../app/isqrt.h
	mkdir -p $(@D)
	$(CC) $(CPPFLAGS) $(CFLAGS) $< $(LDFLAGS) $(LDLIBS) -o $@

clean:
	rm -f $(HOST_TEST)
	@test ! -d build || rmdir build
