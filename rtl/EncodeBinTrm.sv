module encode_bin_trm_core(
    input  logic        clk,
    input  logic        rst_n,

    // Control
    input  logic        start,
    input  logic        bin_value,
    output logic        done,

    // Bin counter
    input  logic [31:0] binCountInc,
    output logic [31:0] binsCoded,

    // CABAC engine state (input)
    input  logic [31:0] in_low,
    input  logic [8:0]  in_range,
    input  logic [4:0]  in_bitsLeft,
    input  logic [7:0]  in_bufferedByte,
    input  logic [7:0]  in_numBufferedBytes,

    // CABAC engine state (output)
    output logic [31:0] out_low,
    output logic [8:0]  out_range,
    output logic [4:0]  out_bitsLeft,
    output logic [7:0]  out_bufferedByte,
    output logic [7:0]  out_numBufferedBytes,

    // writeout_top handshake
    output logic        write_start,
    input  logic        write_done,

    input  logic [31:0] write_low_out,
    input  logic [4:0]  write_bitsLeft_out,
    input  logic [7:0]  write_bufferedByte_out,
    input  logic [7:0]  write_numBufferedBytes_out
);

    // FSM states
    typedef enum logic [2:0] {
        S_IDLE,
        S_START,
        S_TRM_BIN,
        S_DO_WRITEOUT,
        S_WRITE_WAIT,
        S_DONE
    } state_e;

    state_e state, next_state;

    // local registers (CABAC internal state)
    logic [31:0] low_r;
    logic [8:0]  range_r;
    logic [4:0]  bitsLeft_r;
    logic [7:0]  bufferedByte_r;
    logic [7:0]  numBufferedBytes_r;

    // bin counter
    logic [31:0] binsCoded_r;

    logic [31:0] low_tmp;
    logic [8:0]  range_tmp;

    assign out_low            = low_r;
    assign out_range          = range_r;
    assign out_bitsLeft       = bitsLeft_r;
    assign out_bufferedByte   = bufferedByte_r;
    assign out_numBufferedBytes = numBufferedBytes_r;
    assign binsCoded          = binsCoded_r;

    // Sequential logic
    always_ff @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin
            state               <= S_IDLE;
            binsCoded_r         <= 0;
            low_r               <= 0;
            range_r             <= 0;
            bitsLeft_r          <= 0;
            bufferedByte_r      <= 8'hFF;
            numBufferedBytes_r  <= 0;
        end else begin
            state <= next_state;

            case(state)
                S_IDLE: begin
                    if(start) begin
                        // Capture inputs
                        low_r            <= in_low;
                        range_r          <= in_range;
                        bitsLeft_r       <= in_bitsLeft;
                        bufferedByte_r   <= in_bufferedByte;
                        numBufferedBytes_r <= in_numBufferedBytes;

                        // bin counter update
                        binsCoded_r      <= binsCoded_r + binCountInc;
                    end
                end

                S_TRM_BIN: begin
                    // Implement golden model behavior
                    low_tmp = low_r;
                    range_tmp = range_r - 2;

                    if (bin_value) begin
                        // M=1 termination bin
                        low_tmp  = low_tmp + range_tmp;
                        low_tmp  = low_tmp << 7;
                        range_tmp = (2 << 7);       // 256
                        bitsLeft_r = bitsLeft_r - 7;
                    end
                    else if (range_tmp >= 256) begin
                        // Early return — NO testAndWriteOut
                        range_r = range_tmp;
                        // skip writeout and go directly to DONE
                    end
                    else begin
                        // LPS termination case
                        low_tmp   = low_tmp << 1;
                        range_tmp = range_tmp << 1;
                        bitsLeft_r = bitsLeft_r - 1;
                    end

                    low_r   = low_tmp;
                    range_r = range_tmp;
                end

                S_WRITE_WAIT: begin
                    if(write_done) begin
                        // Update internals from writeout
                        low_r            <= write_low_out;
                        bitsLeft_r       <= write_bitsLeft_out;
                        bufferedByte_r   <= write_bufferedByte_out;
                        numBufferedBytes_r <= write_numBufferedBytes_out;
                    end
                end

                default: ;
            endcase
        end
    end

    // Combinational next-state logic
    always_comb begin
        next_state  = state;
        write_start = 1'b0;
        done        = 1'b0;

        case(state)
            S_IDLE: begin
                if(start) next_state = S_START;
            end

            S_START: begin
                next_state = S_TRM_BIN;
            end

            S_TRM_BIN: begin
                // If binValue=0 AND (range>=256) ---> SKIP writeout
                if(!bin_value && (range_r - 2) >= 256) begin
                    next_state = S_DONE;
                end else begin
                    write_start = 1'b1;
                    next_state = S_WRITE_WAIT;
                end
            end

            S_WRITE_WAIT: begin
                if(write_done) next_state = S_DONE;
            end

            S_DONE: begin
                done = 1'b1;
                next_state = S_IDLE;
            end
        endcase
    end

endmodule
