library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;

-- Pins: 0 output, 4 input, 8 sets output bits, C clears them.
entity rv_gpio is
  generic (N : positive range 1 to 32 := 8);
  port (
    clk, rst : in  std_logic;
    write    : in  std_logic;
    addr     : in  std_logic_vector(3 downto 0);
    wdata    : in  word_t;
    rdata    : out word_t;
    pins_in  : in  std_logic_vector(N - 1 downto 0);
    pins_out : out std_logic_vector(N - 1 downto 0)
  );
end entity;

architecture rtl of rv_gpio is
  signal q, d : std_logic_vector(N - 1 downto 0) := (others => '0');
begin
  pins_out <= q;
  g_in : for k in 0 to N - 1 generate
    u_sync : entity work.sync_bit port map (clk, pins_in(k), d(k));
  end generate;

  -- [body
  process (clk)
    alias w : std_logic_vector(N - 1 downto 0) is wdata(N - 1 downto 0);
  begin
    if rising_edge(clk) then
      -- [write
      if write = '1' then
        case addr(3 downto 2) is
          when "00"   => q <= w;
          when "10"   => q <= q or w;                -- set
          when "11"   => q <= q and not w;           -- clear
          when others => null;
        end case;
      end if;
      -- ]write
      if rst = '1' then
        q <= (others => '0');
      end if;
    end if;
  end process;

  process (all)
  begin
    rdata <= (others => '0');
    rdata(N - 1 downto 0) <= d when addr(3 downto 2) = "01" else q;
  end process;
  -- ]body
end architecture;
