library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;

-- rv_soc with an SPI flash at 80000000: instructions through a cache,
-- data directly.
entity rv_socf is
  generic (
    AW     : positive := 14;                   -- 64 KB
    LW     : positive := 6;                    -- 2**LW lines ...
    WW     : positive := 3;                    -- ... of 2**WW words
    T_HALF : positive := 2;                    -- SCK: clk / 4
    OWN    : boolean  := false;                -- with dot4 (Chapter 18)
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
    cs_n, sck, mosi : out std_logic;           -- the flash
    miso     : in  std_logic;
    trace    : out trace_t                     -- for the test bench
  );
end entity;

architecture rtl of rv_socf is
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
  signal i_ready, i_ram, i_flash, from_flash  : std_logic := '0';
  signal axi_ready, flash_ready, flash_valid  : std_logic;
  signal ram_i, flash_i, flash_q              : word_t;
  signal ram_q, gpio_q, uart_q, timer_q, axi_q, sys_q : word_t;

  function at(a : word_t; region : std_logic_vector(3 downto 0))
    return std_logic is
  begin
    return a(31 downto 28) ?= region;
  end function;
begin
  -- [core
  g_core : if OWN generate
    signal x_start, x_take, x_done : std_logic;
    signal x_f3                    : std_logic_vector(2 downto 0);
    signal x_a, x_b, x_result      : word_t;
  begin
    u_core : entity work.rv_corex
      port map (clk, rst, i_en, i_addr, i_rdata, i_ready,
                d_valid, d_addr, d_strb, d_wdata, d_rdata, d_ready,
                x_start, x_f3, x_a, x_b, x_take, x_done, x_result,
                irq, trace);
    u_dot : entity work.rv_dot
      port map (clk, rst, x_start, x_a, x_b, x_take, x_done, x_result);
  else generate
    u_core : entity work.rv_core
      port map (clk, rst, i_en, i_addr, i_rdata, i_ready,
                d_valid, d_addr, d_strb, d_wdata, d_rdata, d_ready,
                irq, trace);
  end generate;
  -- ]core

  -- [decoder
  request   <= d_valid and d_ready;
  ram_en    <= request and at(d_addr, x"0");
  axi_valid   <= d_valid and flash_ready and at(d_addr, x"5");
  flash_valid <= d_valid and axi_ready and at(d_addr, x"8");
  d_ready     <= axi_ready and flash_ready;
  -- ]decoder

  -- [fetch
  i_ram   <= i_en and not i_addr(31);
  i_flash <= i_en and i_addr(31);
  from_flash <= i_addr(31) when rising_edge(clk) and i_en = '1';
  i_rdata <= flash_i when from_flash = '1' else ram_i;
  -- ]fetch

  u_flash : entity work.rv_flash generic map (LW, WW, T_HALF)
    port map (clk, rst, i_flash, i_addr, flash_i, i_ready,
              flash_valid, d_addr, or d_strb, flash_q, flash_ready,
              cs_n, sck, mosi, miso);

  u_ram : entity work.mem_sync generic map (AW, HEX)
    port map (clk, i_ram, i_addr, ram_i,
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
              axi_ready, axi_error, awaddr, awvalid, awready, wdata, wstrb,
              wvalid, wready, bresp, bvalid, bready, araddr, arvalid,
              arready, rdata, rresp, rvalid, rready);

  -- [answer
  with addr_r(31 downto 28) select d_rdata <=
    ram_q           when x"0",
    gpio_q          when x"1",
    uart_q          when x"2",
    timer_q         when x"3",
    axi_q           when x"5",
    flash_q         when x"8",
    sys_q           when x"F",
    (others => '0') when others;
  with addr_r(31 downto 28) select nobody <=
    '0'  when x"0" | x"1" | x"2" | x"3" | x"5" | x"8" | x"F",
    late when others;
  -- ]answer
end architecture;
