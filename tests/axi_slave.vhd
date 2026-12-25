-- axi_slave.vhd - an AXI4-Lite slave for the test bench. It is slow at random on all five channels, and it checks the master.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use work.rv_pkg.all;

entity axi_slave is
  generic (WAITS : natural := 0);
  port (
    clk, rst : in  std_logic;
    awaddr   : in  word_t;
    awvalid  : in  std_logic;
    awready  : out std_logic;
    wdata    : in  word_t;
    wstrb    : in  std_logic_vector(3 downto 0);
    wvalid   : in  std_logic;
    wready   : out std_logic;
    bresp    : out std_logic_vector(1 downto 0) := "00";
    bvalid   : out std_logic := '0';
    bready   : in  std_logic;
    araddr   : in  word_t;
    arvalid  : in  std_logic;
    arready  : out std_logic;
    rdata    : out word_t;
    rresp    : out std_logic_vector(1 downto 0) := "00";
    rvalid   : out std_logic := '0';
    rready   : in  std_logic;
    -- a memory: a request in this cycle, the word in the next one
    m_valid  : out std_logic;
    m_addr   : out word_t;
    m_strb   : out std_logic_vector(3 downto 0);
    m_wdata  : out word_t;
    m_rdata  : in  word_t
  );
end entity;

architecture sim of axi_slave is
  signal go              : std_logic_vector(2 downto 0) := "111";   -- AW, W, AR
  signal have_a, have_w  : std_logic := '0';
  signal take_a, take_w  : std_logic;
  signal write_now       : std_logic;
  signal waiting_b, waiting_r : boolean := false;
  signal left            : natural := 0;
  signal a_r, d_r        : word_t := (others => '0');
  signal s_r             : std_logic_vector(3 downto 0) := "0000";
begin
  -- the addresses and the data: taken when a random bit permits it, in any order
  arready <= go(0) when not waiting_r and not waiting_b and have_a = '0' and have_w = '0' else '0';
  awready <= go(2) and not have_a when not waiting_r and not waiting_b else '0';
  wready  <= go(1) and not have_w when not waiting_r and not waiting_b else '0';
  take_a  <= awvalid and awready;
  take_w  <= wvalid and wready;
  write_now <= (have_a or take_a) and (have_w or take_w);
  m_valid <= write_now or (arvalid and arready);
  m_addr  <= araddr when arvalid = '1' and arready = '1' else a_r when have_a = '1' else awaddr;
  m_strb  <= "0000" when write_now = '0' else s_r when have_w = '1' else wstrb;
  m_wdata <= d_r when have_w = '1' else wdata;
  bvalid  <= '1' when waiting_b and left = 0 else '0';
  rvalid  <= '1' when waiting_r and left = 0 else '0';
  rdata   <= m_rdata when rvalid = '1' else x"FFFFFFFF";

  process (clk)
    variable s1, s2 : positive := 7;
    impure function random(n : natural) return natural is
      variable r : real;
    begin
      if n = 0 then return 0; end if;
      uniform(s1, s2, r);
      return natural(floor(r * real(n + 1)));
    end function;
  begin
    if rising_edge(clk) then
      for k in 0 to 2 loop
        go(k) <= '1' when random(WAITS) = 0 else '0';
      end loop;
      if left > 0 then left <= left - 1; end if;
      if take_a = '1' then have_a <= '1';  a_r <= awaddr; end if;
      if take_w = '1' then have_w <= '1';  d_r <= wdata;  s_r <= wstrb; end if;
      if write_now = '1' then
        have_a <= '0';
        have_w <= '0';
        waiting_b <= true;
        left <= random(WAITS);
      end if;
      if arvalid = '1' and arready = '1' then
        waiting_r <= true;
        left <= random(WAITS);
      end if;
      if bvalid = '1' and bready = '1' then waiting_b <= false; end if;
      if rvalid = '1' and rready = '1' then waiting_r <= false; end if;
    end if;
  end process;

  -- [rules
  -- once valid is 1, it stays 1 with the same contents until ready is 1
  process (clk)
    type seen_t is record
      open_aw, open_w, open_ar : boolean;
      aw, w, ar                : word_t;
      s                        : std_logic_vector(3 downto 0);
    end record;
    variable o : seen_t := (false, false, false, others => (others => '0'));
  begin
    if rising_edge(clk) and rst = '0' then
      assert not o.open_aw or (awvalid = '1' and awaddr = o.aw)
        report "AW was taken back" severity failure;
      assert not o.open_w or (wvalid = '1' and wdata = o.w and wstrb = o.s)
        report "W was taken back" severity failure;
      -- [one
      assert not o.open_ar or (arvalid = '1' and araddr = o.ar)
        report "AR was taken back" severity failure;
      -- ]one
      o := (awvalid = '1' and awready = '0', wvalid = '1' and wready = '0',
            arvalid = '1' and arready = '0', awaddr, wdata, araddr, wstrb);
    end if;
  end process;
  -- ]rules
end architecture;
