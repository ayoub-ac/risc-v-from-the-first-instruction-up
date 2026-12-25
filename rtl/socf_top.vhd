library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;

-- soc_top with a flash and an instruction cache.
entity socf_top is
  generic (
    AW     : positive := 14;
    LW     : positive := 6;
    WW     : positive := 3;
    OWN    : boolean  := false;
    HEX    : string   := "";
    CLK_HZ : positive := 100_000_000;
    BAUD   : positive := 1_000_000
  );
  port (
    clk, rst : in  std_logic;
    pins_in  : in  std_logic_vector(7 downto 0);
    pins_out : out std_logic_vector(7 downto 0);
    rxd      : in  std_logic;
    txd      : out std_logic;
    event    : in  std_logic;                  -- counted by the block
    cs_n, sck, mosi : out std_logic;
    miso     : in  std_logic
  );
end entity;

architecture rtl of socf_top is
  signal awaddr, wdata, araddr, rdata         : word_t;
  signal awvalid, awready, wvalid, wready     : std_logic;
  signal bvalid, bready, arvalid, arready     : std_logic;
  signal rvalid, rready                       : std_logic;
  signal wstrb                                : std_logic_vector(3 downto 0);
  signal bresp, rresp                         : std_logic_vector(1 downto 0);
begin
  u_soc : entity work.rv_socf
    generic map (AW, LW, WW, 2, OWN, HEX, CLK_HZ, BAUD)
    port map (clk, rst, pins_in, pins_out, rxd, txd, awaddr, awvalid,
              awready, wdata, wstrb, wvalid, wready, bresp, bvalid,
              bready, araddr, arvalid, arready, rdata, rresp, rvalid,
              rready, cs_n, sck, mosi, miso, open);
  u_regs : entity work.axi_regs
    port map (clk, rst, awaddr(3 downto 0), awvalid, awready, wdata,
              wstrb, wvalid, wready, bresp, bvalid, bready,
              araddr(3 downto 0), arvalid, arready, rdata, rresp, rvalid,
              rready, open, open, event);
end architecture;
