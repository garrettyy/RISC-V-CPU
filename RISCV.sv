module RISCV (
    input logic clk,
    input logic rst,
    input logic [31:0] IOReadData,
    output logic IOWriteEn,
    output logic [31:0] IOWriteData,
    output logic [3:0] IOAddr
);

// The following are registers/wires used in their respective stages

// IF stage
logic [7:0] PC_IF;
logic [31:0] instr_IF;
logic stall;

// ID stage
logic [31:0] instr_ID;
logic [7:0] PC_ID;
logic [6:0] opcode_ID, funct7_ID;
logic [2:0] funct3_ID;
logic [4:0] read_addr1_ID, read_addr2_ID, write_addr_ID;
logic [31:0] addr1_data_ID, addr2_data_ID, imm_ID;
logic RegWrite_ID, AluSrc1_ID, AluSrc2_ID, MemWrite_ID, MemtoReg_ID, lui_ID, Jump_ID, ResSrc_ID;
logic [3:0] AluOp_ID;

// EX stage 
logic [7:0] PC_EX;
logic [4:0] read_addr1_EX, read_addr2_EX, write_addr_EX;
logic RegWrite_EX, MemWrite_EX, MemtoReg_EX, AluSrc1_EX, AluSrc2_EX, lui_EX, Jump_EX, ResSrc_EX, JB_taken;
logic [3:0] AluOp_EX;
logic [31:0] addr1_data_EX, addr2_data_EX, imm_EX;
logic [31:0] A, B, fwd_or_original1, fwd_or_original2, result_EX;
logic equal_EX, less_than_unsigned_EX, greater_than_unsigned_EX, not_equal_EX;

// MEM stage 
logic [7:0] PC_MEM;
logic RegWrite_MEM, MemWrite_MEM, MemtoReg_MEM, lui_MEM, Jump_MEM, fwd_data1_MEM, fwd_data2_MEM;
logic [31:0] result_MEM, read_data_MEM, write_data_st_MEM, imm_MEM;
logic [4:0] write_addr_MEM;
logic [31:0] data_IO_mem;
logic isIO, IsMemWrite;

// WB stage 
logic RegWrite_WB, MemtoReg_WB, Jump_WB, lui_WB, fwd_data1_WB, fwd_data2_WB;
logic [31:0] result_WB, write_data_reg_WB, imm_WB, read_data_WB;
logic [4:0] write_addr_WB;
logic [7:0] PC_plus4_WB;


// Instruction Fetch Stage
always_ff @(posedge clk, posedge rst) begin
    if (rst) begin
        PC_ID <= 8'b0;
        instr_ID <= 32'b0;
    end else begin
        if (JB_taken) begin 
            instr_ID <= 32'b0; // Flush opcode if branch/jump taken
        end else if (!stall) begin
            PC_ID <= PC_IF;
            instr_ID <= instr_IF;
        end
    end
end

// Instruction Decode Stage
always_ff @(posedge clk, posedge rst) begin
    if (rst) begin
        RegWrite_EX <= 1'b0;
        MemWrite_EX <= 1'b0;
        MemtoReg_EX <= 1'b0;
        AluSrc1_EX <= 1'b0;
        AluSrc2_EX <= 1'b0;
        lui_EX <= 1'b0;
        Jump_EX <= 1'b0;
        ResSrc_EX <= 1'b0;
    end else begin
        PC_EX <= PC_ID;
        AluSrc1_EX <= AluSrc1_ID;
        AluSrc2_EX <= AluSrc2_ID;
        lui_EX <= lui_ID;
        Jump_EX <= Jump_ID;
        AluOp_EX <= AluOp_ID;
        read_addr1_EX <= read_addr1_ID;
        read_addr2_EX <= read_addr2_ID;
        imm_EX <= imm_ID;
        addr1_data_EX <= addr1_data_ID;
        addr2_data_EX <= addr2_data_ID;
        write_addr_EX <= write_addr_ID;
        
        if (JB_taken || stall) begin // Flush control signals if branch/jump taken or if stall is asserted make execute stage NOP
            RegWrite_EX <= 1'b0;
            MemWrite_EX <= 1'b0;
            ResSrc_EX <= 1'b0;
            MemtoReg_EX <= 1'b0;
        end else begin
            RegWrite_EX <= RegWrite_ID;
            MemWrite_EX <= MemWrite_ID;
            ResSrc_EX <= ResSrc_ID;
            MemtoReg_EX <= MemtoReg_ID;
        end
    end
end

assign read_addr1_ID = instr_ID[19:15]; 
assign read_addr2_ID = instr_ID[24:20];
assign write_addr_ID = instr_ID[11:7];
assign funct3_ID = instr_ID[14:12];
assign opcode_ID = instr_ID[6:0];
assign funct7_ID = instr_ID[31:25];

// Execute Stage

// pass pc and imm for B and J type
assign A = AluSrc1_EX ? PC_EX : fwd_or_original1;
assign B = AluSrc2_EX ? imm_EX : fwd_or_original2;

// Forward either immediate or result updating addr1 and addr2 data
// No need to account for J type instructions because they will flush and not need to forward rd
always_comb begin
    if (fwd_data1_MEM) begin
        fwd_or_original1 =  lui_MEM ? imm_MEM : result_MEM;
    end else begin
        if (fwd_data1_WB) begin
            fwd_or_original1 = write_data_reg_WB;
        end
        else
            fwd_or_original1 = addr1_data_EX;
    end

    if (fwd_data2_MEM) begin
        fwd_or_original2 =  lui_MEM ? imm_MEM : result_MEM;
    end else begin
        if (fwd_data2_WB) begin
            fwd_or_original2 = write_data_reg_WB;
        end else
            fwd_or_original2 = addr2_data_EX;
    end
end


always_ff @(posedge clk, posedge rst) begin
    if (rst) begin
        RegWrite_MEM <= 1'b0;
        MemWrite_MEM <= 1'b0;
        MemtoReg_MEM <= 1'b0;
        lui_MEM <= 1'b0;
        Jump_MEM <= 1'b0;
    end else begin
        PC_MEM <= PC_EX;
        RegWrite_MEM <= RegWrite_EX;
        MemWrite_MEM <= MemWrite_EX;
        MemtoReg_MEM <= MemtoReg_EX;
        lui_MEM <= lui_EX;
        Jump_MEM <= Jump_EX;
        result_MEM <= result_EX;
        write_data_st_MEM <= fwd_or_original2; 
        imm_MEM <= imm_EX; 
        write_addr_MEM <= write_addr_EX; 
    end
end

// Update PC_IF based on branch/jump decisions
assign JB_taken = ResSrc_EX && (Jump_EX || equal_EX); // Jump or branch taken

always_ff @(posedge clk, posedge rst) begin
    if (rst) begin
        PC_IF <= 1'b0;
    end else begin
        if (JB_taken) begin 
            PC_IF <= result_EX[7:0];
        end else if (!stall) begin
            PC_IF <= PC_IF + 4; // Stall PC if hazard detected
        end 
    end
end

// Memory Stage

always_ff @(posedge clk, posedge rst) begin
    if (rst) begin
        RegWrite_WB <= 1'b0;
        MemtoReg_WB <= 1'b0;
        lui_WB <= 1'b0;
        Jump_WB <= 1'b0;
    end else begin
        RegWrite_WB <= RegWrite_MEM;
        MemtoReg_WB <= MemtoReg_MEM;
        lui_WB <= lui_MEM;
        Jump_WB <= Jump_MEM;
        result_WB <= result_MEM;
        write_addr_WB <= write_addr_MEM;
        PC_plus4_WB <= PC_MEM + 4; 
        imm_WB <= imm_MEM;
        read_data_WB <= data_IO_mem;
    end
end

// Write back stage
assign write_data_reg_WB = Jump_WB ? {24'd0, PC_plus4_WB} : (lui_WB ? imm_WB : (MemtoReg_WB ? read_data_WB : result_WB));

// Instantiate modules and assign ports
ROM u_ROM (
    .PC(PC_IF),
    .instr(instr_IF)
);

reg_file u_reg_file (
    .clk(clk),
    .RegWrite(RegWrite_WB),
    .read_addr1(read_addr1_ID),
    .read_addr2(read_addr2_ID),
    .write_addr(write_addr_WB),
    .write_data_reg(write_data_reg_WB),
    .addr1_data(addr1_data_ID),
    .addr2_data(addr2_data_ID)
);

control_unit u_control_unit (
    .opcode(opcode_ID),
    .funct3(funct3_ID),
    .funct7(funct7_ID),
    .RegWrite(RegWrite_ID),
    .AluSrc1(AluSrc1_ID),
    .AluSrc2(AluSrc2_ID),
    .MemWrite(MemWrite_ID),
    .MemtoReg(MemtoReg_ID),
    .lui(lui_ID),
    .Jump(Jump_ID),
    .ResSrc(ResSrc_ID),
    .AluOp(AluOp_ID)
);

imm_gen u_imm_gen (
    .instr(instr_ID),
    .imm(imm_ID)
);

ALU u_ALU (
    .A(A),
    .B(B),
    .AluOp(AluOp_EX),
    .result(result_EX)
);
hazard_unit u_hazard_unit (
    .read_addr1_EX(read_addr1_EX),
    .read_addr2_EX(read_addr2_EX),
    .read_addr1_ID(read_addr1_ID),
    .read_addr2_ID(read_addr2_ID),
    .write_addr_EX(write_addr_EX),
    .write_addr_WB(write_addr_WB),
    .write_addr_MEM(write_addr_MEM),
    .MemtoReg_EX(MemtoReg_EX),
    .RegWrite_MEM(RegWrite_MEM),
    .RegWrite_WB(RegWrite_WB),
    .fwd_data1_MEM(fwd_data1_MEM),
    .fwd_data2_MEM(fwd_data2_MEM),
    .fwd_data1_WB(fwd_data1_WB),
    .fwd_data2_WB(fwd_data2_WB),
    .stall(stall)
);
branch_comp u_branch_comp (
    .addr1_data(fwd_or_original1),
    .addr2_data(fwd_or_original2),
    .equal(equal_EX),
    .not_equal(not_equal_EX),
    .less_than_unsigned(less_than_unsigned_EX),
    .greater_than_unsigned(greater_than_unsigned_EX)
);

data_memory u_data_memory (
    .clk(clk),
    .IsMemWrite(IsMemWrite),
    .data_address(result_MEM),
    .write_data(write_data_st_MEM),
    .read_data(read_data_MEM)
);

// IO logic that intercepts part of address space and routes to IO with muxes
assign isIO = (result_MEM[31:4] == 28'h0007ff) ? 1'b1 : 1'b0;
assign data_IO_mem = isIO ? IOReadData : read_data_MEM; // Reads from IO when in IO address space
assign IsMemWrite = MemWrite_MEM & ~isIO; // IsMemWrite means writing to actual memory in cpu
assign IOWriteEn = isIO & MemWrite_MEM;
assign IOWriteData = write_data_st_MEM;
assign IOAddr = result_MEM[3:0];

endmodule