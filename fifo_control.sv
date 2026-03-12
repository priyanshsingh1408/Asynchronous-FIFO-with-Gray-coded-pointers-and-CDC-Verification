// =============================================================================
// Module  : fifo_wr_ctrl
// Purpose : Write-domain controller. Manages write pointer, full flag,
//           and synchronization of read pointer into write domain.
// Author  : Async FIFO CDC Project
// =============================================================================

`timescale 1ns/1ps

module fifo_wr_ctrl #(
    parameter ADDR_WIDTH = 4
)(
    input  logic                  wclk,
    input  logic                  wrst_n,
    input  logic                  wr_en,          // External write request
    input  logic [ADDR_WIDTH:0]   rd_gray_sync,   // Read pointer synced to write domain

    output logic                  wr_en_qual,     // Qualified write enable (not full)
    output logic [ADDR_WIDTH-1:0] wr_addr,        // Binary write address
    output logic [ADDR_WIDTH:0]   wr_gray,        // Gray-coded write pointer
    output logic                  full            // FIFO full flag
);

    // Gray counter for write pointer
    gray_counter #(.ADDR_WIDTH(ADDR_WIDTH)) wr_ctr (
        .clk      (wclk),
        .rst_n    (wrst_n),
        .enable   (wr_en_qual),
        .gray_ptr (wr_gray),
        .addr     (wr_addr)
    );

    // Qualified write — only when not full
    assign wr_en_qual = wr_en && !full;

    // -------------------------------------------------------------------------
    // Full detection:
    // FIFO is full when write pointer is about to lap the read pointer.
    // In Gray code, this happens when:
    //   - Top 2 MSBs of wr_gray are INVERTED compared to rd_gray_sync
    //   - Lower bits are EQUAL
    //
    // This works because Gray code for N and N+2^ADDR_WIDTH differ in top 2 bits.
    // -------------------------------------------------------------------------
    logic [ADDR_WIDTH:0] wr_gray_next;
    assign wr_gray_next = wr_gray; // compare current (enough for detection)

    assign full = (wr_gray[ADDR_WIDTH]   != rd_gray_sync[ADDR_WIDTH])   &&
                  (wr_gray[ADDR_WIDTH-1] != rd_gray_sync[ADDR_WIDTH-1]) &&
                  (wr_gray[ADDR_WIDTH-2:0] == rd_gray_sync[ADDR_WIDTH-2:0]);

    // -------------------------------------------------------------------------
    // Assertions
    // -------------------------------------------------------------------------
    `ifdef SIMULATION
        // Should never write when full
        property p_no_write_when_full;
            @(posedge wclk) disable iff (!wrst_n)
            full |-> !wr_en_qual;
        endproperty
        ap_no_wr_full: assert property (p_no_write_when_full)
            else $error("[WR_CTRL] ERROR: Write attempted when FIFO is FULL! time=%0t", $time);
    `endif

endmodule


// =============================================================================
// Module  : fifo_rd_ctrl
// Purpose : Read-domain controller. Manages read pointer, empty flag,
//           and synchronization of write pointer into read domain.
// Author  : Async FIFO CDC Project
// =============================================================================
module fifo_rd_ctrl #(
    parameter ADDR_WIDTH = 4
)(
    input  logic                  rclk,
    input  logic                  rrst_n,
    input  logic                  rd_en,          // External read request
    input  logic [ADDR_WIDTH:0]   wr_gray_sync,   // Write pointer synced to read domain

    output logic                  rd_en_qual,     // Qualified read enable (not empty)
    output logic [ADDR_WIDTH-1:0] rd_addr,        // Binary read address
    output logic [ADDR_WIDTH:0]   rd_gray,        // Gray-coded read pointer
    output logic                  empty           // FIFO empty flag
);

    // Gray counter for read pointer
    gray_counter #(.ADDR_WIDTH(ADDR_WIDTH)) rd_ctr (
        .clk      (rclk),
        .rst_n    (rrst_n),
        .enable   (rd_en_qual),
        .gray_ptr (rd_gray),
        .addr     (rd_addr)
    );

    // Qualified read — only when not empty
    assign rd_en_qual = rd_en && !empty;

    // -------------------------------------------------------------------------
    // Empty detection:
    // FIFO is empty when read pointer equals write pointer (Gray code comparison)
    // -------------------------------------------------------------------------
    assign empty = (rd_gray == wr_gray_sync);

    // -------------------------------------------------------------------------
    // Assertions
    // -------------------------------------------------------------------------
    `ifdef SIMULATION
        // Should never read when empty
        property p_no_read_when_empty;
            @(posedge rclk) disable iff (!rrst_n)
            empty |-> !rd_en_qual;
        endproperty
        ap_no_rd_empty: assert property (p_no_read_when_empty)
            else $error("[RD_CTRL] ERROR: Read attempted when FIFO is EMPTY! time=%0t", $time);
    `endif

endmodule
