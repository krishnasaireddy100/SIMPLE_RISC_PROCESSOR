module instruction_fetch(
    input isbtaken ,
    input [31:0] branchpc,
    input clk,
    output reg [31:0] pc,
    input fetch_en,
    input rst
    );



    always @(negedge clk or negedge rst)begin

        if(!rst) pc<=32'b0;                                                                              

        else  if(fetch_en)begin
            if(isbtaken)begin
      
            pc <= branchpc;  
        end
        else begin
        pc <= pc + 4;   

        end
    end

end

endmodule
    