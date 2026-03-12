# =============================================================================
# Makefile — Async FIFO + CDC Project Build System
# =============================================================================
# Targets:
#   make sim        — Run RTL simulation with Icarus Verilog
#   make sim_questa — Run simulation with Questa/ModelSim
#   make formal     — Run formal verification with SymbiYosys
#   make wave       — Open waveform in GTKWave
#   make clean      — Remove generated files
# =============================================================================

# Tool configuration
IVERILOG  = iverilog
VVP       = vvp
GTKWAVE   = gtkwave
SBY       = sby
QUESTA    = vlog
VSIM      = vsim

# Source files
RTL_FILES = rtl/sync_2ff.sv     \
            rtl/gray_counter.sv  \
            rtl/fifo_mem.sv      \
            rtl/fifo_control.sv  \
            rtl/async_fifo.sv

TB_FILES  = tb/traffic_gen.sv   \
            tb/scoreboard.sv     \
            tb/fifo_tb.sv

FORMAL_FILES = formal/fifo_formal.sv

# Output files
SIM_OUT   = sim_output/fifo_sim
WAVE_FILE = sim_output/fifo_wave.vcd

# Flags
IVERILOG_FLAGS = -g2012 -DSIMULATION -Wall \
                 -I rtl/ -I tb/ \
                 -o $(SIM_OUT)

# =============================================================================
.PHONY: all sim sim_questa formal wave clean help

all: sim

help:
	@echo "========================================================"
	@echo "  Async FIFO + CDC Project Build System"
	@echo "========================================================"
	@echo "  make sim        - Icarus Verilog simulation"
	@echo "  make sim_questa - Questa/ModelSim simulation"
	@echo "  make formal     - SymbiYosys formal verification"
	@echo "  make wave       - View waveform (GTKWave)"
	@echo "  make clean      - Remove generated files"
	@echo "========================================================"

# Create output directory
sim_output:
	mkdir -p sim_output

# =============================================================================
# Icarus Verilog simulation
# =============================================================================
sim: sim_output
	@echo "==> Compiling with Icarus Verilog..."
	$(IVERILOG) $(IVERILOG_FLAGS) $(RTL_FILES) $(TB_FILES)
	@echo "==> Running simulation..."
	cd sim_output && $(VVP) fifo_sim
	@echo "==> Simulation complete. VCD saved to $(WAVE_FILE)"

# =============================================================================
# Questa/ModelSim simulation
# =============================================================================
sim_questa:
	@echo "==> Compiling with Questa..."
	mkdir -p work
	$(QUESTA) -sv +define+SIMULATION $(RTL_FILES) $(TB_FILES)
	@echo "==> Running simulation..."
	$(VSIM) -t 1ps fifo_tb -do "run -all; quit -f"

# =============================================================================
# Formal verification with SymbiYosys
# =============================================================================
formal:
	@echo "==> Running formal verification..."
	$(SBY) -f formal/fifo_formal.sby
	@echo "==> Formal verification complete."

# =============================================================================
# View waveform
# =============================================================================
wave: $(WAVE_FILE)
	$(GTKWAVE) $(WAVE_FILE) &

# =============================================================================
# Clean
# =============================================================================
clean:
	rm -rf sim_output/
	rm -rf work/
	rm -rf fifo_formal/
	rm -f  *.vcd *.log
	@echo "==> Clean complete."
