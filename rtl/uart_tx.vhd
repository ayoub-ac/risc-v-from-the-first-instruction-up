library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_tx is
  generic (CLK_HZ : positive := 100_000_000; BAUD : positive := 115_200);
  port (clk   : in  std_logic;
        data  : in  std_logic_vector(7 downto 0);
        valid : in  std_logic;
        ready : out std_logic;
        txd   : out std_logic := '1');
end entity;

architecture rtl of uart_tx is
  -- [body
  constant DIV : positive := (CLK_HZ + BAUD / 2) / BAUD;
  signal t     : natural range 0 to DIV - 1 := 0;
  signal n     : natural range 0 to 10 := 0;         -- bits left
  signal sr    : std_logic_vector(9 downto 0) := (others => '1');
begin
  ready <= '1' when n = 0 else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      if n = 0 then
        t <= 0;
        if valid = '1' then
          sr <= '1' & data & '0';                    -- stop, data, start
          n  <= 10;
        end if;
      elsif t = DIV - 1 then
        t  <= 0;
        n  <= n - 1;
        sr <= '1' & sr(9 downto 1);
      else
        t <= t + 1;
      end if;
      txd <= sr(0) when n > 0 else '1';
    end if;
  end process;
  -- ]body
end architecture;
