`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03/07/2026 03:20:00 PM
// Design Name: 
// Module Name: bbf_filter
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module filter_config (
    input logic clk,
    input logic rst_n,

    // AXI-Lite Slave Interface
    input logic [8:0] s_awaddr,
    input logic s_awvalid,
    output logic s_awready,

    input logic [31:0] s_wdata,
    input logic [8:0] s_wstrb,
    input logic s_wvalid,
    output logic s_wready,

    output logic [1:0] s_bresp,
    output logic s_bvalid,
    input logic s_bready,

    input logic [8:0] s_araddr,
    input logic s_arvalid,
    output logic s_arready,

    output logic [31:0] s_rdata,
    output logic [1:0] s_rresp,
    output logic s_rvalid,
    input logic s_rready,

    output logic [31:0] filter_reg [0:7]
);

// AXI-Lite Ready сигналы (всегда готовы)
assign s_awready = 1'b1;
assign s_wready  = 1'b1;
assign s_bvalid  = s_awvalid & s_wvalid;
assign s_bresp   = 2'b00;

assign s_arready = 1'b1;
assign s_rvalid  = s_arvalid;
assign s_rresp   = 2'b00;

// Запись в регистры
// Адреса: 0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18, 0x1C
// Используем биты [4:2] для выбора регистра
// (8 регистров * 4 байта = 32 байта адресного пространства)
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        integer i;
        foreach (filter_reg[i])
            filter_reg[i] <= 32'd0;
    end else begin
        if (s_awvalid && s_wvalid) begin
            case (s_awaddr[4:2])
                3'b000: filter_reg[0] <= s_wdata;
                3'b001: filter_reg[1] <= s_wdata;
                3'b010: filter_reg[2] <= s_wdata;
                3'b011: filter_reg[3] <= s_wdata;
                3'b100: filter_reg[4] <= s_wdata;
                3'b101: filter_reg[5] <= s_wdata;
                3'b110: filter_reg[6] <= s_wdata;
                3'b111: filter_reg[7] <= s_wdata;
                default: ; // No write
            endcase
        end
    end
end

// Чтение из регистров
always @(posedge clk) begin
    if (s_arvalid) begin
        case (s_araddr[4:2])
            3'b000: s_rdata <= filter_reg[0];
            3'b001: s_rdata <= filter_reg[1];
            3'b010: s_rdata <= filter_reg[2];
            3'b011: s_rdata <= filter_reg[3];
            3'b100: s_rdata <= filter_reg[4];
            3'b101: s_rdata <= filter_reg[5];
            3'b110: s_rdata <= filter_reg[6];
            3'b111: s_rdata <= filter_reg[7];
            default: s_rdata <= 32'd0;
        endcase
    end
end

endmodule
