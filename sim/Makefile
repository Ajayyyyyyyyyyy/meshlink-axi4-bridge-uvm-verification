#-------------------------------------------------------------------------------
# Makefile - Cadence Xcelium regression flow for the MeshLink2AXI UVM
# verification environment.
#
# Usage:
#   make compile                 # elaborate the testbench (xrun -elaborate)
#   make test TEST=<test_name>   # run a single test, e.g.:
#                                 #   make test TEST=write_readback_test
#   make regress                 # run the full focused-test regression list
#   make waves TEST=<test_name>  # run a test with waveform dumping enabled
#   make clean                   # remove sim artifacts / xcelium work dirs
#
# Individual test names (see src/tests/):
#   write_readback_test
#   burst_read_sweep_test
#   addr_granularity_test
#   atomic_ops_test
#-------------------------------------------------------------------------------

XRUN        := xrun
UVM_HOME    ?= $(CDS_INST_DIR)/tools/methodology/UVM/CDNS-1.2
SRC_DIR     := ../src
LOG_DIR     := logs
WORK_DIR    := xcelium.d

# Default seed keeps regressions reproducible; override with SEED=<n>.
SEED        ?= 1
VERBOSITY   ?= UVM_MEDIUM
TEST        ?= write_readback_test

COMPILE_OPTS := \
	-uvm \
	-sv \
	-access +rwc \
	-timescale 1ns/1ps \
	-incdir $(SRC_DIR) \
	-incdir $(SRC_DIR)/env \
	-incdir $(SRC_DIR)/agents \
	-incdir $(SRC_DIR)/tests \
	-incdir $(SRC_DIR)/top

# Compile order matters: the interface files are standalone compilation
# units and must be visible before the package that references virtual
# interface handles of their types.
SRC_FILES := \
	$(SRC_DIR)/env/meshlink_if.sv \
	$(SRC_DIR)/top/axi4_if.sv \
	$(SRC_DIR)/meshlink_pkg.sv \
	$(SRC_DIR)/top/meshlink2axi_dut_stub.sv \
	$(SRC_DIR)/top/tb_top.sv

REGRESSION_TESTS := \
	write_readback_test \
	burst_read_sweep_test \
	addr_granularity_test \
	atomic_ops_test

.PHONY: all compile test regress waves clean help

all: test

help:
	@echo "Targets: compile | test TEST=<name> | regress | waves TEST=<name> | clean"

compile:
	@mkdir -p $(LOG_DIR)
	$(XRUN) -elaborate $(COMPILE_OPTS) $(SRC_FILES) \
		-l $(LOG_DIR)/compile.log

test: compile
	@mkdir -p $(LOG_DIR)
	$(XRUN) -R $(COMPILE_OPTS) $(SRC_FILES) \
		+UVM_TESTNAME=$(TEST) \
		+UVM_VERBOSITY=$(VERBOSITY) \
		-svseed $(SEED) \
		-l $(LOG_DIR)/$(TEST).log

waves: compile
	@mkdir -p $(LOG_DIR)
	$(XRUN) -R $(COMPILE_OPTS) $(SRC_FILES) \
		+UVM_TESTNAME=$(TEST) \
		+UVM_VERBOSITY=$(VERBOSITY) \
		+WAVES \
		-svseed $(SEED) \
		-l $(LOG_DIR)/$(TEST).waves.log

regress:
	@mkdir -p $(LOG_DIR)
	@for t in $(REGRESSION_TESTS); do \
		echo "=== Running $$t ==="; \
		$(MAKE) test TEST=$$t SEED=$(SEED) || exit 1; \
	done
	@echo "=== Regression complete: see $(LOG_DIR)/*.log ==="

clean:
	rm -rf $(WORK_DIR) $(LOG_DIR) *.shm *.trn *.diag *.key .simvision \
		waves.vcd xrun.history xrun.log xcelium.d INCA_libs

