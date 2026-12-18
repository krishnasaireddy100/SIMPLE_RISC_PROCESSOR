module opcode_fetch(
    input [31:0] instruction,
    input [31:0] pc,
    input clk,
    input isret,
    input isst,
    output [3:0]adress1,
    output [3:0]adress2,

    output reg [31:0] immx,
    output reg[31:0] branchtarget   
    );    

    localparam [3:0]Ra=4'b1111;

    wire [15:0]imm;
    wire [1:0]modif;
    wire [31:0]ins1;
    assign imm=instruction[15:0];
    assign modif=instruction[17:16];
    assign ins1= {{3{instruction[26]}}, instruction[26:0], 2'b00};


    assign adress1=isret?Ra:instruction[21:18];
    assign adress2=isst?instruction[25:22]:instruction[17:14];
    
    always @(negedge clk) begin
        
        if (modif==2'b00) begin
            immx<={{16{imm[15]}},imm};
        end

        else if (modif==2'b01) begin
            immx<={{16{1'b0}},imm};
        end

        else if(modif==2'b10)begin
            immx<={imm,{16{1'b0}}};
        end
        else begin
            immx<={{16{imm[15]}},imm};
        end  
        branchtarget<=pc-4+ins1;
    end

endmodule
