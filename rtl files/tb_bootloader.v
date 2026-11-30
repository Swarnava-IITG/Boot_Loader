`timescale 1ns/1ps
module tb_boot_loader;
    reg clk, rst, boot_sw, rx;
    wire core_hold, busy;
    wire [11:0] imem_waddr;
    wire [31:0] imem_wdata;
    wire imem_we, done, error;

    integer i;
    integer errors;
    integer wr_count;
    reg [31:0] exp_word [0:3];

    localparam [31:0] W1 = 32'h00500093;
    localparam [31:0] W2 = 32'h00A00113;
    localparam [31:0] W3 = 32'h002081B3;

    boot_loader #(.TIMEOUT_CYCLES(7000)) uut(
        .clk(clk),
        .rst(rst),
        .boot_sw(boot_sw),
        .rx(rx),
        .core_hold(core_hold),
        .busy(busy),
        .imem_waddr(imem_waddr),
        .imem_wdata(imem_wdata),
        .imem_we(imem_we),
        .done(done),
        .error(error)
    );

    imem #(.INIT_FILE("tb_imem.hex")) imem_inst (
        .clk(clk),
        .en(1'b1),
        .addr(imem_waddr),
        .rdata(),
        .we(imem_we),
        .waddr(imem_waddr),
        .wdata(imem_wdata)
    );

    task send_byte(input [7:0] b);
        begin
            @(negedge clk);
            rx = 1'b0;
            repeat (434) @(posedge clk);

            for (i = 0; i < 8; i = i + 1) begin
                @(negedge clk);
                rx = b[i];
                repeat (434) @(posedge clk);
            end

            @(negedge clk);
            rx = 1'b1;
            repeat (434) @(posedge clk);
        end
    endtask

    task send_3_word_frame(input [31:0] word1, input [31:0] word2, input [31:0] word3 , input [7:0] checksum);
        begin
            send_byte(8'h55);
            send_byte(8'hAA);
            
            send_byte(8'h03);
            send_byte(8'h00);

            send_byte(word1[7:0]);
            send_byte(word1[15:8]);
            send_byte(word1[23:16]);
            send_byte(word1[31:24]);

            send_byte(word2[7:0]);
            send_byte(word2[15:8]);
            send_byte(word2[23:16]);
            send_byte(word2[31:24]);

            send_byte(word3[7:0]);
            send_byte(word3[15:8]);
            send_byte(word3[23:16]);
            send_byte(word3[31:24]);

            send_byte(checksum);
        end
    endtask

    task send_zero_length_frame;
        begin
            send_byte(8'h55);
            send_byte(8'hAA);

            send_byte(8'h00);
            send_byte(8'h00);
        end
    endtask

    task send_too_long_frame;
        begin
            send_byte(8'h55);
            send_byte(8'hAA);

            send_byte(8'h01);
            send_byte(8'h10);
        end
    endtask

    task send_garbage_before_frame;
        begin
            send_byte(8'hFF);
            send_byte(8'h00);
            send_byte(8'h55);
            send_byte(8'h00);

            send_byte(8'h55);
            send_byte(8'hAA);

            send_byte(8'h01);
            send_byte(8'h00);

            send_byte(8'h12);
            send_byte(8'h34);
            send_byte(8'h56);
            send_byte(8'h78);

            send_byte((8'h12 + 8'h34 + 8'h56 + 8'h78) & 8'hFF);
        end
    endtask

    task check(input val, input [511:0] msg);
        begin
            if (val) begin
                $display("OK: %0s", msg);
            end
            else begin
                errors = errors + 1;
                $display("FAIL: %0s", msg);
            end
        end
    endtask

    always #10 clk = ~clk;

    always @(posedge clk) begin
        if (imem_we) begin
            if (wr_count < 4) begin
                if (imem_waddr !== wr_count[11:0] || imem_wdata !== exp_word[wr_count]) begin
                    errors = errors + 1;
                    $display("  FAIL: write %0d got addr=%0d data=%h, expected data=%h",
                             wr_count, imem_waddr, imem_wdata, exp_word[wr_count]);
                end
            end
            wr_count = wr_count + 1;
        end
    end

    function [7:0] csum3(input [31:0] a, input [31:0] b, input [31:0] c);
        begin
            csum3 = a[7:0] + a[15:8] + a[23:16] + a[31:24]
                  + b[7:0] + b[15:8] + b[23:16] + b[31:24]
                  + c[7:0] + c[15:8] + c[23:16] + c[31:24];
        end
    endfunction

    initial begin
        $dumpfile("tb_boot_loader.vcd");
        $dumpvars(0, tb_boot_loader);

        clk = 1'b0; rst = 1'b0; rx = 1'b1; boot_sw = 1'b0;
        errors = 0; wr_count = 0;
        exp_word[0] = 0; exp_word[1] = 0; exp_word[2] = 0; exp_word[3] = 0;

        repeat (50) @(negedge clk);
        rst = 1'b1;
        repeat (500) @(negedge clk);
        rst = 1'b0;
        repeat (1000) @(negedge clk);

        // T02-8: core_hold follows boot_sw after the 2-FF delay 
        $display("T02-8: core_hold follows boot_sw after 2 cycles");
        @(negedge clk);
        check(core_hold === 1'b0, "core_hold = 0 while boot_sw = 0");
        @(negedge clk); boot_sw = 1'b1;
        @(posedge clk); #5;
        check(core_hold === 1'b0, "core_hold still 0 after 1 cycle");
        @(posedge clk); #5;
        check(core_hold === 1'b1, "core_hold = 1 after 2 cycles");
        @(negedge clk); boot_sw = 1'b0;
        repeat (2) @(posedge clk); #5;
        check(core_hold === 1'b0, "core_hold back to 0 after 2 cycles");
        @(negedge clk); boot_sw = 1'b1;
        repeat (3) @(posedge clk);

        // T02-4: good 3-word frame 
        $display("T02-4: good 3-word frame at 434 cycles/bit");
        exp_word[0] = W1; exp_word[1] = W2; exp_word[2] = W3;
        wr_count = 0;
        send_3_word_frame(W1, W2, W3, csum3(W1, W2, W3));
        repeat (20) @(negedge clk);
        check(wr_count == 3, "exactly 3 imem writes");
        check(done  === 1'b1, "done = 1");
        check(error === 1'b0, "error = 0");
        check(busy  === 1'b0, "busy = 0 after the frame");

        // T02-5: wrong checksum 
        $display("T02-5: wrong checksum");
        wr_count = 0;
        send_3_word_frame(W1, W2, W3, csum3(W1, W2, W3) + 8'd1);
        repeat (20) @(negedge clk);
        check(error === 1'b1, "error = 1");
        check(done  === 1'b0, "done = 0");

        // T02-6: garbage before the frame is ignored 
        $display("T02-6: garbage bytes (incl. 55 without AA) before the frame");
        exp_word[0] = 32'h78563412;
        wr_count = 0;
        send_garbage_before_frame();
        repeat (20) @(negedge clk);
        check(wr_count == 1, "exactly 1 imem write");
        check(done  === 1'b1, "done = 1");
        check(error === 1'b0, "error = 0");

        // T02-7a: length 0
        $display("T02-7: length 0 rejected");
        wr_count = 0;
        send_zero_length_frame();
        repeat (20) @(negedge clk);
        check(error === 1'b1, "error = 1");
        check(done  === 1'b0, "done = 0");
        check(wr_count == 0, "no imem writes");

        // T02-7b: length 4097
        $display("T02-7: length 4097 rejected");
        wr_count = 0;
        send_too_long_frame();
        repeat (20) @(negedge clk);
        check(error === 1'b1, "error = 1");
        check(done  === 1'b0, "done = 0");
        check(wr_count == 0, "no imem writes");

        // T02-7c: long gap inside a frame times out
        $display("T02-7: timeout on a gap inside a frame");
        wr_count = 0;
        send_byte(8'h55); send_byte(8'hAA); // starts a frame, clears error
        send_byte(8'h03); send_byte(8'h00);
        send_byte(8'h11); send_byte(8'h22);
        check(error === 1'b0, "error = 0 before the gap");
        repeat (9000) @(negedge clk); // longer than TIMEOUT_CYCLES = 7000
        check(error === 1'b1, "error = 1 after timeout");
        check(done  === 1'b0, "done = 0");
        check(busy  === 1'b0, "busy = 0 (back to idle)");

        // Resut 
        if (errors == 0) $display("PASS");
        else $display("FAIL: %0d errors", errors);
        $finish;
    end


endmodule