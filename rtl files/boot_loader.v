`default_nettype none
`include "rv16_defs.vh"
 
module boot_loader #(parameter [25:0] TIMEOUT_CYCLES = 26'd33554432) (
    input  wire        clk, rst,
    input  wire        boot_sw,
    input  wire        rx,
    output wire        core_hold,
    output reg         imem_we,
    output reg  [11:0] imem_waddr,
    output reg  [31:0] imem_wdata,
    output wire        busy,
    output reg         done,
    output reg         error
);
    localparam S_IDLE=3'd0, S_SYNC2=3'd1, S_LEN0=3'd2, S_LEN1=3'd3, S_DATA=3'd4, S_CSUM=3'd5;
    wire [7:0] rx_data; wire rx_valid; wire rx_ferr;

    uart_rx u_rx (.clk(clk), .rst(rst), .div(`BAUD_DIV_RESET), .rx(rx),
                  .data(rx_data), .valid(rx_valid), .frame_err(rx_ferr));

    reg s1,s2;
    reg [2:0] state, ns;
    reg [15:0] N,count;
    reg [1:0] byte_count;
    reg [31:0] word;
    reg [7:0] csum;
    reg [25:0] gap_count;

    // TODO: 2-FF synchroniser for boot_sw -> core_hold
    assign core_hold = s2;
    assign busy = (state != S_IDLE) && (state != S_SYNC2);

    always @(posedge clk) begin
        if(rst) begin
            s1 <= 1'b0;
            s2 <= 1'b0;
        end
        else begin
            s1 <= boot_sw;
            s2 <= s1;
        end
    end

    // TODO: frame FSM, word assembly (little-endian), checksum, gap timeout
    always @(posedge clk) begin
        if(rst) state <= 3'b0;
        else state <= ns;
    end

    always @(posedge clk) begin
        if(rst || rx_valid || state == S_IDLE) gap_count <= 26'd0;
        else gap_count <= gap_count + 26'd1;
    end

    always @(posedge clk) begin
        if(rst) begin
            N <= 16'd0;
            count <= 16'd0;
            byte_count <= 2'd0;
            imem_we <= 1'b0;
            imem_waddr <= 12'd0;
            imem_wdata <= 32'd0;
            word <= 32'd0;
            csum <= 8'd0;
            done <= 1'b0;
            error <= 1'b0;
        end
        else if (!core_hold) imem_we <= 1'b0;
        else if ((gap_count >= TIMEOUT_CYCLES && state > S_SYNC2) || (rx_ferr && state != S_IDLE)) begin
            error <= 1'b1;
            imem_we <= 1'b0;
        end
        else begin
            case(state)
                S_IDLE: begin
                    N <= 16'd0;
                    count <= 16'd0;
                    byte_count <= 2'd0;
                    imem_we <= 1'b0;
                    imem_waddr <= 12'd0;
                    word <= 32'd0;
                    imem_wdata <= 32'd0;
                    csum <= 8'd0;
                end

                S_SYNC2: begin
                    imem_we <= 1'b0;
                    if(rx_valid && rx_data == 8'hAA) begin
                        done <= 1'b0;
                        error <= 1'b0;
                    end
                end

                S_LEN0: begin
                    imem_we <= 1'b0;
                    if(rx_valid) N[7:0] <= rx_data;
                end

                S_LEN1: begin
                    imem_we <= 1'b0;
                    if(rx_valid) begin
                        N[15:8] <= rx_data;
                        if({rx_data, N[7:0]} == 16'd0 || {rx_data, N[7:0]} > 16'd4096) error <= 1'b1;
                    end
                end

                S_DATA: begin
                    if(rx_valid) begin
                        case(byte_count)
                            2'b00: word[7:0] <= rx_data;
                            2'b01: word[15:8] <= rx_data;
                            2'b10: word[23:16] <= rx_data;
                            2'b11: word[31:24] <= rx_data;
                        endcase

                        csum <= csum + rx_data;
                        byte_count <= byte_count + 2'd1;
                    end

                    if(rx_valid && byte_count == 2'b11) begin
                            imem_we <= 1'b1;
                            imem_waddr <= count[11:0];
                            imem_wdata <= {rx_data, word[23:0]};
                            count <= count + 16'd1;
                        end
                    else begin
                        imem_we <= 1'b0;
                    end
                end

                S_CSUM: begin
                    imem_we <= 1'b0;
                    if(rx_valid) begin
                        if(csum == rx_data) done <= 1'b1;
                        else error <= 1'b1;
                    end
                end

                default: begin
                    N <= 16'd0;
                    count <= 16'd0;
                    byte_count <= 2'd0;
                    imem_we <= 1'b0;
                    imem_waddr <= 12'd0;
                    word <= 32'd0;
                    imem_wdata <= 32'd0;
                    csum <= 8'd0;
                    done <= 1'b0;
                    error <= 1'b0;
                end
            endcase
        end
    end

    always @(*) begin
        ns = S_IDLE;

        if(!core_hold || gap_count >= TIMEOUT_CYCLES || (rx_ferr && state != S_IDLE)) begin
            ns = S_IDLE;
        end
        else begin
            case(state)
                S_IDLE: begin
                    if(rx_valid && rx_data == 8'h55) ns = S_SYNC2;
                    else ns = S_IDLE;
                end

                S_SYNC2: begin
                    if(rx_valid) begin
                        if(rx_data == 8'h55) ns = S_SYNC2;
                        else if(rx_data == 8'hAA) ns = S_LEN0;
                        else ns = S_IDLE;
                    end
                    else ns = S_SYNC2;
                end

                S_LEN0: begin
                    if(rx_valid) ns = S_LEN1;
                    else ns = S_LEN0;
                end

                S_LEN1: begin
                    if(rx_valid) begin
                        if({rx_data, N[7:0]} == 16'd0 || {rx_data, N[7:0]} > 16'd4096) ns = S_IDLE;
                        else ns = S_DATA;
                    end
                    else ns = S_LEN1;
                end

                S_DATA: begin
                    if(rx_valid && byte_count == 2'b11 && count == N-16'd1) ns = S_CSUM;
                    else ns = S_DATA;
                end

                S_CSUM: begin
                    if(rx_valid) ns = S_IDLE;
                    else ns = S_CSUM;
                end

                default: ns = S_IDLE;
            endcase
        end
    end

endmodule
`default_nettype wire