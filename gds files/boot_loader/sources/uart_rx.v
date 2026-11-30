`default_nettype none
`include "rv16_defs.vh"

module uart_rx (
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] div,
    input  wire        rx,
    output reg  [7:0]  data,
    output reg         valid,
    output reg         frame_err
);

    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    reg [1:0]  state;
    reg        rx_s1, rx_s2, rx_prev;
    reg [15:0] cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shreg;

    // Clamp div to at least 4 cycles per bit (matches T21 spec)
    wire [15:0] eff_div  = (div < 16'd4) ? 16'd4 : div;
    wire [15:0] half_div = {1'b0, eff_div[15:1]};

    always @(posedge clk) begin
        if (rst) begin
            rx_s1     <= 1'b1;
            rx_s2     <= 1'b1;
            rx_prev   <= 1'b1;
            state     <= S_IDLE;
            cnt       <= 16'd0;
            bit_idx   <= 3'd0;
            shreg     <= 8'd0;
            data      <= 8'd0;
            valid     <= 1'b0;
            frame_err <= 1'b0;
        end else begin
            // 2-FF synchroniser + 1-cycle delay for falling-edge detection
            rx_s1   <= rx;
            rx_s2   <= rx_s1;
            rx_prev <= rx_s2;

            // Default single-cycle pulses low
            valid     <= 1'b0;
            frame_err <= 1'b0;

            case (state)
                S_IDLE: begin
                    // Detect falling edge (1 -> 0) on synchronised RX
                    if (rx_prev && !rx_s2) begin
                        cnt   <= half_div - 16'd1;
                        state <= S_START;
                    end
                end

                S_START: begin
                    // Re-check start bit at div/2 to reject glitches
                    if (cnt == 16'd0) begin
                        if (!rx_s2) begin
                            cnt     <= eff_div - 16'd1;
                            bit_idx <= 3'd0;
                            state   <= S_DATA;
                        end else begin
                            state <= S_IDLE;
                        end
                    end else begin
                        cnt <= cnt - 16'd1;
                    end
                end

                S_DATA: begin
                    // Sample 8 data bits LSB-first at the middle of each bit
                    if (cnt == 16'd0) begin
                        shreg <= {rx_s2, shreg[7:1]};
                        cnt   <= eff_div - 16'd1;
                        if (bit_idx == 3'd7) begin
                            state <= S_STOP;
                        end else begin
                            bit_idx <= bit_idx + 3'd1;
                        end
                    end else begin
                        cnt <= cnt - 16'd1;
                    end
                end

                S_STOP: begin
                    // Sample stop bit; pulse valid if 1, frame_err if 0
                    if (cnt == 16'd0) begin
                        if (rx_s2) begin
                            data  <= shreg;
                            valid <= 1'b1;
                        end else begin
                            frame_err <= 1'b1;
                        end
                        state <= S_IDLE;
                    end else begin
                        cnt <= cnt - 16'd1;
                    end
                end

                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

endmodule
`default_nettype wire