//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 03/07/2026 03:37:31 PM
// Design Name: 
// Module Name: top_zynq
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

`timescale 1ns / 1ps

module top_zynq (
    // Сигналы БД
    inout logic [14:0] DDR_0_addr,
    inout logic [2:0] DDR_0_ba,
    inout logic DDR_0_cas_n,
    inout logic DDR_0_ck_n,
    inout logic DDR_0_ck_p,
    inout logic DDR_0_cke,
    inout logic DDR_0_cs_n,
    inout logic [3:0] DDR_0_dm,
    inout logic [31:0] DDR_0_dq,
    inout logic [3:0] DDR_0_dqs_n,
    inout logic [3:0] DDR_0_dqs_p,
    inout logic DDR_0_odt,
    inout logic DDR_0_ras_n,
    inout logic DDR_0_reset_n,
    inout logic DDR_0_we_n,
    input logic [3:0] ENET0_GMII_RXD,
    input logic ENET0_GMII_RX_CLK_0,
    input logic ENET0_GMII_RX_DV_0,
    output [3:0] ENET0_GMII_TXD,
    input logic ENET0_GMII_TX_CLK_0,
    output logic [0:0] ENET0_GMII_TX_EN_0,
    inout logic FIXED_IO_0_ddr_vrn,
    inout logic FIXED_IO_0_ddr_vrp,
    inout logic [53:0] FIXED_IO_0_mio,
    inout logic FIXED_IO_0_ps_clk,
    inout logic FIXED_IO_0_ps_porb,
    inout logic FIXED_IO_0_ps_srstb,
    output logic MDIO_ETHERNET_0_0_mdc,
    inout logic MDIO_ETHERNET_0_0_mdio_io
);

// тактирование и сброс
logic [0:0] clk;
logic rst_n;

// AXI_LITE_REG
logic [8:0] AXIL_araddr;
logic [2:0] AXIL_arprot;
logic AXIL_arready;
logic AXIL_arvalid;
logic [8:0] AXIL_awaddr;
logic [2:0] AXIL_awprot;
logic AXIL_awready;
logic AXIL_awvalid;
logic AXIL_bready;
logic [1:0] AXIL_bresp;
logic AXIL_bvalid;
logic [31:0] AXIL_rdata;
logic AXIL_rready;
logic [1:0] AXIL_rresp;
logic AXIL_rvalid;
logic [31:0] AXIL_wdata;
logic AXIL_wready;
logic [3:0] AXIL_wstrb;
logic AXIL_wvalid;

// AXIDMA
// PS-TO-PL
logic [127:0] MM2S_AXIS_tdata;
logic [15:0] MM2S_AXIS_tkeep;
logic MM2S_AXIS_tlast;
logic MM2S_AXIS_tready;
logic MM2S_AXIS_tvalid;
// PL-TO-PS
logic [127:0] S2MM_AXIS_tdata;
logic [15:0] S2MM_AXIS_tkeep;
logic S2MM_AXIS_tlast;
logic S2MM_AXIS_tready;
logic S2MM_AXIS_tvalid;

// Внутренние сигналы маски
wire [31:0] filter_mask [0:7];

// БД
IOBUF MDIO_ETHERNET_0_0_mdio_iobuf (
    .I (MDIO_ETHERNET_0_0_mdio_o),
    .IO (MDIO_ETHERNET_0_0_mdio_io),
    .O (MDIO_ETHERNET_0_0_mdio_i),
    .T (MDIO_ETHERNET_0_0_mdio_t)
);

system inst_system (
    .AXIL_araddr (AXIL_araddr),
    .AXIL_arprot (AXIL_arprot),
    .AXIL_arready (AXIL_arready),
    .AXIL_arvalid (AXIL_arvalid),
    .AXIL_awaddr (AXIL_awaddr),
    .AXIL_awprot (AXIL_awprot),
    .AXIL_awready (AXIL_awready),
    .AXIL_awvalid (AXIL_awvalid),
    .AXIL_bready (AXIL_bready),
    .AXIL_bresp (AXIL_bresp),
    .AXIL_bvalid (AXIL_bvalid),
    .AXIL_rdata (AXIL_rdata),
    .AXIL_rready (AXIL_rready),
    .AXIL_rresp (AXIL_rresp),
    .AXIL_rvalid (AXIL_rvalid),
    .AXIL_wdata (AXIL_wdata),
    .AXIL_wready (AXIL_wready),
    .AXIL_wstrb (AXIL_wstrb),
    .AXIL_wvalid (AXIL_wvalid),
    .DDR_0_addr (DDR_0_addr),
    .DDR_0_ba (DDR_0_ba),
    .DDR_0_cas_n (DDR_0_cas_n),
    .DDR_0_ck_n (DDR_0_ck_n),
    .DDR_0_ck_p (DDR_0_ck_p),
    .DDR_0_cke (DDR_0_cke),
    .DDR_0_cs_n (DDR_0_cs_n),
    .DDR_0_dm (DDR_0_dm),
    .DDR_0_dq (DDR_0_dq),
    .DDR_0_dqs_n (DDR_0_dqs_n),
    .DDR_0_dqs_p (DDR_0_dqs_p),
    .DDR_0_odt (DDR_0_odt),
    .DDR_0_ras_n (DDR_0_ras_n),
    .DDR_0_reset_n (DDR_0_reset_n),
    .DDR_0_we_n (DDR_0_we_n),
    .ENET0_GMII_RXD (ENET0_GMII_RXD),
    .ENET0_GMII_RX_CLK_0 (ENET0_GMII_RX_CLK_0),
    .ENET0_GMII_RX_DV_0 (ENET0_GMII_RX_DV_0),
    .ENET0_GMII_TXD (ENET0_GMII_TXD),
    .ENET0_GMII_TX_CLK_0 (ENET0_GMII_TX_CLK_0),
    .ENET0_GMII_TX_EN_0 (ENET0_GMII_TX_EN_0),
    .FCLK_CLK0 (clk),
    .FCLK_RESET0_N (rst_n),
    .FIXED_IO_0_ddr_vrn (FIXED_IO_0_ddr_vrn),
    .FIXED_IO_0_ddr_vrp (FIXED_IO_0_ddr_vrp),
    .FIXED_IO_0_mio (FIXED_IO_0_mio),
    .FIXED_IO_0_ps_clk (FIXED_IO_0_ps_clk),
    .FIXED_IO_0_ps_porb (FIXED_IO_0_ps_porb),
    .FIXED_IO_0_ps_srstb (FIXED_IO_0_ps_srstb),
    .MDIO_ETHERNET_0_0_mdc (MDIO_ETHERNET_0_0_mdc),
    .MDIO_ETHERNET_0_0_mdio_i (MDIO_ETHERNET_0_0_mdio_i),
    .MDIO_ETHERNET_0_0_mdio_o (MDIO_ETHERNET_0_0_mdio_o),
    .MDIO_ETHERNET_0_0_mdio_t (MDIO_ETHERNET_0_0_mdio_t),
    .MM2S_AXIS_tdata (MM2S_AXIS_tdata),
    .MM2S_AXIS_tkeep (MM2S_AXIS_tkeep),
    .MM2S_AXIS_tlast (MM2S_AXIS_tlast),
    .MM2S_AXIS_tready (MM2S_AXIS_tready),
    .MM2S_AXIS_tvalid (MM2S_AXIS_tvalid),
    .S2MM_AXIS_tdata (S2MM_AXIS_tdata),
    .S2MM_AXIS_tkeep (S2MM_AXIS_tkeep),
    .S2MM_AXIS_tlast (S2MM_AXIS_tlast),
    .S2MM_AXIS_tready (S2MM_AXIS_tready),
    .S2MM_AXIS_tvalid (S2MM_AXIS_tvalid)
);

// Экземпляр конфигурации
filter_config inst_filter_config (
    .clk (clk),
    .rst_n (rst_n),
    .s_awaddr(AXIL_awaddr),
    .s_awvalid(AXIL_awvalid),
    .s_awready(AXIL_awready),
    .s_wdata (AXIL_wdata),
    .s_wstrb (AXIL_wstrb),
    .s_wvalid(AXIL_wvalid),
    .s_wready(AXIL_wready),
    .s_bresp (AXIL_bresp),
    .s_bvalid(AXIL_bvalid),
    .s_bready(AXIL_bready),
    .s_araddr(AXIL_araddr),
    .s_arvalid(AXIL_arvalid),
    .s_arready(AXIL_arready),
    .s_rdata (AXIL_rdata),
    .s_rresp (AXIL_rresp),
    .s_rvalid (AXIL_rvalid),
    .s_rready (AXIL_rready),
    .filter_reg (filter_mask)
);

// Экземпляр фильтра (доделать AXIDMA модуль)
bbframe_isi_filter inst_bbframe_isi_filter (
    .clk (clk),
    .rst_n (rst_n),

    .s_axis_tdata (MM2S_AXIS_tdata),
    .s_axis_tvalid (MM2S_AXIS_tvalid),
    .s_axis_tready (MM2S_AXIS_tready),
    .s_axis_tlast (MM2S_AXIS_tlast),
    .s_axis_tkeep (MM2S_AXIS_tkeep),

    .m_axis_tdata (S2MM_AXIS_tdata),
    .m_axis_tvalid (S2MM_AXIS_tvalid),
    .m_axis_tready (S2MM_AXIS_tready),
    .m_axis_tlast (S2MM_AXIS_tlast),
    .m_axis_tkeep (S2MM_AXIS_tkeep),

    .filter_mask (filter_mask)
);

endmodule
