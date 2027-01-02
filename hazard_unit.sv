module hazard_unit(
    input logic [4:0] read_addr1_EX, read_addr2_EX, read_addr1_ID, read_addr2_ID,
    input logic [4:0] write_addr_EX, write_addr_MEM, write_addr_WB,
    input logic MemtoReg_EX, RegWrite_MEM, RegWrite_WB,

    output logic fwd_data1_MEM, fwd_data1_WB, fwd_data2_MEM, fwd_data2_WB, stall
);

// Check for RAW hazards and set forwarding signals accordingly making sure to not forward if the write address is x0 (0)
always_comb begin
    fwd_data1_MEM = 0;
    fwd_data2_MEM = 0;
    fwd_data1_WB = 0;
    fwd_data2_WB = 0;
    stall = 0;

    if (RegWrite_MEM) begin // forwarding logic
        fwd_data1_MEM = ((read_addr1_EX == write_addr_MEM) && (write_addr_MEM != 0)) ? 1 : 0;
        fwd_data2_MEM = ((read_addr2_EX == write_addr_MEM) && (write_addr_MEM != 0)) ? 1 : 0;
    end
    if (RegWrite_WB) begin
        fwd_data1_WB = ((read_addr1_EX == write_addr_WB) && (write_addr_WB != 0)) ? 1 : 0;
        fwd_data2_WB = ((read_addr2_EX == write_addr_WB) && (write_addr_WB != 0)) ? 1 : 0;
    end

    // Stall when reading register directly after it is updated by Memory Read instruction (load-use stall)
    if (MemtoReg_EX && ((read_addr1_ID == write_addr_EX) || (read_addr2_ID == write_addr_EX)) && write_addr_EX != 0) begin // stall logic
        stall = 1;
    end
end

endmodule