`timescale 1ns/1ps
`default_nettype none

module tb_imem;
    reg clk = 1'b0;
    reg en = 1'b0;
    reg [11:0] addr  = 12'd0;
    wire [31:0] rdata;
    reg we = 1'b0;
    reg [11:0] waddr = 12'd0;
    reg [31:0] wdata = 32'd0;

    integer errors = 0;
    integer err0   = 0;
    integer i;

    imem #(.INIT_FILE("tb_imem_init.hex")) dut (
        .clk(clk), .en(en), .addr(addr), .rdata(rdata),
        .we(we), .waddr(waddr), .wdata(wdata)
    );

    always #10 clk = ~clk;

    function [31:0] init_word;
        input integer n;
        begin
            init_word = 32'hC0DE0000 + n;
        end
    endfunction

    task check;
        input [31:0]     got;
        input [31:0]     expd;
        input [8*40-1:0] id;
        begin
            if (got !== expd) begin
                errors = errors + 1;
                $display("ERROR %0s: got %h expected %h (t=%0t)", id, got, expd, $time);
            end
        end
    endtask

    // One-cycle write through port B (port A disabled).
    task write_word;
        input [11:0] a;
        input [31:0] d;
        begin
            @(negedge clk); en = 1'b0; we = 1'b1; waddr = a; wdata = d;
            @(negedge clk); we = 1'b0;
        end
    endtask

    // Read through port A, sample 1 ns after the next rising edge.
    task read_word;
        input [11:0]     a;
        input [31:0]     expd;
        input [8*40-1:0] id;
        begin
            @(negedge clk); en = 1'b1; addr = a;
            @(posedge clk); #1;
            check(rdata, expd, id);
        end
    endtask

    initial begin
        $dumpfile("tb_imem.vcd");
        $dumpvars(0, tb_imem);

        #200;
        @(negedge clk);

        // T02-1: init file + exactly one cycle of latency
        $display("T02-1: init file contents and one-cycle read latency");
        err0 = errors;
`ifndef POST_SYNTH
        for (i = 0; i < 16; i = i + 1) begin
            @(negedge clk);
            en = 1'b1; addr = i[11:0];
            #1;

            if (i > 0) check(rdata, init_word(i-1), "T02-1 latency (old data held)");
            @(posedge clk); #1;
            check(rdata, init_word(i), "T02-1 data after 1 cycle");
        end
`else
        $display("T02-1: skipped (POST_SYNTH: INIT_FILE override is ignored)");
`endif
        if (errors == err0) $display("T02-1 ok");

        //T02-2: en=0 holds rdata while addr changes
        $display("T02-2: en=0 holds rdata while addr changes");
        err0 = errors;
        write_word(12'h060, 32'h60606060);
        write_word(12'h061, 32'h61616161);
        write_word(12'h062, 32'h62626262);
        write_word(12'h063, 32'h63636363);
        write_word(12'h064, 32'h64646464);
        write_word(12'h065, 32'h65656565);
        read_word(12'h060, 32'h60606060, "T02-2 setup read");
        for (i = 0; i < 4; i = i + 1) begin
            @(negedge clk); en = 1'b0; addr = 12'h061 + i[11:0];
            @(posedge clk); #1;
            check(rdata, 32'h60606060, "T02-2 rdata held while en=0");
        end
        read_word(12'h061, 32'h61616161, "T02-2 read resumes");
        if (errors == err0) $display("T02-2 ok");

        //T02-3: port B write, read back through port A
        $display("T02-3: port B write, read back through port A");
        err0 = errors;

        write_word(12'h020, 32'hDEADBEEF);
        read_word (12'h020, 32'hDEADBEEF, "T02-3 write then read next cycle");

        write_word(12'h070, 32'hA0A0A0A0);
        write_word(12'h071, 32'hA1A1A1A1);
        write_word(12'h072, 32'hA2A2A2A2);
        write_word(12'h071, 32'h12345678);
        read_word(12'h071, 32'h12345678, "T02-3 overwrite word");
        read_word(12'h070, 32'hA0A0A0A0, "T02-3 lower neighbour untouched");
        read_word(12'h072, 32'hA2A2A2A2, "T02-3 upper neighbour untouched");

        @(negedge clk); en = 1'b0; we = 1'b1; waddr = 12'h030; wdata = 32'h11111111;
        @(negedge clk);            we = 1'b1; waddr = 12'h031; wdata = 32'h22222222;
        @(negedge clk); we = 1'b0;
        read_word(12'h030, 32'h11111111, "T02-3 back-to-back write A");
        read_word(12'h031, 32'h22222222, "T02-3 back-to-back write B");

        write_word(12'h080, 32'h80808080);
        @(negedge clk); en = 1'b1; addr = 12'h080; we = 1'b1; waddr = 12'h090; wdata = 32'hCAFEF00D;
        @(posedge clk); #1;
        check(rdata, 32'h80808080, "T02-3 read during unrelated write");
        @(negedge clk); we = 1'b0; addr = 12'h090;
        @(posedge clk); #1;
        check(rdata, 32'hCAFEF00D, "T02-3 that write landed");

        // top of the address range
        write_word(12'hFFF, 32'hA5A5A5A5);
        read_word (12'hFFF, 32'hA5A5A5A5, "T02-3 address 0xFFF");
        if (errors == err0) $display("T02-3 ok");

        // PASS / FAIL
        @(negedge clk);
        if (errors == 0) $display("PASS");
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end
    
endmodule
`default_nettype wire