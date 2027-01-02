module control_unit(
    input logic [6:0] opcode,
    input logic [2:0] funct3,
    input logic [6:0] funct7,
    output logic RegWrite, AluSrc1, AluSrc2, MemWrite, MemtoReg, lui, Jump, ResSrc,
    output logic [3:0] AluOp
);

logic [7:0] controls;
assign {RegWrite, AluSrc1, AluSrc2, MemWrite, MemtoReg, lui, Jump, ResSrc} = controls;

localparam [6:0] OP_RTYPE = 7'b0110011;  // R-Type
localparam [6:0] OP_ITYPE = 7'b0010011;  // I-Type
localparam [6:0] OP_LW    = 7'b0000011;  // Load Word
localparam [6:0] OP_SW    = 7'b0100011;  // Store Word
localparam [6:0] OP_BEQ   = 7'b1100011;  // B-Type
localparam [6:0] OP_JAL   = 7'b1101111;  // J-Type
localparam [6:0] OP_LUI   = 7'b0110111;  // U-Type
localparam [6:0] OP_JALR  = 7'b1100111;  // I-Type
localparam [6:0] OP_AUIPC = 7'b0010111;  // U-Type


// Based on opcode, raise certain flags and set AluOp
always_comb begin
    case (opcode) 
        OP_RTYPE:   begin controls = 8'b10000000; AluOp = {funct7[5],funct3}; end
        OP_ITYPE:   begin controls = 8'b10100000; AluOp = (funct3 == 3'b101) ? {funct7[5], funct3} : {1'b0, funct3}; end
        OP_LW:      begin controls = (funct3 == 3'b010) ? 8'b10101000 : 8'b00000000; AluOp = 4'b0000; end
        OP_SW:      begin controls = (funct3 == 3'b010) ? 8'b00110000 : 8'b00000000; AluOp = 4'b0000; end
        OP_BEQ:     begin controls = (funct3 == 3'b000) ? 8'b01100001 : 8'b00000000; AluOp = 4'b0000; end // look into finishing B and S type instructions using funct3
        OP_JAL:     begin controls = 8'b11100011; AluOp = 4'b0000; end
        OP_LUI:     begin controls = 8'b10000100; AluOp = 4'b0000; end
        OP_JALR:    begin controls = 8'b10100011; AluOp = 4'b0000; end
        OP_AUIPC:   begin controls = 8'b11100000; AluOp = 4'b0000; end
        default:    begin controls = 8'b00000000; AluOp = 4'b0000; end
    endcase
end

endmodule