library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;

-- A small system: the core, 2**AW words of block RAM and four
-- peripherals. The rest of the world is behind AXI4-Lite.
entity rv_soc is
  generic (
    AW     : positive := 14;                   -- 64 KB
    HEX    : string   := "";                   -- the program
    CLK_HZ : positive := 100_000_000;
    BAUD   : positive := 1_000_000
  );
  port (
    clk, rst : in  std_logic;
    pins_in  : in  std_logic_vector(7 downto 0);
    pins_out : out std_logic_vector(7 downto 0);
    rxd      : in  std_logic;
    txd      : out std_logic;
    awaddr   : out word_t;
    awvalid  : out std_logic;
    awready  : in  std_logic;
    wdata    : out word_t;
    wstrb    : out std_logic_vector(3 downto 0);
    wvalid   : out std_logic;
    wready   : in  std_logic;
    bresp    : in  std_logic_vector(1 downto 0);
    bvalid   : in  std_logic;
    bready   : out std_logic;
    araddr   : out word_t;
    arvalid  : out std_logic;
    arready  : in  std_logic;
    rdata    : in  word_t;
    rresp    : in  std_logic_vector(1 downto 0);
    rvalid   : in  std_logic;
    rready   : out std_logic;
    trace    : out trace_t                     -- for the test bench
  );
end entity;

architecture rtl of rv_soc is
  signal i_en, d_valid, d_ready : std_logic;
  signal i_addr, i_rdata        : word_t;
  signal d_addr, d_wdata        : word_t;
  signal d_rdata                : word_t;
  signal d_strb                 : std_logic_vector(3 downto 0);
  signal irq                    : std_logic_vector(2 downto 0);

  signal request, ram_en, axi_valid : std_logic;
  -- the request one cycle later
  signal late, all_bytes : std_logic := '0';
  signal addr_r, data_r  : word_t := (others => '0');
  signal write, nobody, axi_error : std_logic;
  signal ram_q, gpio_q, uart_q, timer_q, axi_q, sys_q : word_t;

  function at(a : word_t; region : std_logic_vector(3 downto 0))
    return std_logic is
  begin
    return a(31 downto 28) ?= region;
  end function;
begin
  u_core : entity work.rv_core
    port map (clk, rst, i_en, i_addr, i_rdata, '1',
              d_valid, d_addr, d_strb, d_wdata, d_rdata, d_ready,
              irq, trace);

  -- [decoder
  request   <= d_valid and d_ready;
  ram_en    <= request and at(d_addr, x"0");
  axi_valid <= d_valid and at(d_addr, x"5");
  -- ]decoder

  u_ram : entity work.mem_sync generic map (AW, HEX)
    port map (clk, i_en, i_addr, i_rdata,
              ram_en, d_addr, d_strb, d_wdata, ram_q);

  -- [later
  process (clk)
  begin
    if rising_edge(clk) then
      late <= request;
      if request = '1' then
        addr_r    <= d_addr;
        data_r    <= d_wdata;
        all_bytes <= and d_strb;
      end if;
      if rst = '1' then
        late <= '0';
      end if;
    end if;
  end process;
  write <= late and all_bytes;
  -- ]later

  -- [peripherals
  u_gpio : entity work.rv_gpio
    port map (clk, rst, write and at(addr_r, x"1"), addr_r(3 downto 0),
              data_r, gpio_q, pins_in, pins_out);
  u_uart : entity work.rv_uart generic map (CLK_HZ, BAUD)
    port map (clk, rst, write and at(addr_r, x"2"), addr_r(3 downto 0),
              data_r, uart_q, irq(2), rxd, txd);
  u_timer : entity work.rv_timer
    port map (clk, rst, write and at(addr_r, x"3"), addr_r(3 downto 0),
              data_r, timer_q, irq(1));
  u_sys : entity work.rv_sys generic map (CLK_HZ)
    port map (clk, rst, write and at(addr_r, x"F"), addr_r(3 downto 0),
              sys_q, nobody or axi_error, addr_r);
  irq(0) <= '0';
  -- ]peripherals

  u_axi : entity work.rv_axil
    port map (clk, rst, axi_valid, d_addr, d_strb, d_wdata, axi_q,
              d_ready, axi_error, awaddr, awvalid, awready, wdata, wstrb,
              wvalid, wready, bresp, bvalid, bready, araddr, arvalid,
              arready, rdata, rresp, rvalid, rready);

  -- [answer
  with addr_r(31 downto 28) select d_rdata <=
    ram_q           when x"0",
    gpio_q          when x"1",
    uart_q          when x"2",
    timer_q         when x"3",
    axi_q           when x"5",
    sys_q           when x"F",
    (others => '0') when others;
  with addr_r(31 downto 28) select nobody <=
    '0'  when x"0" | x"1" | x"2" | x"3" | x"5" | x"F",
    late when others;
  -- ]answer
end architecture;
