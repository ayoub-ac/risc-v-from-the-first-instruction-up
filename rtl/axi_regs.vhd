library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Four registers on an AXI4-Lite bus:
-- 0 identification, 4 control, 8 limit, C counter (writing clears it)
entity axi_regs is
  port (clk, rst : in  std_logic;
        awaddr   : in  std_logic_vector(3 downto 0);
        awvalid  : in  std_logic;
        awready  : out std_logic;
        wdata    : in  std_logic_vector(31 downto 0);
        wstrb    : in  std_logic_vector(3 downto 0);
        wvalid   : in  std_logic;
        wready   : out std_logic;
        bresp    : out std_logic_vector(1 downto 0);
        bvalid   : out std_logic := '0';
        bready   : in  std_logic;
        araddr   : in  std_logic_vector(3 downto 0);
        arvalid  : in  std_logic;
        arready  : out std_logic;
        rdata    : out std_logic_vector(31 downto 0) := (others => '0');
        rresp    : out std_logic_vector(1 downto 0);
        rvalid   : out std_logic := '0';
        rready   : in  std_logic;
        control  : out std_logic_vector(31 downto 0) := (others => '0');
        limit    : out std_logic_vector(31 downto 0) := (others => '0');
        event    : in  std_logic);
end entity;

architecture rtl of axi_regs is
  signal count : unsigned(31 downto 0) := (others => '0');
  signal wr    : std_logic;

  -- [strobe
  -- replaces only the bytes whose strobe is 1
  function merge(old, new_v, strb : std_logic_vector)
    return std_logic_vector is
    variable v : std_logic_vector(31 downto 0) := old;
  begin
    for i in 0 to 3 loop
      if strb(i) = '1' then
        v(8 * i + 7 downto 8 * i) := new_v(8 * i + 7 downto 8 * i);
      end if;
    end loop;
    return v;
  end function;
  -- ]strobe
begin
  bresp <= "00";
  rresp <= "00";

  -- [write
  -- address and data are taken together, when the answer has a place
  wr      <= awvalid and wvalid and (bready or not bvalid);
  awready <= wr;
  wready  <= wr;

  process (clk)
  begin
    if rising_edge(clk) then
      if event = '1' then
        count <= count + 1;
      end if;
      if bready = '1' then
        bvalid <= '0';
      end if;
      if wr = '1' then
        bvalid <= '1';
        case awaddr(3 downto 2) is
          when "01"   => control <= merge(control, wdata, wstrb);
          when "10"   => limit   <= merge(limit, wdata, wstrb);
          when "11"   => count   <= (others => '0');
          when others => null;                       -- read only
        end case;
      end if;
      if rst = '1' then
        bvalid  <= '0';
        control <= (others => '0');
        limit   <= (others => '0');
        count   <= (others => '0');
      end if;
    end if;
  end process;
  -- ]write

  -- [read
  arready <= rready or not rvalid;

  process (clk)
  begin
    if rising_edge(clk) then
      if arready = '1' then
        rvalid <= arvalid;
        case araddr(3 downto 2) is
          when "00"   => rdata <= x"F19A0001";
          when "01"   => rdata <= control;
          when "10"   => rdata <= limit;
          when others => rdata <= std_logic_vector(count);
        end case;
      end if;
      if rst = '1' then
        rvalid <= '0';
      end if;
    end if;
  end process;
  -- ]read
end architecture;
