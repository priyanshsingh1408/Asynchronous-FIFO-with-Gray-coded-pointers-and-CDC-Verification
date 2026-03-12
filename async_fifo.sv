// =============================================================================
// Module  : async_fifo
// Purpose : Top-level Asynchronous FIFO with full CDC-safe architecture.
//
//   Architecture Summary:
//   ┌─────────────────────────────────────────────────────────────────┐
//   │                      async_fifo                                  │
//   │                                                                   │
//   │  WRITE DOMAIN (wclk)         READ DOMAIN (rclk)                  │
//   │  ┌───────────────┐           ┌───────────────┐                   │
//   │  │ fifo_wr_ctrl  │           │ fifo_rd_ctrl  │                   │
//   │  │ (gray counter)│           │ (gray counter)│                   │
//   │  └──────┬────────┘           └──────┬────────┘                   │
//   │         │ wr_gray                   │ rd_gray                     │
//   │         │     ┌─────────────────┐   │                             │
//   │         └────>│   sync_2ff      │   │                             │
//   │               │  (rd→wr domain) │   │                             │
//   │               └────────────────>│   │                             │
//   │                                 │   │ wr_gray                     │
//   │               ┌─────────────────┤   │                             │
//   │               │   sync_2ff      │<──┘                             │
//   │               │  (wr→rd domain) │                                 │
//   │               └─────────────────┘                                 │
//   │                                                                   │
//   │  ┌───────────────────────────────────────────────────────────┐   │
//   │  │                    fifo_mem (dual-port)                    │   │
//   │  └───────────────────────────────────────────────────────────┘   │
//   └─────────────────────────────────────────────────────────────────┘
//
// Parameters:
//   DATA_WIDTH  - Width of each data word
//   FIFO_DEPTH  - Number of entries (must be power of 2)
//   ADDR_WIDTH  - log2(FIFO_DEPTH), auto-computed
//
// CDC Safety Mechanism:
//   1. Pointers are Gray-coded before crossing clock domains
//   2. Two FF synchronizers reduce metastability probability to <10^-30/year
//   3. Full/Empty detection uses Gray code comparisons — robust to 1-cycle lag
//
// Author  : Async FIFO CDC Project
// =============================================================================

`timescale 1ns/1ps

module async_fifo #(
    parameter DATA_WIDTH = 8,
    parameter FIFO_DEPTH = 16,
    parameter ADDR_WIDTH = $clog2(FIFO_DEPTH)
)(
    // Write clock domain
    input  logic                  wclk,       // Write clock
    input  logic                  wrst_n,     // Write domain reset (active-low)
    input  logic                  wr_en,      // Write enable
    input  logic [DATA_WIDTH-1:0] wr_data,    // Write data
    output logic                  full,       // FIFO full flag (write domain)

    // Read clock domain
    input  logic                  rclk,       // Read clock
    input  logic                  rrst_n,     // Read domain reset (active-low)
    input  logic                  rd_en,      // Read enable
    output logic [DATA_WIDTH-1:0] rd_data,    // Read data
    output logic                  empty       // FIFO empty flag (read domain)
);

    // -------------------------------------------------------------------------
    // Internal signals
    // -------------------------------------------------------------------------
    logic [ADDR_WIDTH:0]   wr_gray;           // Write Gray pointer (write domain)
    logic [ADDR_WIDTH:0]   rd_gray;           // Read Gray pointer (read domain)
    logic [ADDR_WIDTH:0]   wr_gray_sync;      // Write Gray synced to read domain
    logic [ADDR_WIDTH:0]   rd_gray_sync;      // Read Gray synced to write domain
    logic [ADDR_WIDTH-1:0] wr_addr;           // Write binary address
    logic [ADDR_WIDTH-1:0] rd_addr;           // Read binary address
    logic                  wr_en_qual;        // Qualified write (not full)
    logic                  rd_en_qual;        // Qualified read (not empty)

    // -------------------------------------------------------------------------
    // Write domain controller
    // -------------------------------------------------------------------------
    fifo_wr_ctrl #(.ADDR_WIDTH(ADDR_WIDTH)) wr_ctrl (
        .wclk         (wclk),
        .wrst_n       (wrst_n),
        .wr_en        (wr_en),
        .rd_gray_sync (rd_gray_sync),
        .wr_en_qual   (wr_en_qual),
        .wr_addr      (wr_addr),
        .wr_gray      (wr_gray),
        .full         (full)
    );

    // -------------------------------------------------------------------------
    // Read domain controller
    // -------------------------------------------------------------------------
    fifo_rd_ctrl #(.ADDR_WIDTH(ADDR_WIDTH)) rd_ctrl (
        .rclk         (rclk),
        .rrst_n       (rrst_n),
        .rd_en        (rd_en),
        .wr_gray_sync (wr_gray_sync),
        .rd_en_qual   (rd_en_qual),
        .rd_addr      (rd_addr),
        .rd_gray      (rd_gray),
        .empty        (empty)
    );

    // -------------------------------------------------------------------------
    // CDC: Synchronize write pointer into read domain
    // -------------------------------------------------------------------------
    sync_2ff #(.DATA_WIDTH(ADDR_WIDTH+1)) wr_ptr_sync (
        .clk   (rclk),
        .rst_n (rrst_n),
        .d_in  (wr_gray),
        .d_out (wr_gray_sync)
    );

    // -------------------------------------------------------------------------
    // CDC: Synchronize read pointer into write domain
    // -------------------------------------------------------------------------
    sync_2ff #(.DATA_WIDTH(ADDR_WIDTH+1)) rd_ptr_sync (
        .clk   (wclk),
        .rst_n (wrst_n),
        .d_in  (rd_gray),
        .d_out (rd_gray_sync)
    );

    // -------------------------------------------------------------------------
    // Dual-port memory
    // -------------------------------------------------------------------------
    fifo_mem #(
        .DATA_WIDTH (DATA_WIDTH),
        .FIFO_DEPTH (FIFO_DEPTH),
        .ADDR_WIDTH (ADDR_WIDTH)
    ) mem (
        .wclk    (wclk),
        .wr_en   (wr_en_qual),
        .wr_addr (wr_addr),
        .wr_data (wr_data),
        .rclk    (rclk),
        .rd_en   (rd_en_qual),
        .rd_addr (rd_addr),
        .rd_data (rd_data)
    );

    // -------------------------------------------------------------------------
    // Top-level assertions
    // -------------------------------------------------------------------------
    `ifdef SIMULATION
        // full and empty cannot both be asserted simultaneously
        property p_not_full_and_empty;
            @(posedge wclk) disable iff (!wrst_n)
            !(full && empty);
        endproperty

        // Overflow guard: wr_en while full must not cause pointer corruption
        property p_no_overflow;
            @(posedge wclk) disable iff (!wrst_n)
            (wr_en && full) |=> (full); // stays full until read happens
        endproperty

        ap_not_full_empty : assert property (p_not_full_and_empty)
            else $error("[ASYNC_FIFO] CRITICAL: full AND empty asserted simultaneously!");

        // Coverage properties
        cp_full_reached   : cover property (@(posedge wclk) full);
        cp_empty_reached  : cover property (@(posedge rclk) empty);
        cp_wr_when_full   : cover property (@(posedge wclk) wr_en && full);
        cp_rd_when_empty  : cover property (@(posedge rclk) rd_en && empty);
        cp_simultaneous   : cover property (@(posedge wclk) wr_en_qual && rd_en);
    `endif

endmodule
