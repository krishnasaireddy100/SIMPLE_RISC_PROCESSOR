module cpu(

    input clk,
    input rst
    );
    
    localparam [1:0]
    S_IF=2'b00,
    S_OF=2'b01,
    S_EX=2'b10,
    S_RW=2'b11;
    reg[1:0] state,next_state;
    

    reg data_mem_en,code_mem_en,reg_16_en,pc_en,flag_we;
    wire isbtaken;
    wire [3:0]adress1,adress2,adress;
    wire [31:0] op1,op2,ldresult;


    wire isst,isld,isbeq,isbgt,isret,isimm,iswb,isubr,iscall;

    wire [31:0] branchpc,pc,instruction,immx,branchtarget,alur,data;


    instruction_fetch IF(isbtaken & (state != S_IF),branchpc,clk,pc,pc_en,rst);

    code_mem CM(pc,instruction,clk,code_mem_en);

    opcode_fetch OF(instruction,pc,clk,isret,isst,adress1,adress2,immx,branchtarget);

    reg_16 R16(adress1,adress2,op1,op2,data,adress,iswb,reg_16_en,clk,rst);

    control_unit CU(instruction[31:26],clk,isst,isld,isbeq,isbgt,isret,isimm,iswb,isubr,iscall);

    execution_unit EU(branchtarget,op1,isret,isbeq,isbgt,isubr,isbtaken,branchpc,immx,op2,instruction[30:27],isimm,alur,clk,rst,flag_we);

    data_mem DM(op2,alur,isld,isst,data_mem_en,clk,ldresult);

    reg_write RW(iscall,isld,instruction[25:22],alur,ldresult,pc,clk,adress,data);              /////


    //state register

    always@(negedge clk or negedge rst) begin
        if(!rst)begin
            state<=S_IF;
        end
        else begin
            state<=next_state;
        end
    end
                                        //nxt stste
    always@(*)begin
        case(state)
        S_IF:
        next_state=S_OF;
        
        S_OF:
        next_state=S_EX;
        
       S_EX: next_state=(iswb|isld|iscall)? S_RW:S_IF;
        S_RW:
            next_state = S_IF;

        default:
            next_state = S_IF;
        endcase
        end

                                //enables
    always@(*)begin
        code_mem_en = 1'b0;
        reg_16_en   = 1'b0;
        data_mem_en = 1'b0;
        pc_en=1'b0;
        flag_we=1'b0;
        
        case(state)
        2'b00: begin
                code_mem_en=1'b1;
                pc_en=1'b1;
        end
        2'b10: begin
            data_mem_en= (isld|isst) ;
            flag_we=(instruction[31:27]==5'b00101);
            pc_en = isbtaken & ~iscall;   // IF already did pc+4; only load a branch target here
        end
        2'b11: begin
            reg_16_en=1'b1;
            pc_en = iscall;               // call: write r15=pc first, then jump
        end
        default:  ; 

        endcase
    end

endmodule
