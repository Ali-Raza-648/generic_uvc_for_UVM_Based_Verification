// ============================================================================
// CABAC Binary Encoder RTL Module
// Based on HEVC TEncBinCABAC C++ implementation
// ============================================================================

module cabac_bin_encoder #(
    parameter DATA_WIDTH = 32,
    parameter STATE_WIDTH = 7,  // 128 states (0-127)
    parameter CTX_IDX_WIDTH = 8
)(
    input  logic                        clk,
    input  logic                        rst_n,
    
    // Control Signals
    input  logic                        start_i,          // Initialize encoder
    input  logic                        encode_valid_i,   // Start encoding
    input  logic [1:0]                  encode_mode_i,    // 0: Regular, 1: Bypass, 2: BypassMulti, 3: Terminate
    
    // Input Data
    input  logic                        bin_value_i,      // Single bin for Regular/Bypass/Terminate
    input  logic [DATA_WIDTH-1:0]      bin_values_i,     // Multiple bins for BypassMulti
    input  logic [5:0]                  num_bins_i,       // Number of bins (1-32) for BypassMulti
    
    // Context Model Inputs (for Regular mode)
    input  logic [STATE_WIDTH-1:0]     ctx_state_i,      // Context state (0-127)
    input  logic                        ctx_mps_i,        // Most Probable Symbol
    input  logic [CTX_IDX_WIDTH-1:0]   ctx_idx_i,        // Context index
    
    // Control Inputs
    input  logic                        flush_i,          // Flush encoder
    input  logic                        reset_bac_i,      // Reset BAC registers
    input  logic                        align_i,          // Byte alignment
    
    // Output Interface
    output logic                        ready_o,          // Ready for next input
    output logic                        bitstream_valid_o,// Output bits valid
    output logic [7:0]                  bitstream_data_o, // Output byte
    output logic                        bitstream_last_o, // Last byte indicator
    
    // Debug/Verification Outputs
    output logic [DATA_WIDTH-1:0]      range_o,          // Current range
    output logic [DATA_WIDTH-1:0]      low_o,            // Current low
    output logic [STATE_WIDTH-1:0]     ctx_state_o,      // Updated context state
    output logic                        ctx_mps_o,        // Updated MPS
    output logic [4:0]                  bits_left_o       // Bits left in buffer
);

    // ========================================================================
    // Encoding Modes
    // ========================================================================
    typedef enum logic [1:0] {
        MODE_REGULAR       = 2'b00,  // Context-adaptive
        MODE_BYPASS        = 2'b01,  // Equiprobable single bin
        MODE_BYPASS_MULTI  = 2'b10,  // Equiprobable multiple bins
        MODE_TERMINATE     = 2'b11   // Terminating bin
    } encode_mode_e;
    
    // ========================================================================
    // State Machine
    // ========================================================================
    typedef enum logic [2:0] {
        ST_IDLE,
        ST_ENCODE,
        ST_RENORMALIZE,
        ST_WRITE_OUT,
        ST_FLUSH,
        ST_FINISH
    } state_e;
    
    state_e current_state, next_state;
    
    // ========================================================================
    // Internal Registers
    // ========================================================================
    logic [DATA_WIDTH-1:0]  range_reg;
    logic [DATA_WIDTH-1:0]  low_reg;
    logic [4:0]              bits_left_reg;      // 23 bits max
    logic [7:0]              buffered_byte_reg;
    logic [7:0]              num_buffered_bytes_reg;
    
    // Context model registers
    logic [STATE_WIDTH-1:0] ctx_state_reg;
    logic                    ctx_mps_reg;
    
    // Working registers
    logic [DATA_WIDTH-1:0]  range_lps;
    logic [DATA_WIDTH-1:0]  range_mps;
    logic                    is_lps;
    logic [4:0]              renorm_count;
    logic [5:0]              bins_remaining;
    logic [DATA_WIDTH-1:0]  bins_to_encode;
    
    // Output FIFO signals
    logic        fifo_wr_en;
    logic [7:0]  fifo_wr_data;
    logic        fifo_full;
    logic        fifo_empty;
    
    // ========================================================================
    // LPS Table ROM (Lookup table for LPS range calculation)
    // ========================================================================
    logic [7:0] lps_table [0:63][0:3];
    
    initial begin
        lps_table[0]  = '{128, 176, 208, 240};
        lps_table[1]  = '{128, 167, 197, 227};
        lps_table[2]  = '{128, 158, 187, 216};
        lps_table[3]  = '{123, 150, 178, 205};
        lps_table[4]  = '{116, 142, 169, 195};
        lps_table[5]  = '{111, 135, 160, 185};
        lps_table[6]  = '{105, 128, 152, 175};
        lps_table[7]  = '{100, 122, 144, 166};
        lps_table[8]  = '{95, 116, 137, 158};
        lps_table[9]  = '{90, 110, 130, 150};
        lps_table[10] = '{85, 104, 123, 142};
        lps_table[11] = '{81, 99, 117, 135};
        lps_table[12] = '{77, 94, 111, 128};
        lps_table[13] = '{73, 89, 105, 122};
        lps_table[14] = '{69, 85, 100, 116};
        lps_table[15] = '{66, 80, 95, 110};
        lps_table[16] = '{62, 76, 90, 104};
        lps_table[17] = '{59, 72, 86, 99};
        lps_table[18] = '{56, 69, 81, 94};
        lps_table[19] = '{53, 65, 77, 89};
        lps_table[20] = '{51, 62, 73, 85};
        lps_table[21] = '{48, 59, 69, 80};
        lps_table[22] = '{46, 56, 66, 76};
        lps_table[23] = '{43, 53, 63, 72};
        lps_table[24] = '{41, 50, 59, 69};
        lps_table[25] = '{39, 48, 56, 65};
        lps_table[26] = '{37, 45, 54, 62};
        lps_table[27] = '{35, 43, 51, 59};
        lps_table[28] = '{33, 41, 48, 56};
        lps_table[29] = '{32, 39, 46, 53};
        lps_table[30] = '{30, 37, 43, 50};
        lps_table[31] = '{29, 35, 41, 48};
        lps_table[32] = '{27, 33, 39, 45};
        lps_table[33] = '{26, 31, 37, 43};
        lps_table[34] = '{24, 30, 35, 41};
        lps_table[35] = '{23, 28, 33, 39};
        lps_table[36] = '{22, 27, 32, 37};
        lps_table[37] = '{21, 26, 30, 35};
        lps_table[38] = '{20, 24, 29, 33};
        lps_table[39] = '{19, 23, 27, 31};
        lps_table[40] = '{18, 22, 26, 30};
        lps_table[41] = '{17, 21, 25, 28};
        lps_table[42] = '{16, 20, 23, 27};
        lps_table[43] = '{15, 19, 22, 25};
        lps_table[44] = '{14, 18, 21, 24};
        lps_table[45] = '{14, 17, 20, 23};
        lps_table[46] = '{13, 16, 19, 22};
        lps_table[47] = '{12, 15, 18, 21};
        lps_table[48] = '{12, 14, 17, 20};
        lps_table[49] = '{11, 14, 16, 19};
        lps_table[50] = '{11, 13, 15, 18};
        lps_table[51] = '{10, 12, 15, 17};
        lps_table[52] = '{10, 12, 14, 16};
        lps_table[53] = '{9, 11, 13, 15};
        lps_table[54] = '{9, 11, 12, 14};
        lps_table[55] = '{8, 10, 12, 14};
        lps_table[56] = '{8, 9, 11, 13};
        lps_table[57] = '{7, 9, 11, 12};
        lps_table[58] = '{7, 9, 10, 12};
        lps_table[59] = '{7, 8, 10, 11};
        lps_table[60] = '{6, 8, 9, 11};
        lps_table[61] = '{6, 7, 9, 10};
        lps_table[62] = '{6, 7, 8, 9};
        lps_table[63] = '{2, 2, 2, 2};
    end
    
    // ========================================================================
    // Renormalization Table ROM
    // ========================================================================
    
    logic [3:0] renorm_table [0:31];
    
    initial begin
        renorm_table = '{
            6, 5, 4, 4,
            3, 3, 3, 3,
            2, 2, 2, 2,
            2, 2, 2, 2,
            1, 1, 1, 1,
            1, 1, 1, 1,
            1, 1, 1, 1,
            1, 1, 1, 1
        };
    end
    
    // ========================================================================
    // Context State Transition Tables
    // ========================================================================
    logic [STATE_WIDTH-1:0] next_state_mps [0:127];
    logic [STATE_WIDTH-1:0] next_state_lps [0:127];
    
    initial begin
        // MPS transitions (from ContextModel.cpp)
        next_state_mps = '{
            2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17,
            18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33,
            34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49,
            50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65,
            66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81,
            82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97,
            98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113,
            114, 115, 116, 117, 118, 119, 120, 121, 122, 123, 124, 125, 124, 125, 126, 127
        };
        
        // LPS transitions (from ContextModel.cpp)
        next_state_lps = '{
            1, 0, 0, 1, 2, 3, 4, 5, 4, 5, 8, 9, 8, 9, 10, 11,
            12, 13, 14, 15, 16, 17, 18, 19, 18, 19, 22, 23, 22, 23, 24, 25,
            26, 27, 26, 27, 30, 31, 30, 31, 32, 33, 32, 33, 36, 37, 36, 37,
            38, 39, 38, 39, 42, 43, 42, 43, 44, 45, 44, 45, 46, 47, 48, 49,
            48, 49, 50, 51, 52, 53, 52, 53, 54, 55, 54, 55, 56, 57, 58, 59,
            58, 59, 60, 61, 60, 61, 60, 61, 62, 63, 64, 65, 64, 65, 66, 67,
            66, 67, 66, 67, 68, 69, 68, 69, 70, 71, 70, 71, 70, 71, 72, 73,
            72, 73, 72, 73, 74, 75, 74, 75, 74, 75, 76, 77, 76, 77, 126, 127
        };
    end
    
    // ========================================================================
    // State Machine - Sequential Logic
    // ========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            current_state <= ST_IDLE;
        end else begin
            current_state <= next_state;
        end
    end
    
    // ========================================================================
    // State Machine - Combinational Logic
    // ========================================================================
    always_comb begin
        next_state = current_state;
        
        case (current_state)
            ST_IDLE: begin
                if (start_i || reset_bac_i) begin
                    next_state = ST_IDLE;  // Reinitialize
                end else if (flush_i) begin
                    next_state = ST_FLUSH;
                end else if (encode_valid_i) begin
                    next_state = ST_ENCODE;
                end
            end
            
            ST_ENCODE: begin
                // After encoding, check if renormalization needed
                if (encode_mode_i == MODE_BYPASS_MULTI && bins_remaining > 0) begin
                    next_state = ST_ENCODE;  // Continue encoding multiple bins
                end else if (bits_left_reg < 12) begin
                    next_state = ST_WRITE_OUT;
                end else begin
                    next_state = ST_IDLE;
                end
            end
            
            ST_WRITE_OUT: begin
                next_state = ST_IDLE;
            end
            
            ST_FLUSH: begin
                next_state = ST_FINISH;
            end
            
            ST_FINISH: begin
                next_state = ST_IDLE;
            end
            
            default: next_state = ST_IDLE;
        endcase
    end
    
    // ========================================================================
    // Initialization Logic (start() function)
    // ========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            range_reg             <= 32'd510;
            low_reg               <= 32'd0;
            bits_left_reg         <= 5'd23;
            num_buffered_bytes_reg <= 8'd0;
            buffered_byte_reg     <= 8'hFF;
            ctx_state_reg         <= '0;
            ctx_mps_reg           <= '0;
        end else if (start_i || reset_bac_i) begin
            range_reg             <= 32'd510;
            low_reg               <= 32'd0;
            bits_left_reg         <= 5'd23;
            num_buffered_bytes_reg <= 8'd0;
            buffered_byte_reg     <= 8'hFF;
        end
    end
    
    // ========================================================================
    // Encoding Logic
    // ========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            range_reg <= 32'd510;
            low_reg   <= 32'd0;
            bits_left_reg <= 5'd23;
            bins_remaining <= '0;
            bins_to_encode <= '0;
        end else begin
            case (current_state)
                ST_IDLE: begin
                    if (encode_valid_i) begin
                        // Load input data
                        ctx_state_reg <= ctx_state_i;
                        ctx_mps_reg   <= ctx_mps_i;
                        
                        if (encode_mode_i == MODE_BYPASS_MULTI) begin
                            bins_remaining <= num_bins_i;
                            bins_to_encode <= bin_values_i;
                        end
                    end
                end
                
                ST_ENCODE: begin
                    case (encode_mode_i)
                        // ================================================
                        // MODE_REGULAR: Context-Adaptive Encoding
                        // ================================================
                        MODE_REGULAR: begin
                            // Get LPS range from table
                            logic [1:0] range_idx;
                            logic [7:0] lps_val;
                            logic [3:0] num_bits;
                            
                            range_idx = (range_reg >> 6) & 2'b11;
                            lps_val = lps_table[ctx_state_reg][range_idx];
                            
                            // Calculate ranges
                            range_lps = {24'd0, lps_val};
                            range_mps = range_reg - range_lps;
                            
                            // Check if LPS or MPS
                            is_lps = (bin_value_i != ctx_mps_reg);
                            
                            if (is_lps) begin
                                // Encode LPS
                                num_bits = renorm_table[lps_val >> 3];
                                low_reg <= (low_reg + range_reg) << num_bits;
                                range_reg <= range_lps << num_bits;
                                bits_left_reg <= bits_left_reg - num_bits;
                                
                                // Update context state (LPS)
                                ctx_state_reg <= next_state_lps[ctx_state_reg];
                                // Check for MPS swap
                                if (ctx_state_reg == 0) begin
                                    ctx_mps_reg <= ~ctx_mps_reg;
                                end
                            end else begin
                                // Encode MPS
                                range_reg <= range_mps;
                                // low unchanged
                                
                                // Update context state (MPS)
                                ctx_state_reg <= next_state_mps[ctx_state_reg];
                                
                                // Check if renormalization needed
                                if (range_mps < 256) begin
                                    low_reg <= low_reg << 1;
                                    range_reg <= range_mps << 1;
                                    bits_left_reg <= bits_left_reg - 1;
                                end
                            end
                        end
                        
                        // ================================================
                        // MODE_BYPASS: Equiprobable Single Bin
                        // ================================================
                        MODE_BYPASS: begin
                            if (range_reg == 256) begin
                                // Aligned bypass encoding
                                low_reg <= (low_reg << 1) + (bin_value_i ? 32'd256 : 32'd0);
                                bits_left_reg <= bits_left_reg - 1;
                            end else begin
                                // Regular bypass encoding
                                low_reg <= (low_reg << 1) + (bin_value_i ? range_reg : 32'd0);
                                bits_left_reg <= bits_left_reg - 1;
                            end
                        end
                        
                        // ================================================
                        // MODE_BYPASS_MULTI: Multiple Equiprobable Bins
                        // ================================================
                        MODE_BYPASS_MULTI: begin
                            if (bins_remaining > 0) begin
                                logic [7:0] bins_this_cycle;
                                logic [7:0] bins_count;
                                
                                // Process up to 8 bins per cycle
                                bins_count = (bins_remaining > 8) ? 8 : bins_remaining[7:0];
                                
                                if (range_reg == 256) begin
                                    // Aligned encoding (optimized)
                                    bins_this_cycle = bins_to_encode[DATA_WIDTH-1 -: 8];
                                    low_reg <= (low_reg << bins_count) + ({24'd0, bins_this_cycle} << 8);
                                    bits_left_reg <= bits_left_reg - bins_count[4:0];
                                end else begin
                                    // Regular multi-bin encoding
                                    bins_this_cycle = bins_to_encode[DATA_WIDTH-1 -: 8];
                                    low_reg <= (low_reg << bins_count) + (range_reg * {24'd0, bins_this_cycle});
                                    bits_left_reg <= bits_left_reg - bins_count[4:0];
                                end
                                
                                bins_remaining <= bins_remaining - bins_count[5:0];
                                bins_to_encode <= bins_to_encode << bins_count;
                            end
                        end
                        
                        // ================================================
                        // MODE_TERMINATE: Terminating Bin
                        // ================================================
                        MODE_TERMINATE: begin
                            range_reg <= range_reg - 2;
                            
                            if (bin_value_i) begin
                                // Terminate = 1
                                low_reg <= (low_reg + (range_reg - 2)) << 7;
                                range_reg <= 32'd256;  // 2 << 7
                                bits_left_reg <= bits_left_reg - 7;
                            end else begin
                                // Terminate = 0
                                if ((range_reg - 2) >= 256) begin
                                    // No renormalization needed
                                end else begin
                                    low_reg <= low_reg << 1;
                                    range_reg <= (range_reg - 2) << 1;
                                    bits_left_reg <= bits_left_reg - 1;
                                end
                            end
                        end
                    endcase
                end
                
                ST_WRITE_OUT: begin
                    // Write out byte (testAndWriteOut/writeOut logic)
                    logic [7:0] lead_byte;
                    logic carry_bit;
                    
                    lead_byte = low_reg[31 -: (32 - bits_left_reg)];
                    bits_left_reg <= bits_left_reg + 8;
                    low_reg <= low_reg & (32'hFFFFFFFF >> bits_left_reg);
                    
                    if (lead_byte == 8'hFF) begin
                        num_buffered_bytes_reg <= num_buffered_bytes_reg + 1;
                    end else begin
                        if (num_buffered_bytes_reg > 0) begin
                            carry_bit = lead_byte[8];
                            fifo_wr_data = buffered_byte_reg + carry_bit;
                            fifo_wr_en = 1'b1;
                            buffered_byte_reg <= lead_byte[7:0];
                            
                            // Write carry-propagated bytes
                            while (num_buffered_bytes_reg > 1) begin
                                fifo_wr_data = 8'hFF + carry_bit;
                                fifo_wr_en = 1'b1;
                                num_buffered_bytes_reg <= num_buffered_bytes_reg - 1;
                            end
                        end else begin
                            num_buffered_bytes_reg <= 1;
                            buffered_byte_reg <= lead_byte;
                        end
                    end
                end
            endcase
        end
    end
    
    // ========================================================================
    // Output FIFO (for bitstream bytes)
    // ========================================================================
    fifo_sync #(
        .DATA_WIDTH(8),
        .DEPTH(256)
    ) output_fifo (
        .clk(clk),
        .rst_n(rst_n),
        .wr_en(fifo_wr_en),
        .wr_data(fifo_wr_data),
        .rd_en(bitstream_valid_o),
        .rd_data(bitstream_data_o),
        .full(fifo_full),
        .empty(fifo_empty)
    );
    
    // ========================================================================
    // Output Assignments
    // ========================================================================
    assign ready_o = (current_state == ST_IDLE) && !fifo_full;
    assign bitstream_valid_o = !fifo_empty;
    assign bitstream_last_o = (current_state == ST_FINISH);
    
    assign range_o = range_reg;
    assign low_o = low_reg;
    assign ctx_state_o = ctx_state_reg;
    assign ctx_mps_o = ctx_mps_reg;
    assign bits_left_o = bits_left_reg;
    
endmodule


// ============================================================================
// Simple Synchronous FIFO for Output Bitstream
// ============================================================================
module fifo_sync #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH = 256
)(
    input  logic                    clk,
    input  logic                    rst_n,
    input  logic                    wr_en,
    input  logic [DATA_WIDTH-1:0]  wr_data,
    input  logic                    rd_en,
    output logic [DATA_WIDTH-1:0]  rd_data,
    output logic                    full,
    output logic                    empty
);
    logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    logic [$clog2(DEPTH):0] wr_ptr, rd_ptr;
    logic [$clog2(DEPTH):0] count;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            count <= '0;
        end else begin
            if (wr_en && !full) begin
                mem[wr_ptr[$clog2(DEPTH)-1:0]] <= wr_data;
                wr_ptr <= wr_ptr + 1;
                count <= count + 1;
            end
            
            if (rd_en && !empty) begin
                rd_data <= mem[rd_ptr[$clog2(DEPTH)-1:0]];
                rd_ptr <= rd_ptr + 1;
                count <= count - 1;
            end
        end
    end
    
    assign full = (count == DEPTH);
    assign empty = (count == 0);
    
endmodule