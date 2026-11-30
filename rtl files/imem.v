`default_nettype none
`include "rv16_defs.vh"

module imem #(
    parameter INIT_FILE = "imem.hex"
) (
    input  wire        clk,
    input  wire        en,
    input  wire [11:0] addr,
    output reg  [31:0] rdata,
    input  wire        we,
    input  wire [11:0] waddr,
    input  wire [31:0] wdata
);

    (* ram_style = "block" *) reg [31:0] mem [0:4095];

    initial begin
        $readmemh(INIT_FILE, mem);
    end

    // Port A: synchronous fetch
    always @(posedge clk) begin
        if (en) begin
            rdata <= mem[addr];
        end
    end

    // Port B: synchronous write
    always @(posedge clk) begin
        if (we) begin
            mem[waddr] <= wdata;
        end
    end

endmodule
`default_nettype wire