module rom_sys_bus (
  input  logic          clk_i,
  input  logic          rstn_i,

  input  logic [32-1:0] sys_addr,
  input  logic [32-1:0] sys_wdata,
  input  logic          sys_wen,
  input  logic          sys_ren,
  output logic [32-1:0] sys_rdata,
  output logic          sys_err,
  output logic          sys_ack,

  input  logic [8-1:0]  rom_data
);

logic sys_en;

assign sys_en = sys_wen | sys_ren;

// sys_wdata is unused because this peripheral is read-only.
logic unused;
assign unused = ^sys_wdata;

always_ff @(posedge clk_i) begin
  if (!rstn_i) begin
    sys_rdata <= 32'h0000_0000;
    sys_err   <= 1'b0;
    sys_ack   <= 1'b0;
  end else begin
    sys_err <= 1'b0;

    case (sys_addr[19:0])

      // 0x4060_0000
      20'h00000: begin
        sys_ack   <= sys_en;
        sys_rdata <= {24'h000000, rom_data};
      end

      // Optional identification register at 0x4060_0004
      20'h00004: begin
        sys_ack   <= sys_en;
        sys_rdata <= 32'h524F_4D31; // ASCII "ROM1"
      end

      default: begin
        sys_ack   <= sys_en;
        sys_rdata <= 32'h0000_0000;
      end

    endcase
  end
end

endmodule