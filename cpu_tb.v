`timescale 1ns/1ps
//============================================================================
// Self-checking testbench for `cpu` (multi-cycle: IF -> OF -> EX -> RW)
//
//  * Drives only clk / rst (active-low reset), exactly like the cpu ports.
//  * Loads the program straight into the code memory through hierarchy,
//    so no program.hex file is needed.
//  * Runs the program, waits for the final "branch-to-self" halt loop,
//    then checks every register, data memory, PC and the reset behaviour.
//
//  Hierarchical names used (from cpu.v / memory.v):
//     dut.CM.mem        code memory          dut.DM.data_mem   data memory
//     dut.R16.reg_16    register file        dut.pc / dut.state / dut.instruction
//
//  Compile / run (Icarus):
//     iverilog -o cpu_sim cpu_tb.v cpu.v control_unit.v execution_unit.v \
//              instruction_fetch.v memory.v opcode_fetch.v reg_write.v
//     vvp cpu_sim
//============================================================================
module cpu_tb;

    parameter VERBOSE = 1;          // 1 = print every executed instruction

    //------------------------------------------------------------------ DUT
    reg clk;
    reg rst;                        // active low
    cpu dut (.clk(clk), .rst(rst));

    //------------------------------------------------------------- clock
    initial clk = 1'b0;
    always #5 clk = ~clk;           // 100 MHz

    //------------------------------------------------- opcode definitions
    localparam [4:0]
        OP_ADD  = 5'b00000, OP_SUB = 5'b00001, OP_MUL = 5'b00010,
        OP_DIV  = 5'b00011, OP_MOD = 5'b00100, OP_CMP = 5'b00101,
        OP_AND  = 5'b00110, OP_OR  = 5'b00111, OP_NOT = 5'b01000,
        OP_MOV  = 5'b01001, OP_LSL = 5'b01010, OP_LSR = 5'b01011,
        OP_ASR  = 5'b01100, OP_NOP = 5'b01101, OP_LD  = 5'b01110,
        OP_ST   = 5'b01111, OP_BEQ = 5'b10000, OP_BGT = 5'b10001,
        OP_B    = 5'b10010, OP_CALL= 5'b10011, OP_RET = 5'b10100;

    //------------------------------------------- tiny assembler functions
    // register form : op | I=0 | rd | rs1 | rs2 | 14'b0
    function [31:0] enc_r;
        input [4:0] op;
        input [3:0] rd, rs1, rs2;
        enc_r = {op, 1'b0, rd, rs1, rs2, 14'b0};
    endfunction

    // immediate form: op | I=1 | rd | rs1 | modif[1:0] | imm16
    //   modif 00 = sign-extend, 01 = zero-extend, 10 = imm << 16
    function [31:0] enc_i;
        input [4:0]  op;
        input [3:0]  rd, rs1;
        input [1:0]  modif;
        input [15:0] imm;
        enc_i = {op, 1'b1, rd, rs1, modif, imm};
    endfunction

    // branch form   : op | 27-bit signed word offset (relative to branch PC)
    function [31:0] enc_b;
        input [4:0]  op;
        input [26:0] off;
        enc_b = {op, off};
    endfunction

    //------------------------------------------------- program (see table)
    localparam HALT_IDX = 30;                    // 'b .' instruction index
    localparam [31:0] HALT_PC = HALT_IDX * 4;

    integer i;
    task load_program;
        begin
            // fill everything with NOP first
            for (i = 0; i < 1024; i = i + 1)
                dut.CM.mem[i] = enc_r(OP_NOP, 4'd0, 4'd0, 4'd0);
            for (i = 0; i < 1024; i = i + 1)
                dut.DM.data_mem[i] = 32'd0;

            // ---- ALU, register & immediate forms ------------------------
            dut.CM.mem[0]  = enc_i(OP_MOV, 4'd1,  4'd0, 2'b00, 16'd10);      // mov r1,#10
            dut.CM.mem[1]  = enc_i(OP_MOV, 4'd2,  4'd0, 2'b00, 16'd3);       // mov r2,#3
            dut.CM.mem[2]  = enc_r(OP_ADD, 4'd3,  4'd1, 4'd2);               // add r3,r1,r2  = 13
            dut.CM.mem[3]  = enc_r(OP_SUB, 4'd4,  4'd1, 4'd2);               // sub r4,r1,r2  = 7
            dut.CM.mem[4]  = enc_r(OP_MUL, 4'd5,  4'd1, 4'd2);               // mul r5,r1,r2  = 30
            dut.CM.mem[5]  = enc_r(OP_DIV, 4'd6,  4'd1, 4'd2);               // div r6,r1,r2  = 3
            dut.CM.mem[6]  = enc_r(OP_MOD, 4'd7,  4'd1, 4'd2);               // mod r7,r1,r2  = 1
            dut.CM.mem[7]  = enc_r(OP_AND, 4'd8,  4'd1, 4'd2);               // and r8,r1,r2  = 2
            dut.CM.mem[8]  = enc_r(OP_OR,  4'd9,  4'd1, 4'd2);               // or  r9,r1,r2  = 11
            dut.CM.mem[9]  = enc_r(OP_NOT, 4'd10, 4'd0, 4'd2);               // not r10,r2    = FFFFFFFC
            dut.CM.mem[10] = enc_i(OP_LSL, 4'd11, 4'd1, 2'b00, 16'd2);       // lsl r11,r1,#2 = 40
            dut.CM.mem[11] = enc_i(OP_LSR, 4'd12, 4'd10,2'b00, 16'd28);      // lsr r12,r10,#28 = 0xF
            dut.CM.mem[12] = enc_i(OP_ASR, 4'd13, 4'd10,2'b00, 16'd28);      // asr r13,r10,#28 = FFFFFFFF

            // ---- store / load -------------------------------------------
            dut.CM.mem[13] = enc_i(OP_ST,  4'd3,  4'd0, 2'b00, 16'd64);      // st  r3,[r0,#64] -> dmem[16]
            dut.CM.mem[14] = enc_i(OP_LD,  4'd14, 4'd0, 2'b00, 16'd64);      // ld  r14,[r0,#64] = 13

            // ---- taken branches (the skipped instrs would corrupt regs) --
            dut.CM.mem[15] = enc_r(OP_CMP, 4'd0,  4'd1, 4'd2);               // cmp r1,r2   (10 > 3)
            dut.CM.mem[16] = enc_b(OP_BGT, 27'd2);                           // bgt +2  (taken)
            dut.CM.mem[17] = enc_i(OP_MOV, 4'd13, 4'd0, 2'b00, 16'h0BAD);    // SKIPPED
            dut.CM.mem[18] = enc_r(OP_CMP, 4'd0,  4'd1, 4'd1);               // cmp r1,r1   (equal)
            dut.CM.mem[19] = enc_b(OP_BEQ, 27'd2);                           // beq +2  (taken)
            dut.CM.mem[20] = enc_i(OP_MOV, 4'd12, 4'd0, 2'b00, 16'h0BAD);    // SKIPPED
            dut.CM.mem[21] = enc_b(OP_B,   27'd2);                           // b   +2  (always)
            dut.CM.mem[22] = enc_i(OP_MOV, 4'd11, 4'd0, 2'b00, 16'h0BAD);    // SKIPPED

            // ---- NOT-taken branches (both next instrs must execute) -----
            dut.CM.mem[23] = enc_r(OP_CMP, 4'd0,  4'd2, 4'd1);               // cmp r2,r1   (3 < 10)
            dut.CM.mem[24] = enc_b(OP_BEQ, 27'd2);                           // beq +2  (NOT taken)
            dut.CM.mem[25] = enc_i(OP_ADD, 4'd9,  4'd9, 2'b00, 16'd1);       // add r9,r9,#1 -> 12
            dut.CM.mem[26] = enc_b(OP_BGT, 27'd2);                           // bgt +2  (NOT taken)
            dut.CM.mem[27] = enc_i(OP_ADD, 4'd9,  4'd9, 2'b00, 16'd1);       // add r9,r9,#1 -> 13

            // ---- call / ret ---------------------------------------------
            dut.CM.mem[28] = enc_b(OP_CALL,27'd3);                           // call func (idx 31), r15 = 29*4
            dut.CM.mem[29] = enc_i(OP_SUB, 4'd2,  4'd2, 2'b00, 16'd1);       // sub r2,r2,#1 -> 2  (after ret)
            dut.CM.mem[30] = enc_b(OP_B,   27'd0);                           // b .   (halt loop)
            dut.CM.mem[31] = enc_i(OP_ADD, 4'd1,  4'd1, 2'b00, 16'd100);     // func: add r1,r1,#100 -> 110
            dut.CM.mem[32] = enc_b(OP_RET, 27'd0);                           // ret
        end
    endtask

    //---------------------------------------------------- expected results
    reg [31:0] exp_reg [0:15];
    task set_expected;
        begin
            exp_reg[0]  = 32'h0000_0000;
            exp_reg[1]  = 32'd110;
            exp_reg[2]  = 32'd2;
            exp_reg[3]  = 32'd13;
            exp_reg[4]  = 32'd7;
            exp_reg[5]  = 32'd30;
            exp_reg[6]  = 32'd3;
            exp_reg[7]  = 32'd1;
            exp_reg[8]  = 32'd2;
            exp_reg[9]  = 32'd13;
            exp_reg[10] = 32'hFFFF_FFFC;
            exp_reg[11] = 32'd40;
            exp_reg[12] = 32'h0000_000F;
            exp_reg[13] = 32'hFFFF_FFFF;
            exp_reg[14] = 32'd13;
            exp_reg[15] = 32'd29 * 4;          // return address = call PC + 4
        end
    endtask

    //------------------------------------------------------ check helpers
    integer errors = 0;
    integer checks = 0;

    task check32;
        input [255:0] name;
        input [31:0]  got;
        input [31:0]  exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  [FAIL] %0s : got 0x%08h  expected 0x%08h", name, got, exp);
            end else
                $display("  [PASS] %0s = 0x%08h", name, got);
        end
    endtask

    task check_all_regs;
        integer k;
        reg [255:0] nm;
        begin
            for (k = 0; k < 16; k = k + 1) begin
                nm = "reg";
                checks = checks + 1;
                if (dut.R16.reg_16[k] !== exp_reg[k]) begin
                    errors = errors + 1;
                    $display("  [FAIL] r%0d : got 0x%08h  expected 0x%08h",
                             k, dut.R16.reg_16[k], exp_reg[k]);
                end else
                    $display("  [PASS] r%0d = 0x%08h", k, dut.R16.reg_16[k]);
            end
        end
    endtask

    task check_regs_zero;
        integer k;
        begin
            for (k = 0; k < 16; k = k + 1) begin
                checks = checks + 1;
                if (dut.R16.reg_16[k] !== 32'd0) begin
                    errors = errors + 1;
                    $display("  [FAIL] r%0d not cleared by reset: 0x%08h", k, dut.R16.reg_16[k]);
                end
            end
        end
    endtask

    //------------------------------------------------------ instruction trace
    // EX state is where the instruction is fully decoded
    always @(negedge clk) begin
        if (VERBOSE && rst && dut.state === 2'b10)
            $display("%8t | pc=%08h instr=%08h | isld=%b isst=%b beq=%b bgt=%b ubr=%b wb=%b | alur=%08h taken=%b",
                     $time, dut.pc, dut.instruction,
                     dut.isld, dut.isst, dut.isbeq, dut.isbgt, dut.isubr, dut.iswb,
                     dut.alur, dut.isbtaken);
    end

    //------------------------------------------------------ state sanity
    // state must only ever hold the 4 legal encodings once out of reset
    always @(negedge clk) begin
        if (rst && ^dut.state === 1'bx) begin
            errors = errors + 1;
            $display("  [FAIL] FSM state is X at %0t", $time);
        end
    end

    //------------------------------------------------------ main sequence
    integer cycles;
    localparam MAX_CYCLES = 2000;

    initial begin
        $dumpfile("cpu_tb.vcd");
        $dumpvars(0, cpu_tb);

        rst = 1'b0;                 // assert reset (active low)
        #1;                         // let code_mem's own $readmemh finish
        load_program;               // then overwrite code/data memory
        set_expected;

        //---------------- TEST 1 : reset state
        $display("\n=== TEST 1: reset behaviour ===");
        #24;
        check32("pc after reset   ", dut.pc,    32'd0);
        check32("state after reset", dut.state, 32'd0);   // S_IF
        check_regs_zero;

        //---------------- release reset and run
        @(negedge clk);
        rst = 1'b1;
        $display("\n=== Reset released, running program ===");

        cycles = 0;
        while ((dut.pc !== HALT_PC) && (cycles < MAX_CYCLES)) begin
            @(negedge clk);
            cycles = cycles + 1;
        end

        if (cycles >= MAX_CYCLES) begin
            errors = errors + 1;
            $display("  [FAIL] TIMEOUT: pc never reached halt loop (pc=%08h, state=%0d)",
                     dut.pc, dut.state);
        end else
            $display("  reached halt loop (pc=0x%08h) after %0d cycles", dut.pc, cycles);

        repeat (12) @(negedge clk); // let the last instructions settle

        //---------------- TEST 2 : architectural state
        $display("\n=== TEST 2: register file ===");
        check_all_regs;

        $display("\n=== TEST 3: data memory (store/load) ===");
        check32("dmem[16] (st r3,[r0,#64])", dut.DM.data_mem[16], 32'd13);

        $display("\n=== TEST 4: halt loop stability ===");
        check32("pc stays on 'b .'", dut.pc, HALT_PC);

        //---------------- TEST 5 : reset in the middle of execution
        $display("\n=== TEST 5: asynchronous reset while running ===");
        #3 rst = 1'b0;
        #2;
        check32("pc after 2nd reset   ", dut.pc,    32'd0);
        check32("state after 2nd reset", dut.state, 32'd0);
        check_regs_zero;
        #20 rst = 1'b1;

        //---------------- summary
        $display("\n==================================================");
        if (errors == 0)
            $display("  ALL TESTS PASSED  (%0d checks)", checks);
        else
            $display("  %0d of %0d CHECKS FAILED", errors, checks);
        $display("==================================================\n");
        $finish;
    end

    //---------------------------------------------------- global watchdog
    initial begin
        #200000;
        $display("[FAIL] global watchdog expired");
        $finish;
    end

endmodule
