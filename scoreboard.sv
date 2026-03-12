// =============================================================================
// Module  : scoreboard
// Purpose : Reference model for async FIFO verification.
//           Tracks expected data order and verifies read data matches
//           what was written, in FIFO order. Reports pass/fail.
// Author  : Async FIFO CDC Project
// =============================================================================

`timescale 1ns/1ps

module scoreboard #(
    parameter DATA_WIDTH = 8,
    parameter FIFO_DEPTH = 16
)(
    // Write domain monitoring
    input logic                  wclk,
    input logic                  wrst_n,
    input logic                  wr_en,
    input logic                  full,
    input logic [DATA_WIDTH-1:0] wr_data,

    // Read domain monitoring
    input logic                  rclk,
    input logic                  rrst_n,
    input logic                  rd_en,
    input logic                  empty,
    input logic [DATA_WIDTH-1:0] rd_data
);

    // =========================================================================
    // Reference model: software FIFO queue
    // =========================================================================
    logic [DATA_WIDTH-1:0] ref_queue [$];   // Dynamic queue (SystemVerilog)
    int                    write_count;
    int                    read_count;
    int                    error_count;
    int                    pass_count;

    // Flags to detect when write/read actually happened (qualified)
    logic wr_happened;
    logic rd_happened;

    initial begin
        write_count = 0;
        read_count  = 0;
        error_count = 0;
        pass_count  = 0;
        $display("[SCOREBOARD] Initialized. Monitoring FIFO transactions...");
    end

    // =========================================================================
    // Write monitoring: capture data written into reference queue
    // =========================================================================
    always_ff @(posedge wclk) begin
        if (wrst_n) begin
            // Actual write: wr_en asserted AND not full
            if (wr_en && !full) begin
                ref_queue.push_back(wr_data);
                write_count++;
                $display("[SCOREBOARD] WRITE #%0d: data=0x%02h | Queue depth=%0d | time=%0t",
                          write_count, wr_data, ref_queue.size(), $time);
            end

            // Log overflow attempt
            if (wr_en && full) begin
                $display("[SCOREBOARD] OVERFLOW ATTEMPT at time=%0t (correctly blocked by full flag)", $time);
            end
        end
    end

    // =========================================================================
    // Read monitoring: compare read data against reference queue
    // One-cycle delay needed because memory output is registered
    // =========================================================================
    logic rd_en_d1;  // Delayed read enable (accounts for memory latency)

    always_ff @(posedge rclk) begin
        if (!rrst_n) begin
            rd_en_d1 <= 1'b0;
        end else begin
            rd_en_d1 <= rd_en && !empty;
        end
    end

    always_ff @(posedge rclk) begin
        if (rrst_n) begin
            // Log underflow attempt
            if (rd_en && empty) begin
                $display("[SCOREBOARD] UNDERFLOW ATTEMPT at time=%0t (correctly blocked by empty flag)", $time);
            end

            // Actual read — check against reference model
            if (rd_en_d1) begin
                if (ref_queue.size() == 0) begin
                    error_count++;
                    $error("[SCOREBOARD] ERROR #%0d: Read from empty reference queue! data=0x%02h time=%0t",
                            error_count, rd_data, $time);
                end else begin
                    automatic logic [DATA_WIDTH-1:0] expected = ref_queue.pop_front();
                    read_count++;

                    if (rd_data === expected) begin
                        pass_count++;
                        $display("[SCOREBOARD] PASS  #%0d: read=0x%02h expected=0x%02h | time=%0t",
                                  read_count, rd_data, expected, $time);
                    end else begin
                        error_count++;
                        $error("[SCOREBOARD] FAIL  #%0d: read=0x%02h EXPECTED=0x%02h | MISMATCH! time=%0t",
                                read_count, rd_data, expected, $time);
                    end
                end
            end
        end
    end

    // =========================================================================
    // Final report task — call at end of simulation
    // =========================================================================
    task report_results();
        $display("\n");
        $display("=================================================================");
        $display("  ASYNC FIFO CDC VERIFICATION REPORT");
        $display("=================================================================");
        $display("  Total Writes      : %0d", write_count);
        $display("  Total Reads       : %0d", read_count);
        $display("  Pass Count        : %0d", pass_count);
        $display("  Error Count       : %0d", error_count);
        $display("  Queue Remaining   : %0d (should be 0 if fully drained)", ref_queue.size());
        $display("-----------------------------------------------------------------");
        if (error_count == 0)
            $display("  RESULT: *** ALL CHECKS PASSED *** CDC FIFO VERIFIED!");
        else
            $display("  RESULT: *** %0d ERRORS DETECTED *** INVESTIGATE!", error_count);
        $display("=================================================================\n");
    endtask

    // =========================================================================
    // Assertions on the scoreboard signals
    // =========================================================================
    property p_data_integrity;
        @(posedge rclk) disable iff (!rrst_n)
        rd_en_d1 |-> (error_count == 0);
    endproperty

endmodule
