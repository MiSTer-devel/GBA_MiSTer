//
// dv_fbread.sv
//
// Reads lines of the DDR3 framebuffer back for the native (direct video) output.
// A line is fetched in bursts into a small double buffered line buffer, which
// holds 2 pixels (18bit RGB each) per entry.
//
// ------------------------------------------

module dv_fbread
(
	input         clk_sys,		// DDRAM clock

	// request, toggles for every line to fetch. Parameters must be stable before.
	input         fetch_tgl,
	input  [24:0] fetch_off,	// word offset of the line to the framebuffer base
	input         fetch_buf,	// line buffer to fill
	input         fetch_wide,	// 0: 120 words (240 pixels), 1: 240 words (480 pixels)

	input  [24:0] fb_base,		// 64bit word address of the framebuffer

	// ddram channel 7
	output reg [24:0] ddr_addr,
	output reg        ddr_req,
	input      [63:0] ddr_dout,
	input             ddr_valid,
	input             ddr_last,

	// line buffer read port
	input         CLK_VIDEO,
	input   [8:0] rd_addr,		// {buffer, word}
	output reg [35:0] rd_data	// {pixel odd, pixel even}
);

localparam BURST = 60;	// must match RD7_LEN in ddram

function [17:0] rgb18(input [31:0] p);
	rgb18 = {p[7:2], p[15:10], p[23:18]};
endfunction

reg [35:0] lbuf[512];
reg  [8:0] wr_addr;
reg [35:0] wr_data;
reg        wr_en = 0;

always @(posedge clk_sys) if(wr_en) lbuf[wr_addr] <= wr_data;
always @(posedge CLK_VIDEO) rd_data <= lbuf[rd_addr];

reg  [2:0] tgl_s;
reg        busy = 0, pend = 0;
reg        buf_sel;
reg  [1:0] bursts;
reg  [7:0] widx;
reg        start = 0;
reg [24:0] first_addr;

always @(posedge clk_sys) begin
	tgl_s <= {tgl_s[1:0], fetch_tgl};
	if(tgl_s[2] ^ tgl_s[1]) pend <= 1;

	ddr_req <= 0;
	wr_en   <= 0;

	if(!busy && pend) begin
		pend       <= 0;
		busy       <= 1;
		start      <= 1;
		buf_sel    <= fetch_buf;
		bursts     <= fetch_wide ? 2'd3 : 2'd1;
		widx       <= 0;
		first_addr <= fb_base + fetch_off;
	end

	// the address sum gets its own cycle
	if(start) begin
		start    <= 0;
		ddr_addr <= first_addr;
		ddr_req  <= 1;
	end

	if(ddr_valid) begin
		wr_data <= {rgb18(ddr_dout[63:32]), rgb18(ddr_dout[31:0])};
		wr_addr <= {buf_sel, widx};
		wr_en   <= 1;
		widx    <= widx + 1'd1;

		if(ddr_last) begin
			if(bursts) begin
				bursts   <= bursts - 1'd1;
				ddr_addr <= ddr_addr + BURST;
				ddr_req  <= 1;
			end
			else busy <= 0;
		end
	end
end

endmodule
