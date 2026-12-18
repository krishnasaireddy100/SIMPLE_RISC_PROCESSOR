

module reg_16(

    input [3:0]adress1,
    input [3:0]adress2,
    output [31:0]op1,
    output [31:0]op2,

    input [31:0]data,
    input [3:0]adress,
    input iswb,en,clk,rst
    );
    
    reg [31:0]reg_16[0:15];

    integer i;
   
    
    assign op1 =  reg_16[adress1] ;
    assign op2 =  reg_16[adress2] ;
    
   always @(negedge clk or negedge rst)begin
    if(!rst)begin
        for(i=0;i<16;i=i+1)
            reg_16[i]<=32'b0;

    end
    else if(iswb && en) reg_16[adress]<=data;

    end

    
endmodule




module data_mem(
    input [31:0]op2,
    input [31:0]aluresult,
    input isld,isst,data_mem_en,
    input clk,
    output reg [31:0]ldresult
);

reg [31:0]data_mem [0:1023];

always @(negedge clk) begin
    if(isld & data_mem_en)begin
        ldresult <= data_mem[aluresult[11:2]];
    end
    else if(isst & data_mem_en)begin
        data_mem[aluresult[11:2]]<= op2;
    end
end

endmodule




module code_mem(

    input [31:0] pc,
    output reg [31:0] instruction,
    input clk,code_mem_en

);
        reg [31:0] mem [0:1023];
        
        initial $readmemh("program.hex", mem, 0, 1023);

        always @(negedge clk) begin
          if(code_mem_en)  instruction <= mem[pc[11:2]];
        end
endmodule



