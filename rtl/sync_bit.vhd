library ieee;
use ieee.std_logic_1164.all;

entity sync_bit is
  generic (N : positive := 2);
  port (clk, d : in std_logic; q : out std_logic);
end entity;

architecture rtl of sync_bit is
  -- [body
  signal chain : std_logic_vector(N - 1 downto 0) := (others => '0');
  attribute async_reg : string;
  attribute async_reg of chain : signal is "true";
begin
  chain <= chain(N - 2 downto 0) & d when rising_edge(clk);
  q     <= chain(N - 1);
  -- ]body
end architecture;
