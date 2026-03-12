// =============================================================================
// Module  : gray_counter
// Purpose : Generates a Gray-coded pointer. Gray code changes only 1 bit
//           per count, ensuring CDC safety when pointer crosses clock domains.
// Author  : Async FIFO CDC Project
// =============================================================================

`timescale 1ns/1ps

module gray_counter #(
    parameter ADDR_WIDTH = 4   // Address width (FIFO depth = 2^ADDR_WIDTH)
)(
    input  logic                   clk,      // Clock for this domain
    input  logic                   rst_n,    // Active-low async reset
    input  logic                   enable,   // Increment enable (write/read enable)
    output logic [ADDR_WIDTH:0]    gray_ptr, // Gray-coded pointer (ADDR_WIDTH+1 bits)
    output logic [ADDR_WIDTH-1:0]  addr      // Binary address for memory access
);

    // Binary counter — one extra bit for full/empty detection
    logic [ADDR_WIDTH:0] bin_ptr;

    // -------------------------------------------------------------------------
    // Binary counter: increment when enabled
    // -------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            bin_ptr <= '0;
        else if (enable)
            bin_ptr <= bin_ptr + 1'b1;
    end

    // -------------------------------------------------------------------------
    // Binary to Gray conversion: gray = binary XOR (binary >> 1)
    // This ensures only one bit changes per count step.
    // -------------------------------------------------------------------------
    assign gray_ptr = bin_ptr ^ (bin_ptr >> 1);

    // Memory address uses lower ADDR_WIDTH bits of binary pointer
    assign addr = bin_ptr[ADDR_WIDTH-1:0];

    // -------------------------------------------------------------------------
    // Assertions
    // -------------------------------------------------------------------------
    `ifdef SIMULATION
        // Gray code must only change by 1 bit at a time
        property p_gray_one_bit_change;
            logic [ADDR_WIDTH:0] prev_gray;
            @(posedge clk) disable iff (!rst_n)
            (1'b1, prev_gray = gray_ptr) ##1
            ($countones(gray_ptr ^ prev_gray) <= 1);
        endproperty
        ap_gray_one_bit: assert property (p_gray_one_bit_change)
            else $error("[GRAY_COUNTER] ERROR: Gray code changed by more than 1 bit! gray=%b", gray_ptr);

        // Gray pointer should only increment when enabled
        property p_gray_stable_when_disabled;
            @(posedge clk) disable iff (!rst_n)
            !enable |=> (gray_ptr == $past(gray_ptr));
        endproperty
        ap_stable: assert property (p_gray_stable_when_disabled)
            else $error("[GRAY_COUNTER] ERROR: Gray pointer changed without enable!");
    `endif

endmodule
