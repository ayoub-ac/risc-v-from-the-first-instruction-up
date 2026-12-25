library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;

-- From the data bus of the core to AXI4-Lite, one access at a time.
entity rv_axil is
  port (
    clk, rst : in  std_logic;
    -- the core
    valid    : in  std_logic;
    addr     : in  word_t;
    strb     : in  std_logic_vector(3 downto 0);
    wdata    : in  word_t;
    rdata    : out word_t := (others => '0');
    ready    : out std_logic;
    error    : out std_logic := '0';           -- a pulse: the slave refused
    -- the slave
    awaddr   : out word_t;
    awvalid  : out std_logic := '0';
    awready  : in  std_logic;
    m_wdata  : out word_t;
    wstrb    : out std_logic_vector(3 downto 0);
    wvalid   : out std_logic := '0';
    wready   : in  std_logic;
    bresp    : in  std_logic_vector(1 downto 0);
    bvalid   : in  std_logic;
    bready   : out std_logic;
    araddr   : out word_t;
    arvalid  : out std_logic := '0';
    arready  : in  std_logic;
    m_rdata  : in  word_t;
    rresp    : in  std_logic_vector(1 downto 0);
    rvalid   : in  std_logic;
    rready   : out std_logic
  );
end entity;

architecture rtl of rv_axil is
  signal busy   : std_logic := '0';
  signal addr_r : word_t := (others => '0');
  signal data_r : word_t := (others => '0');
  signal strb_r : std_logic_vector(3 downto 0) := "0000";
begin
  -- [body
  ready   <= not busy;
  awaddr  <= addr_r;
  araddr  <= addr_r;
  m_wdata <= data_r;
  wstrb   <= strb_r;
  bready  <= busy;
  rready  <= busy;

  process (clk)
  begin
    if rising_edge(clk) then
      error <= '0';
      if awready = '1' then awvalid <= '0'; end if;
      if wready  = '1' then wvalid  <= '0'; end if;
      if arready = '1' then arvalid <= '0'; end if;

      if busy = '0' and valid = '1' then       -- the core asks
        busy    <= '1';
        addr_r  <= addr;
        data_r  <= wdata;
        strb_r  <= strb;
        awvalid <= or strb;
        wvalid  <= or strb;
        arvalid <= nor strb;
      elsif bvalid = '1' or rvalid = '1' then  -- the slave answers
        busy    <= '0';
        rdata   <= m_rdata;
        error   <= bresp(1) when bvalid = '1' else rresp(1);
      end if;

      if rst = '1' then
        busy    <= '0';
        awvalid <= '0';
        wvalid  <= '0';
        arvalid <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
