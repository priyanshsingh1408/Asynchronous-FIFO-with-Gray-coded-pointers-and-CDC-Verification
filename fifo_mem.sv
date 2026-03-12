// =============================================================================
// Module  : fifo_mem
// Purpose : Dual-port FIFO memory array.
//           Write port controlled by write clock domain.
//           Read port controlled by read clock domain.
//           True dual-clock memory for asynchronous FIFO operation.
// Author  : Async FIFO CDC Project
// =============================================================================

`timescale 1ns/1ps

module fifo_mem #(
    parameter DATA_WIDTH = 8,                    // Data bus width
    parameter FIFO_DEPTH = 16,                   // Number of entries
    parameter ADDR_WIDTH = $clog2(FIFO_DEPTH)    // Address bits
)(
    // Write port (write clock domain)
    input  logic                  wclk,          // Write clock
    input  logic                  wr_en,         // Write enable (qualified: not full)
    input  logic [ADDR_WIDTH-1:0] wr_addr,       // Write address (binary)
    input  logic [DATA_WIDTH-1:0] wr_data,       // Write data

    // Read port (read clock domain)
    input  logic                  rclk,          // Read clock
    input  logic                  rd_en,         // Read enable (qualified: not empty)
    input  logic [ADDR_WIDTH-1:0] rd_addr,       // Read address (binary)
    output logic [DATA_WIDTH-1:0] rd_data        // Read data
);

    // -------------------------------------------------------------------------
    // Memory Array: Simple 2D register array (infers BRAM or distributed RAM)
    // -------------------------------------------------------------------------
    logic [DATA_WIDTH-1:0] mem [0:FIFO_DEPTH-1];

    // -------------------------------------------------------------------------
    // Write Port: synchronous write on write clock
    // -------------------------------------------------------------------------
    always_ff @(posedge wclk) begin
        if (wr_en) begin
            mem[wr_addr] <= wr_data;
            `ifdef SIMULATION
                $display("[FIFO_MEM] WRITE: addr=%0d data=0x%0h time=%0t",
                          wr_addr, wr_data, $time);
            `endif
        end
    end

    // -------------------------------------------------------------------------
    // Read Port: synchronous read on read clock
    // Using registered output for better timing (1 cycle latency)
    // -------------------------------------------------------------------------
    always_ff @(posedge rclk) begin
        if (rd_en) begin
            rd_data <= mem[rd_addr];
            `ifdef SIMULATION
                $display("[FIFO_MEM] READ:  addr=%0d data=0x%0h time=%0t",
                          rd_addr, mem[rd_addr], $time);
            `endif
        end
    end

    // -------------------------------------------------------------------------
    // Simulation: Memory initialization to known state
    // -------------------------------------------------------------------------
    `ifdef SIMULATION
        initial begin
            for (int i = 0; i < FIFO_DEPTH; i++) begin
                mem[i] = '0;
            end
        end
    `endif

endmodule
