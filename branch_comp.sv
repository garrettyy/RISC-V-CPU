module branch_comp (
    input logic [31:0] addr1_data,
    input logic [31:0] addr2_data,
    output logic equal,
    output logic not_equal,
    output logic less_than_unsigned,
    output logic greater_than_unsigned
);
// we only have BEQ right now, but we can use these signals for other branch instructions in the future
    assign equal = (addr1_data == addr2_data);
    assign not_equal = (addr1_data != addr2_data);
    // TODO: try reusing a single subtractor/adder (like ALU.sv) instead of inferring multiple comparators for < and >
    assign less_than_unsigned = (addr1_data < addr2_data);
    assign greater_than_unsigned = (addr1_data >= addr2_data);
    // assign less_than_signed = ($signed(addr1_data) < $signed(addr2_data));
    // assign greater_than_signed = ($signed(addr1_data) > $signed(addr2_data));

endmodule