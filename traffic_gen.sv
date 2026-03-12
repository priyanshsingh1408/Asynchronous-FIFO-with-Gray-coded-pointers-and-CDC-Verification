// =============================================================================
// Module  : traffic_gen
// Purpose : Randomized traffic generator for async FIFO verification.
//           Generates write bursts, read bursts, idle periods, and
//           stress scenarios including overflow/underflow attempts.
// Author  : Async FIFO CDC Project
// =============================================================================

`timescale 1ns/1ps

class FifoTransaction;
    rand logic [7:0] data;
    rand int         delay;    // Cycles between operations
    rand bit         is_write; // 1 = write, 0 = read

    constraint c_delay { delay inside {[0:5]}; }
    constraint c_data  { data inside {[8'h01:8'hFF]}; } // Avoid 0 for easy debug

    function string to_string();
        return $sformatf("op=%s data=0x%02h delay=%0d",
                         is_write ? "WRITE" : "READ", data, delay);
    endfunction
endclass


module traffic_gen #(
    parameter DATA_WIDTH = 8,
    parameter FIFO_DEPTH = 16
)(
    // Write domain
    input  logic                  wclk,
    input  logic                  wrst_n,
    input  logic                  full,
    output logic                  wr_en,
    output logic [DATA_WIDTH-1:0] wr_data,

    // Read domain
    input  logic                  rclk,
    input  logic                  rrst_n,
    input  logic                  empty,
    output logic                  rd_en,

    // Control
    input  logic                  start,
    input  logic [1:0]            test_mode,
    // 0 = Normal random
    // 1 = Burst write then burst read
    // 2 = Simultaneous read/write stress
    // 3 = Overflow/underflow stress

    output logic                  done
);

    // =========================================================================
    // Write process (write clock domain)
    // =========================================================================
    logic [31:0] wr_count;
    logic [31:0] wr_seed;
    logic        wr_active;

    // Write data queue — shared between write and scoreboard process
    // (using mailbox in testbench; here we track locally)
    logic [DATA_WIDTH-1:0] next_data;

    initial begin
        wr_en      = 1'b0;
        wr_data    = '0;
        wr_count   = 0;
        wr_seed    = 32'hDEAD_BEEF;
        done       = 1'b0;
        wr_active  = 1'b0;

        wait (wrst_n === 1'b1);
        @(posedge wclk);

        wait (start === 1'b1);
        wr_active = 1'b1;
        $display("[TRAFFIC_GEN] Started. Mode=%0d", test_mode);
    end

    // Pseudo-random data generator (LFSR-based)
    function automatic [DATA_WIDTH-1:0] lfsr_next(input [31:0] seed);
        logic [31:0] tmp;
        tmp = seed ^ (seed << 13);
        tmp = tmp  ^ (tmp  >> 17);
        tmp = tmp  ^ (tmp  << 5);
        return tmp[DATA_WIDTH-1:0];
    endfunction

    always_ff @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wr_en   <= 1'b0;
            wr_data <= '0;
            wr_seed <= 32'hDEAD_BEEF;
        end else begin
            wr_en <= 1'b0; // Default: no write

            if (wr_active && start) begin
                case (test_mode)
                    2'd0: begin // Normal: random write with random delay
                        if ($urandom_range(0,2) != 0) begin // ~66% write probability
                            if (!full) begin
                                wr_data <= lfsr_next(wr_seed);
                                wr_seed <= wr_seed ^ (wr_seed >> 7) ^ 32'hA5A5_A5A5;
                                wr_en   <= 1'b1;
                                wr_count <= wr_count + 1;
                            end
                        end
                    end

                    2'd1: begin // Burst write: fill FIFO completely
                        if (!full) begin
                            wr_data  <= wr_count[DATA_WIDTH-1:0] + 8'h10;
                            wr_en    <= 1'b1;
                            wr_count <= wr_count + 1;
                        end
                    end

                    2'd2: begin // Stress: always try to write
                        wr_data  <= wr_seed[DATA_WIDTH-1:0];
                        wr_seed  <= wr_seed ^ (wr_seed << 11);
                        wr_en    <= 1'b1; // Will be gated by full inside async_fifo
                        wr_count <= wr_count + 1;
                    end

                    2'd3: begin // Overflow attempt: write even when full
                        wr_data <= 8'hAA; // Marker data for overflow test
                        wr_en   <= 1'b1;  // FIFO must handle this safely
                    end

                    default: begin
                        wr_en <= 1'b0;
                    end
                endcase
            end
        end
    end

    // =========================================================================
    // Read process (read clock domain)
    // =========================================================================
    logic [31:0] rd_count;
    logic        rd_active;

    initial begin
        rd_en     = 1'b0;
        rd_count  = 0;
        rd_active = 1'b0;

        wait (rrst_n === 1'b1);
        @(posedge rclk);

        // Read starts slightly after write for burst mode
        if (test_mode == 2'd1) begin
            repeat(20) @(posedge rclk);
        end

        rd_active = 1'b1;
    end

    always_ff @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rd_en    <= 1'b0;
            rd_count <= 0;
        end else begin
            rd_en <= 1'b0;

            if (rd_active && start) begin
                case (test_mode)
                    2'd0: begin // Normal: random read
                        if ($urandom_range(0,2) != 0) begin // ~66% read probability
                            if (!empty) begin
                                rd_en    <= 1'b1;
                                rd_count <= rd_count + 1;
                            end
                        end
                    end

                    2'd1: begin // Burst read: drain FIFO completely
                        if (!empty) begin
                            rd_en    <= 1'b1;
                            rd_count <= rd_count + 1;
                        end
                    end

                    2'd2: begin // Stress: always try to read
                        rd_en    <= 1'b1; // Gated by empty inside async_fifo
                        rd_count <= rd_count + 1;
                    end

                    2'd3: begin // Underflow attempt
                        rd_en <= 1'b1; // FIFO must handle this safely
                    end

                    default: rd_en <= 1'b0;
                endcase
            end
        end
    end

    // Done signal: assert after sufficient transactions
    always_ff @(posedge wclk) begin
        if (wr_count >= 200 && rd_count >= 200)
            done <= 1'b1;
    end

endmodule
