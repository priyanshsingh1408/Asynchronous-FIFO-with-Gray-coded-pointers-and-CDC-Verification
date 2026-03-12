// =============================================================================
// Module  : sync_2ff
// Purpose : Two flip-flop synchronizer for CDC (Clock Domain Crossing)
//           Reduces metastability probability to negligible levels.
// Author  : Async FIFO CDC Project
// =============================================================================

`timescale 1ns/1ps

module sync_2ff #(
    parameter DATA_WIDTH = 4   // Width of pointer being synchronized
)(
    input  logic                  clk,      // Destination clock domain
    input  logic                  rst_n,    // Active-low async reset
    input  logic [DATA_WIDTH-1:0] d_in,     // Input (source clock domain)
    output logic [DATA_WIDTH-1:0] d_out     // Output (destination domain)
);

    // Two stage synchronizer registers
    // Stage 1: First flip-flop — captures metastable signal
    // Stage 2: Second flip-flop — resolves metastability
    logic [DATA_WIDTH-1:0] sync_ff1, sync_ff2;

    // Pragma directives to prevent synthesis tool optimizations
    // that could break the synchronizer chain
    (* ASYNC_REG = "TRUE" *) logic [DATA_WIDTH-1:0] ff1_reg, ff2_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ff1_reg <= '0;
            ff2_reg <= '0;
        end else begin
            ff1_reg <= d_in;    // First stage: sample (may be metastable)
            ff2_reg <= ff1_reg; // Second stage: stable output
        end
    end

    assign d_out = ff2_reg;

    // -------------------------------------------------------------------------
    // Assertions: Verify reset behavior
    // -------------------------------------------------------------------------
    `ifdef FORMAL
        // After reset, both stages must be zero
        property p_reset_zero;
            @(posedge clk) (!rst_n) |-> (ff1_reg == '0 && ff2_reg == '0);
        endproperty
        ap_reset_zero: assert property (p_reset_zero);
    `endif

endmodule
